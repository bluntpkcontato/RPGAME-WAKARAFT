"""Cliente CLI leve para a API v2 da Tripo3D (Ecos do Ermo).

Uso rápido:
    python tools/tripo_client.py balance
    python tools/tripo_client.py image referencia.png --out assets/props/waystone.glb
    python tools/tripo_client.py text "dark fantasy cracked stone obelisk with glowing runes, stylized low poly" --out assets/props/waystone.glb
    python tools/tripo_client.py multiview --front f.png --left l.png --back b.png --right r.png --out assets/props/set.glb
    python tools/tripo_client.py download <task_id> --out assets/props/recuperado.glb

Autenticação:
    Defina a variável de ambiente TRIPO_API_KEY ou crie o arquivo `.tripo.env`
    na raiz de `ecos-do-ermo/` (já ignorado no .gitignore) com:
        TRIPO_API_KEY=tsk_...

Proteção de créditos:
    - Por padrão pede confirmação antes de criar qualquer tarefa paga (use --yes para pular).
    - Use --dry-run para validar o payload sem gastar nada.
    - Todo task_id gerado é salvo em tools/tripo_history.jsonl para você nunca perder um modelo já pago.
"""
from __future__ import annotations

import argparse
import json
import mimetypes
import os
import sys
import time
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import requests

API_BASE = "https://api.tripo3d.ai/v2/openapi"
ROOT = Path(__file__).resolve().parent.parent
ENV_FILE = ROOT / ".tripo.env"
HISTORY_FILE = Path(__file__).resolve().parent / "tripo_history.jsonl"

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")


def load_api_key() -> str:
    key = os.environ.get("TRIPO_API_KEY", "").strip()
    if key:
        return key
    if ENV_FILE.exists():
        for raw_line in ENV_FILE.read_text(encoding="utf-8").splitlines():
            line = raw_line.strip()
            if not line or line.startswith("#") or "=" not in line:
                continue
            k, v = line.split("=", 1)
            if k.strip() == "TRIPO_API_KEY":
                val = v.strip().strip('"').strip("'")
                if val:
                    return val
    raise SystemExit(
        "Erro: TRIPO_API_KEY não encontrada.\n"
        f"Defina a variável de ambiente TRIPO_API_KEY ou crie {ENV_FILE} com:\n"
        "TRIPO_API_KEY=tsk_sua_chave_aqui"
    )


class TripoClient:
    def __init__(self, api_key: str, timeout: int = 60) -> None:
        self.api_key = api_key
        self.timeout = timeout
        self.session = requests.Session()
        self.session.headers.update({"Authorization": f"Bearer {api_key}"})

    def _check_response(self, resp: requests.Response) -> dict[str, Any]:
        try:
            payload = resp.json()
        except ValueError:
            resp.raise_for_status()
            raise RuntimeError(f"Resposta não-JSON ({resp.status_code}): {resp.text[:300]}")
        if not resp.ok or payload.get("code", 0) != 0:
            msg = payload.get("message") or payload.get("suggestion") or str(payload)
            raise RuntimeError(f"Tripo API erro HTTP {resp.status_code} (code={payload.get('code')}): {msg}")
        return payload.get("data", {})

    def get_balance(self) -> dict[str, Any]:
        resp = self.session.get(f"{API_BASE}/user/balance", timeout=self.timeout)
        return self._check_response(resp)

    def upload_image(self, image_path: Path) -> tuple[str, str]:
        if not image_path.exists():
            raise FileNotFoundError(f"Imagem não encontrada: {image_path}")
        mime, _ = mimetypes.guess_type(str(image_path))
        if not mime:
            mime = "image/png"
        ext = image_path.suffix.lower().lstrip(".") or "png"
        if ext == "jpeg":
            ext = "jpg"
        with image_path.open("rb") as fh:
            resp = self.session.post(
                f"{API_BASE}/upload",
                files={"file": (image_path.name, fh, mime)},
                timeout=max(self.timeout, 120),
            )
        data = self._check_response(resp)
        token = data.get("image_token") or data.get("file_token")
        if not token:
            raise RuntimeError(f"Upload não retornou image_token/file_token: {data}")
        return token, ext

    def create_task(self, body: dict[str, Any]) -> str:
        resp = self.session.post(
            f"{API_BASE}/task",
            json=body,
            headers={"Content-Type": "application/json"},
            timeout=self.timeout,
        )
        data = self._check_response(resp)
        task_id = data.get("task_id")
        if not task_id:
            raise RuntimeError(f"Resposta sem task_id: {data}")
        return task_id

    def get_task(self, task_id: str) -> dict[str, Any]:
        resp = self.session.get(f"{API_BASE}/task/{task_id}", timeout=self.timeout)
        return self._check_response(resp)

    def wait_task(self, task_id: str, poll_interval: float = 3.0, max_wait: float = 900.0) -> dict[str, Any]:
        start = time.monotonic()
        last_line = ""
        while True:
            data = self.get_task(task_id)
            status = data.get("status", "unknown")
            progress = data.get("progress", 0)
            elapsed = int(time.monotonic() - start)
            line = f"[{elapsed:3d}s] status={status} progress={progress}%"
            if line != last_line:
                print(line, flush=True)
                last_line = line
            if status == "success":
                return data
            if status in ("failed", "cancelled", "banned", "expired", "unknown_error"):
                raise RuntimeError(f"Tarefa {task_id} terminou com status '{status}': {json.dumps(data, ensure_ascii=False)}")
            if time.monotonic() - start > max_wait:
                raise TimeoutError(f"Tempo limite excedido aguardando tarefa {task_id}. Use 'download {task_id}' depois.")
            time.sleep(poll_interval)

    def download_file(self, url: str, dest: Path) -> Path:
        dest.parent.mkdir(parents=True, exist_ok=True)
        with requests.get(url, stream=True, timeout=180) as resp:
            resp.raise_for_status()
            with dest.open("wb") as fh:
                for chunk in resp.iter_content(chunk_size=65536):
                    if chunk:
                        fh.write(chunk)
        return dest


def extract_model_url(task_data: dict[str, Any]) -> tuple[str | None, str | None]:
    output = task_data.get("output") or {}
    model_url = (
        output.get("pbr_model")
        or output.get("model")
        or output.get("base_model")
        or output.get("pbr_model_url")
        or output.get("model_url")
    )
    preview_url = output.get("rendered_image") or output.get("rendered_image_url")
    return model_url, preview_url


def log_history(entry: dict[str, Any]) -> None:
    entry["timestamp"] = datetime.now(timezone.utc).isoformat()
    with HISTORY_FILE.open("a", encoding="utf-8") as fh:
        fh.write(json.dumps(entry, ensure_ascii=False) + "\n")


def confirm_spend(summary: str, auto_yes: bool) -> None:
    if auto_yes:
        return
    print("\n--- Confirmação antes de gastar crédito ---")
    print(summary)
    ans = input("Continuar e enviar para a Tripo3D? [s/N]: ").strip().lower()
    if ans not in ("s", "sim", "y", "yes"):
        raise SystemExit("Cancelado. Nenhum crédito foi gasto.")


def add_common_gen_flags(parser: argparse.ArgumentParser) -> None:
    parser.add_argument("--out", required=True, help="Caminho de saída do arquivo .glb")
    parser.add_argument("--model-version", default=None, help="Versão opcional do modelo Tripo (ex: v2.5-20250123)")
    parser.add_argument("--face-limit", type=int, default=None, help="Limite aproximado de faces (ex: 10000 para manter leve no Godot)")
    parser.add_argument("--no-texture", action="store_true", help="Gera apenas a geometria sem textura")
    parser.add_argument("--no-pbr", action="store_true", help="Desativa mapas PBR")
    parser.add_argument("--style", default=None, help="Estilo opcional suportado pela Tripo")
    parser.add_argument("--seed", type=int, default=None, help="Semente opcional para textura/geometria")
    parser.add_argument("--save-preview", action="store_true", help="Também salva a prévia .png ao lado do .glb")
    parser.add_argument("--dry-run", action="store_true", help="Mostra o payload JSON sem enviar à API")
    parser.add_argument("--yes", "-y", action="store_true", help="Não pede confirmação antes de gastar crédito")


def apply_optional_fields(body: dict[str, Any], args: argparse.Namespace) -> None:
    if args.model_version:
        body["model_version"] = args.model_version
    if args.face_limit is not None:
        body["face_limit"] = args.face_limit
    if args.no_texture:
        body["texture"] = False
        body["pbr"] = False
    else:
        body["texture"] = True
        body["pbr"] = not args.no_pbr
    if args.style:
        body["style"] = args.style
    if args.seed is not None:
        body["texture_seed"] = args.seed


def finish_and_download(client: TripoClient, task_id: str, out_path: Path, save_preview: bool) -> None:
    print(f"Task criada: {task_id}")
    data = client.wait_task(task_id)
    model_url, preview_url = extract_model_url(data)
    if not model_url:
        raise RuntimeError(f"Tarefa concluída, mas sem URL de modelo em output: {json.dumps(data, ensure_ascii=False)}")
    saved = client.download_file(model_url, out_path)
    size_kb = saved.stat().st_size / 1024.0
    print(f"Modelo salvo em: {saved} ({size_kb:.1f} KB)")
    if save_preview and preview_url:
        preview_path = out_path.with_suffix(".preview.png")
        client.download_file(preview_url, preview_path)
        print(f"Prévia salva em: {preview_path}")


def cmd_balance(_args: argparse.Namespace) -> None:
    client = TripoClient(load_api_key())
    data = client.get_balance()
    print(f"Saldo disponível: {data.get('balance')} créditos (congelados: {data.get('frozen', 0)})")


def cmd_text(args: argparse.Namespace) -> None:
    body: dict[str, Any] = {
        "type": "text_to_model",
        "prompt": args.prompt,
    }
    if args.negative:
        body["negative_prompt"] = args.negative
    apply_optional_fields(body, args)

    if args.dry_run:
        print(json.dumps(body, indent=2, ensure_ascii=False))
        return

    confirm_spend(f"Tipo: text_to_model\nPrompt: {args.prompt}\nSaída: {args.out}", args.yes)
    client = TripoClient(load_api_key())
    task_id = client.create_task(body)
    log_history({"task_id": task_id, "type": "text_to_model", "prompt": args.prompt, "out": args.out})
    finish_and_download(client, task_id, Path(args.out), args.save_preview)


def cmd_image(args: argparse.Namespace) -> None:
    img_path = Path(args.image)
    body: dict[str, Any] = {
        "type": "image_to_model",
        "file": {"type": img_path.suffix.lower().lstrip(".") or "png", "file_token": "<upload>"},
    }
    apply_optional_fields(body, args)

    if args.dry_run:
        print(json.dumps(body, indent=2, ensure_ascii=False))
        return

    confirm_spend(f"Tipo: image_to_model\nImagem: {img_path}\nSaída: {args.out}", args.yes)
    client = TripoClient(load_api_key())
    print(f"Enviando imagem {img_path.name}...", flush=True)
    token, ext = client.upload_image(img_path)
    body["file"] = {"type": ext, "file_token": token}
    task_id = client.create_task(body)
    log_history({"task_id": task_id, "type": "image_to_model", "image": str(img_path), "out": args.out})
    finish_and_download(client, task_id, Path(args.out), args.save_preview)


def cmd_multiview(args: argparse.Namespace) -> None:
    views = [("front", args.front), ("left", args.left), ("back", args.back), ("right", args.right)]
    if not args.front:
        raise SystemExit("Erro: --front é obrigatório no modo multiview.")

    body: dict[str, Any] = {
        "type": "multiview_to_model",
        "files": [],
    }
    apply_optional_fields(body, args)

    if args.dry_run:
        body["files"] = [{"type": Path(p).suffix.lower().lstrip(".") or "png", "file_token": f"<upload:{name}>"} if p else {} for name, p in views]
        print(json.dumps(body, indent=2, ensure_ascii=False))
        return

    present = ", ".join(f"{name}={p}" for name, p in views if p)
    confirm_spend(f"Tipo: multiview_to_model\nVistas: {present}\nSaída: {args.out}", args.yes)
    client = TripoClient(load_api_key())
    files_payload: list[dict[str, Any]] = []
    for name, path_str in views:
        if not path_str:
            files_payload.append({})
            continue
        p = Path(path_str)
        print(f"Enviando vista {name} ({p.name})...", flush=True)
        token, ext = client.upload_image(p)
        files_payload.append({"type": ext, "file_token": token})
    body["files"] = files_payload

    task_id = client.create_task(body)
    log_history({"task_id": task_id, "type": "multiview_to_model", "views": dict(views), "out": args.out})
    finish_and_download(client, task_id, Path(args.out), args.save_preview)


def cmd_status(args: argparse.Namespace) -> None:
    client = TripoClient(load_api_key())
    data = client.get_task(args.task_id)
    print(json.dumps(data, indent=2, ensure_ascii=False))


def cmd_download(args: argparse.Namespace) -> None:
    client = TripoClient(load_api_key())
    finish_and_download(client, args.task_id, Path(args.out), args.save_preview)


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Cliente CLI da Tripo3D para Ecos do Ermo")
    sub = parser.add_subparsers(dest="command", required=True)

    p_bal = sub.add_parser("balance", help="Consulta o saldo de créditos sem gastar nada")
    p_bal.set_defaults(func=cmd_balance)

    p_txt = sub.add_parser("text", help="Gera um modelo 3D a partir de texto (text_to_model)")
    p_txt.add_argument("prompt", help="Descrição em inglês do modelo 3D")
    p_txt.add_argument("--negative", default=None, help="Prompt negativo opcional")
    add_common_gen_flags(p_txt)
    p_txt.set_defaults(func=cmd_text)

    p_img = sub.add_parser("image", help="Gera um modelo 3D a partir de uma imagem (image_to_model)")
    p_img.add_argument("image", help="Caminho da imagem de referência (.png, .jpg, .webp)")
    add_common_gen_flags(p_img)
    p_img.set_defaults(func=cmd_image)

    p_mv = sub.add_parser("multiview", help="Gera um modelo 3D a partir de até 4 vistas (multiview_to_model)")
    p_mv.add_argument("--front", required=True, help="Imagem frontal (obrigatória)")
    p_mv.add_argument("--left", default=None, help="Imagem esquerda")
    p_mv.add_argument("--back", default=None, help="Imagem de costas")
    p_mv.add_argument("--right", default=None, help="Imagem direita")
    add_common_gen_flags(p_mv)
    p_mv.set_defaults(func=cmd_multiview)

    p_st = sub.add_parser("status", help="Consulta o JSON de status de uma tarefa")
    p_st.add_argument("task_id", help="ID da tarefa")
    p_st.set_defaults(func=cmd_status)

    p_dl = sub.add_parser("download", help="Aguarda (se preciso) e baixa o .glb de uma tarefa já criada")
    p_dl.add_argument("task_id", help="ID da tarefa")
    p_dl.add_argument("--out", required=True, help="Caminho de saída do .glb")
    p_dl.add_argument("--save-preview", action="store_true", help="Salva também a imagem de prévia")
    p_dl.set_defaults(func=cmd_download)

    return parser


def main() -> None:
    parser = build_parser()
    args = parser.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
