"""Desenha os emojis do jogo (assets/ui/emotes/*.svg), com o contorno preto do resto da arte.
python tools/icons/emotes_svg.py      depois: godot --headless --import"""
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent.parent / "assets/ui/emotes"
INK = "#1a0f0a"
L = f'stroke="{INK}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"'


def face(fill="#ffc93c", shade="#f09a1c", light="#ffe58a"):
    return (f'<circle cx="64" cy="64" r="53" fill="{shade}" stroke="{INK}" stroke-width="7"/>'
            f'<path d="M64 14.5A49.5 49.5 0 0 1 112 76C100 100 40 106 17 78A49.5 49.5 0 0 1 64 14.5Z" fill="{fill}"/>'
            f'<ellipse cx="44" cy="30" rx="15" ry="7" transform="rotate(-28 44 30)" fill="{light}"/>')


def eye(x, y, rx=7, ry=10):
    return f'<ellipse cx="{x}" cy="{y}" rx="{rx}" ry="{ry}" fill="{INK}"/><circle cx="{x + 2}" cy="{y - 4}" r="2.6" fill="#fff"/>'


HEART = "M{x} {b}C{l2} {m} {l} {t2} {l1} {t}C{c1} {t} {x} {q} {x} {q}C{x} {q} {c2} {t} {r1} {t}C{r} {t2} {r2} {m} {x} {b}Z"


def heart(x, y, s, w=5):
    return (f'<g transform="translate({x} {y}) scale({s})"><path d="M0 34C-42 6 -38 -30 -18 -30C-7 -30 0 -21 0 -15C0 -21 7 -30 18 -30C38 -30 42 6 0 34Z" '
            f'fill="#e8303a" stroke="{INK}" stroke-width="{w / s}" stroke-linejoin="round"/>'
            f'<ellipse cx="-17" cy="-17" rx="7" ry="5" transform="rotate(-35 -17 -17)" fill="#ff9c96"/></g>')


ART = {
    "riso": face() + f'<path d="M26 52Q37 38 48 52M80 52Q91 38 102 52" fill="none" {L}/>'
            f'<path d="M34 66H94Q92 98 64 98Q36 98 34 66Z" fill="#7c1f1c" {L}/><path d="M37 68.500H91L89 77H39Z" fill="#fff"/><path d="M48 91Q64 78 80 91Q64 99 48 91Z" fill="#f2675f"/>'
            f'<path d="M20 58Q4 74 12 84Q22 90 26 78Q27 68 20 58Z" fill="#5cc4f5" {L}/><path d="M108 58Q124 74 116 84Q106 90 102 78Q101 68 108 58Z" fill="#5cc4f5" {L}/>',
    "amor": face() + heart(42, 53, 0.52) + heart(86, 53, 0.52) + f'<path d="M40 80H88Q84 102 64 102Q44 102 40 80Z" fill="#7c1f1c" {L}/><path d="M52 96Q64 86 76 96Q64 102 52 96Z" fill="#f2675f"/>',
    "raiva": face("#f2553a", "#b82a1f", "#ff9a78") + eye(44, 62) + eye(84, 62) + f'<path d="M28 42L54 54M100 42L74 54" fill="none" stroke="{INK}" stroke-width="8" stroke-linecap="round"/>'
             f'<path d="M42 92Q64 74 86 92Z" fill="#fff" {L}/><path d="M56 83V91M72 83V91" {L} stroke-width="3"/>',
    "choro": face() + f'<path d="M26 56Q37 64 48 56M80 56Q91 64 102 56M28 42L46 36M100 42L82 36" fill="none" {L}/><path d="M46 96Q64 70 82 96Q64 90 46 96Z" fill="#7c1f1c" {L}/>'
             f'<path d="M29 63H45V108Q37 116 29 108ZM83 63H99V108Q91 116 83 108Z" fill="#5cc4f5" {L}/><path d="M34 68V104M88 68V104" stroke="#c8efff" stroke-width="4" stroke-linecap="round"/>',
    "susto": face("#8fd0f2", "#4d92cf", "#d3f0ff") + '<circle cx="43" cy="54" r="14" fill="#fff" ' + L + '/><circle cx="85" cy="54" r="14" fill="#fff" ' + L + f'/><circle cx="43" cy="55" r="4.500" fill="{INK}"/><circle cx="85" cy="55" r="4.500" fill="{INK}"/>'
             f'<path d="M30 33L46 28M98 33L82 28" fill="none" {L}/><ellipse cx="64" cy="90" rx="12" ry="16" fill="#7c1f1c" {L}/>',
    "estilo": face() + f'<path d="M16 46H112L106 66Q98 74 84 72Q72 70 68 54H60Q56 70 44 72Q30 74 22 66Z" fill="#221a24" {L}/><path d="M28 52L40 52L32 64ZM76 52L88 52L80 64Z" fill="#7f7396"/>'
              f'<path d="M44 86Q70 98 88 80" fill="none" {L} />',
    "duvida": face() + eye(44, 60) + eye(84, 58) + f'<path d="M30 42Q42 34 54 42M74 34Q88 26 100 36" fill="none" {L}/><path d="M50 90Q64 80 80 88" fill="none" {L}/>'
              f'<path d="M88 88Q88 72 104 72Q120 72 119 86Q118 96 106 99V105M106 116V117" fill="none" stroke="{INK}" stroke-width="17" stroke-linecap="round" stroke-linejoin="round"/>'
              '<path d="M88 88Q88 72 104 72Q120 72 119 86Q118 96 106 99V105M106 116V117" fill="none" stroke="#fff" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/>',
    "sono": face() + f'<path d="M26 60Q37 70 48 60M78 60Q89 70 100 60" fill="none" {L}/><ellipse cx="62" cy="88" rx="9" ry="11" fill="#7c1f1c" {L}/>'
            f'<path d="M84 12H104L86 34H106M108 38H121L109 52H122" fill="none" stroke="{INK}" stroke-width="13" stroke-linejoin="round" stroke-linecap="round"/>'
            '<path d="M84 12H104L86 34H106M108 38H121L109 52H122" fill="none" stroke="#bfe6ff" stroke-width="5.500" stroke-linejoin="round" stroke-linecap="round"/>',
    "joia": f'<path d="M12 60H38V112H12Z" fill="#3b6fb5" stroke="{INK}" stroke-width="7" stroke-linejoin="round"/>'
            f'<path d="M38 62Q56 48 56 22Q57 9 69 11Q82 15 77 50H104Q117 52 115 64Q114 70 109 72Q117 78 112 87Q109 91 105 92Q109 99 103 105Q100 108 95 108Q92 116 80 116H56Q46 116 38 108Z" fill="#ffc93c" stroke="{INK}" stroke-width="7" stroke-linejoin="round"/>'
            f'<path d="M88 72H108M88 91H104M84 108H95" {L}/><path d="M63 22Q64 40 54 56" fill="none" stroke="#ffe58a" stroke-width="6" stroke-linecap="round"/>',
    "coracao": heart(64, 64, 1.5, 7),
    "fogo": f'<path d="M66 8Q70 30 88 44Q94 36 92 26Q116 50 112 80Q106 118 64 120Q22 118 16 82Q14 60 30 42Q32 54 42 58Q40 28 66 8Z" fill="#f0502a" stroke="{INK}" stroke-width="7" stroke-linejoin="round"/>'
            '<path d="M66 44Q72 62 86 70Q96 92 82 106Q72 114 62 114Q38 112 36 90Q36 80 44 72Q48 80 54 80Q54 58 66 44Z" fill="#ffb02e"/><path d="M64 80Q78 92 74 104Q70 112 62 112Q50 110 50 98Q52 90 64 80Z" fill="#fff0a0"/>',
    "caveira": f'<path d="M64 10Q114 10 114 56Q114 76 98 86V102Q98 114 86 114H42Q30 114 30 102V86Q14 76 14 56Q14 10 64 10Z" fill="#f1e8d4" stroke="{INK}" stroke-width="7" stroke-linejoin="round"/>'
               f'<path d="M100 28Q108 60 92 78Q98 84 92 110H84Q92 90 78 84Q104 66 100 28Z" fill="#cbbd9f"/><ellipse cx="42" cy="58" rx="14" ry="16" fill="{INK}"/><ellipse cx="86" cy="58" rx="14" ry="16" fill="{INK}"/>'
               f'<path d="M64 72L56 86H72Z" fill="{INK}"/><path d="M50 98V112M64 98V112M78 98V112" {L}/>',
}

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name, body in ART.items():
        (OUT / f"{name}.svg").write_text(f'<svg xmlns="http://www.w3.org/2000/svg" width="192" height="192" viewBox="0 0 128 128">{body}</svg>\n', encoding="utf-8", newline="\n")
    print(len(ART), "emojis em", OUT)
