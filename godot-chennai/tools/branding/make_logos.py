"""Writes the Madras 24/7 logo variants as SVG (brand agent).

Each variant has a background (full bleed) and a foreground drawn in a 512 x 512 space whose
content stays inside a circle of radius FG_R around (256, 256). Outputs per variant:
  <out>/<id>.svg          full launcher icon (rounded square, 512)
  <out>/<id>_fg.svg       Android adaptive foreground (432, transparent, content in the safe circle)
  <out>/<id>_bg.svg       Android adaptive background (432, full bleed)
Text is drawn as stroked paths (no fonts), so any SVG renderer draws the same picture.
"""
import sys
from pathlib import Path

FG_R = 190.0  # content radius in the 512 space
SAFE_R = 132.0  # Android: 66 dp safe circle of the 108 dp canvas -> radius 132 px at 432
NAVY = "#141b26"
NIGHT = "#1f2b45"
AMBER = "#ffb703"
SUN = "#ffcf4a"
SAFFRON = "#f08a24"
CREAM = "#f4efe6"
TEAL = "#2f8f9d"


def digits(text: str, x: float, y: float, h: float, color: str, width: float) -> str:
    """'24/7' and similar as stroked strokes. Each glyph lives in a 10 x 16 box."""
    glyph = {
        "2": "M1 4.5 C1 1.5 3 0 5 0 C7.5 0 9 1.8 9 4 C9 6.5 7 8.5 1 16 H9.5",
        "4": "M7.5 16 V0 L0.5 11 H10",
        "7": "M0.5 0 H9.5 L3.5 16",
        "/": "M2.5 16.5 L7.5 -0.5",
        "M": "M0.5 16 V0 L5 10 L9.5 0 V16",
    }
    adv = {"2": 11.5, "4": 11.5, "7": 11.0, "/": 9.0, "M": 12.0}
    s = h / 16.0
    total = sum(adv[c] for c in text) - 1.5
    cx = x - total * s / 2.0
    parts = []
    for c in text:
        parts.append(f'<path transform="translate({cx:.2f} {y:.2f}) scale({s:.4f})" d="{glyph[c]}" />')
        cx += adv[c] * s
    return (f'<g fill="none" stroke="{color}" stroke-width="{width / s:.3f}" stroke-linecap="round" '
            f'stroke-linejoin="round">' + "".join(parts) + "</g>")


def gopuram(cx: float, base_y: float, w: float, h: float, color: str, detail: str | None = None) -> str:
    """A temple-tower outline in the South Indian style: stepped tiers tapering to a barrel roof
    with five finials. Generic, not a copy of one temple."""
    tiers = 6
    top_w = w * 0.46
    roof_h = h * 0.12
    body_h = h - roof_h
    pts = []
    left = []
    right = []
    band = body_h / tiers * 0.2
    for i in range(tiers + 1):
        t = i / tiers
        y = base_y - body_h * t
        half = (w + (top_w - w) * t) / 2.0
        if i == 0 or i == tiers:
            left.append((cx - half, y))
            right.append((cx + half, y))
            continue
        # A cornice band: straight out, straight up, straight back in (a horizontal moulding).
        ledge = w * 0.045
        left += [(cx - half, y), (cx - half - ledge, y), (cx - half - ledge, y - band), (cx - half, y - band)]
        right += [(cx + half, y), (cx + half + ledge, y), (cx + half + ledge, y - band), (cx + half, y - band)]
    top_y = base_y - body_h
    # Barrel roof: a wide shala with curled ends.
    rw = top_w * 0.62
    roof = (f"L{cx + top_w / 2:.1f} {top_y:.1f} L{cx + rw:.1f} {top_y:.1f} "
            f"C{cx + rw + 6:.1f} {top_y - roof_h * 0.9:.1f} {cx + rw * 0.4:.1f} {top_y - roof_h:.1f} {cx:.1f} {top_y - roof_h:.1f} "
            f"C{cx - rw * 0.4:.1f} {top_y - roof_h:.1f} {cx - rw - 6:.1f} {top_y - roof_h * 0.9:.1f} {cx - rw:.1f} {top_y:.1f} "
            f"L{cx - top_w / 2:.1f} {top_y:.1f}")
    path = f"M{left[0][0]:.1f} {left[0][1]:.1f} "
    path += " ".join(f"L{x:.1f} {y:.1f}" for x, y in left[1:])
    path += f" L{cx - top_w / 2:.1f} {top_y:.1f} "
    # roof goes from the left top across to the right top: draw it reversed for a clean outline
    path = f"M{left[0][0]:.1f} {left[0][1]:.1f} " + " ".join(f"L{x:.1f} {y:.1f}" for x, y in left[1:])
    path += (f" L{cx - rw:.1f} {top_y:.1f} C{cx - rw - 6:.1f} {top_y - roof_h * 0.9:.1f} {cx - rw * 0.4:.1f} {top_y - roof_h:.1f} {cx:.1f} {top_y - roof_h:.1f}"
             f" C{cx + rw * 0.4:.1f} {top_y - roof_h:.1f} {cx + rw + 6:.1f} {top_y - roof_h * 0.9:.1f} {cx + rw:.1f} {top_y:.1f}")
    path += " " + " ".join(f"L{x:.1f} {y:.1f}" for x, y in reversed(right)) + " Z"
    del roof
    out = f'<path d="{path}" fill="{color}" />'
    # Finials (kalasam) on the roof ridge.
    fy = top_y - roof_h
    for k in range(5):
        fx = cx + (k - 2) * rw * 0.36
        out += (f'<path d="M{fx - 4.5:.1f} {fy + 2:.1f} Q{fx - 5:.1f} {fy - 9:.1f} {fx:.1f} {fy - 16:.1f} '
                f'Q{fx + 5:.1f} {fy - 9:.1f} {fx + 4.5:.1f} {fy + 2:.1f} Z" fill="{color}" />')
    if detail:
        # Doorway and tier windows in the detail colour.
        dw = w * 0.16
        out += (f'<path d="M{cx - dw / 2:.1f} {base_y:.1f} V{base_y - body_h / tiers * 0.95:.1f} '
                f'Q{cx:.1f} {base_y - body_h / tiers * 1.35:.1f} {cx + dw / 2:.1f} {base_y - body_h / tiers * 0.95:.1f} V{base_y:.1f} Z" fill="{detail}" />')
        for i in range(1, tiers):
            y = base_y - body_h * (i + 0.45) / tiers
            ww = w * 0.05 * (1.0 - i / tiers * 0.4)
            out += f'<rect x="{cx - ww / 2:.1f}" y="{y - ww:.1f}" width="{ww:.1f}" height="{ww * 1.6:.1f}" rx="{ww / 2:.1f}" fill="{detail}" />'
    return out


def waves(cx: float, y: float, w: float, color: str, width: float, rows: int = 2, gap: float = 16.0) -> str:
    out = ""
    for r in range(rows):
        yy = y + r * gap
        n = 4
        seg = w / n
        x0 = cx - w / 2 + (seg / 2 if r % 2 else 0)
        d = f"M{x0:.1f} {yy:.1f}"
        for i in range(n - (1 if r % 2 else 0)):
            d += f" q{seg / 4:.1f} {-seg / 6:.1f} {seg / 2:.1f} 0 t{seg / 2:.1f} 0"
        out += f'<path d="{d}" fill="none" stroke="{color}" stroke-width="{width}" stroke-linecap="round" />'
    return out


def split_disc(cx: float, cy: float, r: float, day: str, night: str, angle: float = 0.0) -> str:
    """A disc: the left half day (sun), the right half night with a crescent cut-out."""
    return (f'<g transform="rotate({angle} {cx} {cy})">'
            f'<path d="M{cx} {cy - r} A{r} {r} 0 0 0 {cx} {cy + r} Z" fill="{day}" />'
            f'<path d="M{cx} {cy - r} A{r} {r} 0 0 1 {cx} {cy + r} Z" fill="{night}" />'
            f'</g>')


def stars(pts: list[tuple[float, float, float]], color: str) -> str:
    return "".join(f'<circle cx="{x}" cy="{y}" r="{r}" fill="{color}" />' for x, y, r in pts)


# --- variants ------------------------------------------------------------------------------

def v_gopuram_split() -> tuple[str, str]:
    """A: gopuram in front of a day / night disc (sun left, moon right), Marina waves, 24/7."""
    bg = (f'<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">'
          f'<stop offset="0" stop-color="#28354f"/><stop offset="1" stop-color="{NAVY}"/></linearGradient></defs>'
          f'<rect width="512" height="512" fill="url(#g)" />')
    fg = split_disc(256, 206, 132, SUN, CREAM)
    # moon side: a soft crescent shadow and two stars beside it
    fg += (f'<clipPath id="mc"><path d="M256 74 A132 132 0 0 1 256 338 Z" /></clipPath>'
           f'<circle cx="318" cy="186" r="118" fill="{NIGHT}" opacity="0.10" clip-path="url(#mc)" />')
    fg += gopuram(256, 342, 176, 262, NAVY, AMBER)
    fg += waves(256, 362, 250, AMBER, 10, rows=1)
    fg += digits("24/7", 256, 384, 50, CREAM, 11)
    return bg, fg


def v_lighthouse_beam() -> tuple[str, str]:
    """B: a tapering lighthouse with two beams over the waves; sky split day/night diagonally."""
    bg = (f'<rect width="512" height="512" fill="{NIGHT}" />'
          f'<path d="M0 0 H512 L0 512 Z" fill="{SAFFRON}" />'
          f'<path d="M0 0 H360 L0 360 Z" fill="{SUN}" opacity="0.55" />')
    fg = stars([(370, 300, 4), (402, 250, 3), (330, 352, 3), (420, 330, 2.5)], CREAM)
    # beams
    fg += f'<path d="M262 150 L100 96 L100 168 Z" fill="{CREAM}" opacity="0.55" />'
    fg += f'<path d="M262 150 L420 112 L420 176 Z" fill="{CREAM}" opacity="0.35" />'
    # tower
    fg += f'<path d="M232 372 L246 176 H278 L292 372 Z" fill="{CREAM}" />'
    fg += f'<path d="M238 300 H286 L288 326 H236 Z" fill="#c8402a" />'
    fg += f'<path d="M242 236 H282 L284 258 H240 Z" fill="#c8402a" />'
    fg += f'<rect x="240" y="138" width="44" height="40" rx="4" fill="{NAVY}" />'
    fg += f'<rect x="248" y="146" width="28" height="24" rx="3" fill="{SUN}" />'
    fg += f'<path d="M236 140 L262 116 L288 140 Z" fill="{NAVY}" />'
    fg += waves(262, 378, 280, CREAM, 9, rows=2, gap=18)
    fg += digits("24/7", 256, 92, 0.01, CREAM, 1) if False else ""
    return bg, fg


def v_auto_front() -> tuple[str, str]:
    """C: an auto-rickshaw seen from the front (generic, no plate text), 24/7 on its roof strip."""
    bg = (f'<rect width="512" height="512" fill="{NAVY}" />'
          f'<path d="M0 0 H512 V512 Z" fill="{NIGHT}" />'
          f'<circle cx="150" cy="140" r="64" fill="{SUN}" opacity="0.9" />'
          f'<path d="M402 104 a46 46 0 1 0 30 80 a38 38 0 1 1 -30 -80 Z" fill="{CREAM}" />')
    # canopy
    fg = f'<path d="M150 236 C150 150 362 150 362 236 Z" fill="#1b1f24" />'
    fg += f'<rect x="168" y="200" width="176" height="30" rx="8" fill="{AMBER}" />'
    fg += digits("24/7", 256, 206, 18, NAVY, 5.5)
    # windscreen and body
    fg += f'<path d="M164 236 H348 L338 296 H174 Z" fill="#9fc7d0" opacity="0.9" />'
    fg += f'<path d="M160 296 H352 L344 372 H168 Z" fill="{AMBER}" />'
    fg += f'<path d="M232 296 H280 L276 372 H236 Z" fill="#e0a000" />'
    fg += f'<circle cx="256" cy="326" r="18" fill="{CREAM}" stroke="#1b1f24" stroke-width="5" />'
    fg += f'<rect x="214" y="350" width="84" height="16" rx="3" fill="{CREAM}" />'
    # wheel and mudguard
    fg += f'<rect x="236" y="372" width="40" height="34" rx="10" fill="#1b1f24" />'
    fg += f'<rect x="160" y="372" width="30" height="30" rx="8" fill="#1b1f24" />'
    fg += f'<rect x="322" y="372" width="30" height="30" rx="8" fill="#1b1f24" />'
    return bg, fg


def v_monogram() -> tuple[str, str]:
    """D: a bold M whose two posts end in small stepped gopuram tops, the sun setting in its V,
    waves beneath."""
    bg = (f'<defs><linearGradient id="s" x1="0" y1="0" x2="0" y2="1">'
          f'<stop offset="0" stop-color="#2a3a5c"/><stop offset="0.62" stop-color="#b2563a"/>'
          f'<stop offset="1" stop-color="{SAFFRON}"/></linearGradient></defs>'
          f'<rect width="512" height="512" fill="url(#s)" />')
    fg = f'<circle cx="256" cy="286" r="62" fill="{SUN}" />'
    fg += (f'<path d="M112 356 V170 H188 L256 262 L324 170 H400 V356 H340 V266 '
           f'L256 356 L172 266 V356 Z" fill="{NAVY}" />')
    for x in (150, 362):
        # three stepped tiers and a barrel top, like a small gopuram crowning each post
        fg += f'<path d="M{x - 38} 172 L{x - 32} 150 H{x + 32} L{x + 38} 172 Z" fill="{NAVY}" />'
        fg += f'<path d="M{x - 28} 152 L{x - 23} 132 H{x + 23} L{x + 28} 152 Z" fill="{NAVY}" />'
        fg += f'<path d="M{x - 19} 134 L{x - 15} 116 H{x + 15} L{x + 19} 134 Z" fill="{NAVY}" />'
        fg += f'<path d="M{x - 20} 118 C{x - 22} 100 {x + 22} 100 {x + 20} 118 Z" fill="{NAVY}" />'
        for k in (-1, 0, 1):
            fx = x + k * 11
            fg += f'<path d="M{fx - 3.5} 106 Q{fx} 92 {fx + 3.5} 106 Z" fill="{NAVY}" />'
    fg += f'<rect x="92" y="356" width="328" height="12" rx="6" fill="{NAVY}" />'
    fg += waves(256, 394, 260, CREAM, 10, rows=1)
    return bg, fg


VARIANTS = {
    "a_gopuram_split": v_gopuram_split,
    "b_lighthouse": v_lighthouse_beam,
    "c_auto": v_auto_front,
    "d_monogram": v_monogram,
}


def write(out: Path) -> None:
    out.mkdir(parents=True, exist_ok=True)
    for vid, fn in VARIANTS.items():
        bg, fg = fn()
        full = (f'<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">'
                f'<defs><clipPath id="r"><rect width="512" height="512" rx="96" /></clipPath></defs>'
                f'<g clip-path="url(#r)">{bg}{fg}</g></svg>')
        (out / f"{vid}.svg").write_text(full, encoding="utf-8")
        s = SAFE_R / FG_R
        t = 216 - 256 * s
        fg_svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="432" height="432" viewBox="0 0 432 432">'
                  f'<g transform="translate({t:.2f} {t:.2f}) scale({s:.4f})">{fg}</g></svg>')
        (out / f"{vid}_fg.svg").write_text(fg_svg, encoding="utf-8")
        bg_svg = (f'<svg xmlns="http://www.w3.org/2000/svg" width="432" height="432" viewBox="0 0 512 512" '
                  f'preserveAspectRatio="xMidYMid slice">{bg}</svg>')
        (out / f"{vid}_bg.svg").write_text(bg_svg, encoding="utf-8")
        print("wrote", vid)


if __name__ == "__main__":
    write(Path(sys.argv[1]))
