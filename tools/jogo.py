"""Jogo de teste que fica aberto entre um ajuste e outro (tests/jogo_aberto.gd).

  python tools/jogo.py abrir                      abre fora da tela, sem som, e espera ficar pronto (80 a 100 s: rodar em segundo plano)
  python tools/jogo.py --quem NOME [--pasta P] [--limite S] faz "comando" "comando" ...
  python tools/jogo.py --quem NOME soltar         libera para outra sessão (solta sozinho após 10 min)
  python tools/jogo.py ver                        se está aberto, com quem está e o que mudou desde que abriu
  python tools/jogo.py reabrir | fechar

Comandos: classe ID [ESTILO] | zera | nivel N | estilo ID | vai X Z | vila X Z | mira X Z | hora dia/tarde/noite
  bicho TIPO [DIST] [QUANTOS] | parados [nao] | limpa | golpe [0/1] | poder 1..5 | segura ACAO SEG | espera SEG
  zoom D | hud [nao] | foto NOME | perto NOME [GRAUS] [DIST] [ALTURA] | ar NOME X Y Z AX AY AZ [ABERTURA]
  estado | recarrega res://ARQ.gd | roda ARQ.gd   (func run(j): j.player, j.director, j.shot(nome), j.check(ok, texto))

Exemplo: python tools/jogo.py --quem druida --pasta C:/fotos faz "classe druid primal" "nivel 40" "poder 1" "espera 1" "foto gorila"

Fecha sozinho quando o usuário abre o jogo dele (EcosDoErmo.exe), após 20 min sem uso e com pouca memória.
Serve para ajustar. A conferência final é sempre com o jogo aberto do zero, e FPS nunca se mede aqui.
"""
import argparse, ctypes, json, os, shlex, shutil, subprocess, sys, tempfile, time, uuid
from ctypes import wintypes
from pathlib import Path

PROJECT = Path(__file__).resolve().parent.parent
BOX = Path(tempfile.gettempdir()) / "ecos-jogo-aberto"
READY, LOCK, LOG, VIGIA, STOP = (BOX / n for n in ("pronto.json", "ocupado.json", "jogo.log", "vigia.json", "fechar"))
LOCK_FOR, IDLE_FOR = 600, 1200
NEED_MB, FLOOR_MB = 4000, 900
WATCHED = ("scripts", "scenes", "shaders", "assets")
KINDS = {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres", ".res", ".glb", ".png", ".jpg", ".json", ".webp"}
HIDDEN = 0x08000000  # sem janela de console
kernel = ctypes.WinDLL("kernel32", use_last_error=True)


class Entry(ctypes.Structure):
    _fields_ = [("size", wintypes.DWORD), ("usage", wintypes.DWORD), ("pid", wintypes.DWORD),
                ("heap", ctypes.c_size_t), ("module", wintypes.DWORD), ("threads", wintypes.DWORD),
                ("parent", wintypes.DWORD), ("pri", wintypes.LONG), ("flags", wintypes.DWORD),
                ("exe", wintypes.WCHAR * 260)]


class Memory(ctypes.Structure):
    _fields_ = [("size", wintypes.DWORD), ("load", wintypes.DWORD)] + [(n, ctypes.c_uint64) for n in "abcdefg"]


kernel.CreateToolhelp32Snapshot.restype = wintypes.HANDLE


def processes():
    snap = wintypes.HANDLE(kernel.CreateToolhelp32Snapshot(2, 0))
    e = Entry(size=ctypes.sizeof(Entry))
    found, more = {}, kernel.Process32FirstW(snap, ctypes.byref(e))
    while more:
        found[e.pid] = e.exe
        more = kernel.Process32NextW(snap, ctypes.byref(e))
    kernel.CloseHandle(snap)
    return found


def free_mb():
    m = Memory(size=ctypes.sizeof(Memory))
    kernel.GlobalMemoryStatusEx(ctypes.byref(m))
    return m.b // 2**20


_servers = set()


def user_playing():
    """O cliente do usuário; o EcosDoErmo.exe com --headless é só o servidor."""
    pids = {p for p, exe in processes().items() if exe.lower().startswith("ecosdoermo")}
    _servers.intersection_update(pids)
    for pid in pids - _servers:
        line = subprocess.run(["powershell", "-NoProfile", "-Command",
                               f"(Get-CimInstance Win32_Process -Filter 'ProcessId={pid}').CommandLine"],
                              capture_output=True, text=True, creationflags=HIDDEN).stdout or ""
        if "--headless" not in line:
            return True
        _servers.add(pid)
    return False


def read(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}


def write(path, data):
    tmp = path.with_name(f"{path.name}.{os.getpid()}.tmp")
    tmp.write_text(json.dumps(data), encoding="utf-8")
    os.replace(tmp, path)


def running():
    v = read(VIGIA)
    exe = processes().get(v.get("jogo"), "")
    return v if exe.lower().startswith("godot") else {}


def godot():
    exe = os.environ.get("GODOT") or shutil.which("godot")
    if exe:
        return exe
    base = Path(os.environ["LOCALAPPDATA"]) / "Microsoft/WinGet/Packages"
    hits = [p for p in base.glob("GodotEngine*/Godot_v4*win64.exe")]
    if not hits:
        sys.exit("Godot não encontrado; indique em GODOT=")
    return str(sorted(hits)[-1])


def changed(since):
    out = []
    for top in WATCHED:
        for folder, _, files in os.walk(PROJECT / top):
            for f in files:
                p = os.path.join(folder, f)
                if os.path.splitext(f)[1].lower() in KINDS:
                    try:
                        if os.stat(p).st_mtime > since:
                            out.append("res://" + os.path.relpath(p, PROJECT).replace("\\", "/"))
                    except OSError:
                        pass
    return sorted(out)


def watch():
    """Fica ao lado do jogo e o fecha na hora certa."""
    # Pasta de dados própria: não lê a tela cheia e o som do usuário nem encosta nos saves dele.
    data = BOX / "dados"
    data.mkdir(exist_ok=True)
    with open(LOG, "wb") as log:
        game = subprocess.Popen([godot(), "--path", str(PROJECT), "--position", "-4000,100", "--resolution", "1280x720",
                                 "--script", "res://tests/jogo_aberto.gd", "--", BOX.as_posix()],
                                stdout=log, stderr=log, creationflags=HIDDEN, env={**os.environ, "APPDATA": str(data)})
    write(VIGIA, {"jogo": game.pid, "vigia": os.getpid(), "desde": time.time()})
    why = "o jogo fechou sozinho (ver jogo.log)"
    while game.poll() is None:
        time.sleep(2)
        used = READY.stat().st_mtime if READY.exists() else time.time()
        if STOP.exists():
            why = "pedido para fechar"
        elif user_playing():
            why = "o usuário abriu o jogo dele"
        elif free_mb() < FLOOR_MB:
            why = "pouca memória livre no PC"
        elif time.time() - used > IDLE_FOR:
            why = "20 min sem uso"
        else:
            continue
        game.kill()
        game.wait()
    for p in (READY, VIGIA, LOCK, STOP):
        p.unlink(missing_ok=True)
    (BOX / "motivo.txt").write_text(why, encoding="utf-8")


def open_game():
    if running():
        print("já está aberto")
    else:
        if user_playing():
            sys.exit("NÃO ABRI: o usuário está jogando")
        if free_mb() < NEED_MB:
            sys.exit(f"NÃO ABRI: só {free_mb()} MB livres (preciso de {NEED_MB}); espere os outros testes")
        BOX.mkdir(exist_ok=True)
        for p in BOX.iterdir():
            if p.is_file():
                p.unlink(missing_ok=True)
        subprocess.Popen([sys.executable, __file__, "_vigia"], creationflags=HIDDEN | 0x200, close_fds=True,
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    start = time.time()
    while not READY.exists():
        time.sleep(0.2)
        if (BOX / "motivo.txt").exists() or time.time() - start > 240:
            sys.exit("NÃO FICOU PRONTO: " + str(LOG) + "\n" + "\n".join(errors(0)[-15:]))
    print(f"pronto em {time.time() - start:.1f} s")


def close_game():
    if running():
        STOP.touch()
        while running():
            time.sleep(0.2)
    print("fechado")


def errors(start):
    if not LOG.exists():
        return []
    with open(LOG, "rb") as f:
        f.seek(start)
        text = f.read().decode("utf-8", "replace").splitlines()
    out = []
    for i, line in enumerate(text):
        if "ERROR:" in line:
            out += [line.strip()] + [t.strip() for t in text[i + 1:i + 2] if t.strip().startswith("at:")]
    return out


def take(who):
    """Uma sessão por vez: a pasta de trava é criada de forma atômica para duas não entrarem juntas."""
    gate = BOX / "porta"
    for _ in range(50):
        try:
            gate.mkdir()
            break
        except FileExistsError:
            if time.time() - gate.stat().st_mtime > 10:
                gate.rmdir()
            time.sleep(0.1)
    else:
        sys.exit("OCUPADO: tente de novo")
    try:
        lock = read(LOCK)
        if lock and lock["quem"] != who and time.time() < lock["ate"]:
            sys.exit(f"OCUPADO por '{lock['quem']}' por até {int(lock['ate'] - time.time())} s; não mexi no jogo")
        write(LOCK, {"quem": who, "ate": time.time() + LOCK_FOR})
        return bool(lock) and lock["quem"] == who
    finally:
        gate.rmdir()


def do(args):
    game = running()
    if not game or not READY.exists():
        why = BOX / "motivo.txt"
        sys.exit("O jogo não está aberto" + (f" ({why.read_text(encoding='utf-8')})" if why.exists() else "") + ". Use: abrir")
    if not args.quem:
        sys.exit("diga quem está usando: --quem NOME")
    commands = [shlex.split(c.replace("\\", "/")) for c in args.resto]
    if not commands or not all(commands):
        sys.exit("faltam os comandos")
    if not take(args.quem) and commands[0][0] not in ("classe", "zera"):
        print("aviso: jogo recém-assumido, pode ter sobra de outro teste; comece com 'classe' ou 'zera'")
    old = changed(game["desde"])
    fresh = read(BOX / "trocados.json")
    old = [p for p in old if fresh.get(p, 0) < os.stat(PROJECT / p[6:]).st_mtime]
    if old:
        print(f"DESATUALIZADO: {len(old)} arquivo(s) mudaram desde que abriu: {', '.join(old[:6])}{' ...' if len(old) > 6 else ''}")
    ask, mark, start = uuid.uuid4().hex[:8], LOG.stat().st_size, time.time()
    answer = BOX / f"resposta-{ask}.json"
    write(BOX / "pedido.json", {"id": ask, "comandos": commands, "limite": args.limite,
                                "pasta": Path(args.pasta or BOX / "fotos").resolve().as_posix()})
    while not answer.exists():
        time.sleep(0.03)
        if not running():
            sys.exit("O JOGO FECHOU no meio do pedido:\n" + "\n".join(errors(mark)))
        if time.time() - start > args.limite + 15:
            sys.exit("SEM RESPOSTA (jogo travado?):\n" + "\n".join(errors(mark)))
    reply = read(answer)
    answer.unlink()
    write(LOCK, {"quem": args.quem, "ate": time.time() + LOCK_FOR})
    os.utime(READY)
    print("\n".join(reply["linhas"]))
    for line in reply["linhas"]:
        if line.startswith("trocado "):
            fresh[line[8:]] = start
    write(BOX / "trocados.json", fresh)
    bad = errors(mark)
    if bad:
        print("ERROS NO LOG:\n" + "\n".join(bad[:20]))
    broken = any("SCRIPT ERROR" in b for b in bad)
    print(f"{'ok' if reply['ok'] and not broken else 'FALHOU'} em {time.time() - start:.1f} s")
    sys.exit(0 if reply["ok"] and not broken else 1)


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    sys.stderr.reconfigure(encoding="utf-8")
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--quem")
    p.add_argument("--pasta")
    p.add_argument("--limite", type=float, default=60)
    p.add_argument("acao", choices=["abrir", "faz", "soltar", "ver", "reabrir", "fechar", "_vigia"])
    p.add_argument("resto", nargs="*")
    args = p.parse_args()
    lock = read(LOCK)
    foreign = lock and lock["quem"] != args.quem and time.time() < lock["ate"]
    if args.acao == "_vigia":
        watch()
    elif args.acao == "faz":
        do(args)
    elif args.acao == "abrir":
        open_game()
    elif args.acao == "ver":
        game = running()
        print("aberto" if game else "fechado", f"| {free_mb()} MB livres")
        if game:
            print("com", lock["quem"] if lock and time.time() < lock["ate"] else "ninguém")
            print("mudou desde que abriu:", ", ".join(changed(game["desde"])[:20]) or "nada")
    elif foreign:
        sys.exit(f"OCUPADO por '{lock['quem']}'; não mexi no jogo")
    elif args.acao == "soltar":
        LOCK.unlink(missing_ok=True)
        print("livre")
    else:
        close_game()
        if args.acao == "reabrir":
            open_game()


if __name__ == "__main__":
    main()
