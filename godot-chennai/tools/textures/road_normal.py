"""Road detail normal map (decision G-971) from a CC0 photograph.

Reads Poly Haven's `asphalt_02` diffuse (CC0, already in the repository as a source under
`assets/buildings/proto_real/textures_src/`), keeps its fine grain (stones and pits, the low
frequencies removed), and turns that height into a tileable tangent-space normal map,
`assets/city/textures/road_normal.png` (512 x 512, imported as a VRAM-compressed normal map).
The ground shader tilts paved surfaces with it on Medium and High, so the sun's glint and the
wet-road shine break up into grain instead of one smooth sheet.

    python3 tools/textures/road_normal.py
"""
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "assets/buildings/proto_real/textures_src/asphalt_02.jpg"
OUT = ROOT / "assets/city/textures/road_normal.png"
SIZE = 512
# Height gain before the slope becomes a normal: about 25 degrees on the strongest stones.
STRENGTH = 3.0


def blur(a: np.ndarray, radius: int) -> np.ndarray:
    """Box blur with wrap-around (keeps the tile seamless)."""
    out = a.copy()
    for axis in (0, 1):
        acc = np.zeros_like(out)
        for d in range(-radius, radius + 1):
            acc += np.roll(out, d, axis=axis)
        out = acc / (2 * radius + 1)
    return out


def main() -> None:
    img = Image.open(SOURCE).convert("L").resize((SIZE, SIZE), Image.LANCZOS)
    h = np.asarray(img, dtype=np.float64) / 255.0
    # High-pass: the grain, not the photograph's light falloff or tar patches.
    h = h - blur(h, 12)
    h = blur(h, 1)
    h /= max(1e-6, np.percentile(np.abs(h), 99))
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * STRENGTH
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * STRENGTH
    n = np.stack([-dx, -dy, np.ones_like(h)], axis=-1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    rgb = np.clip((n * 0.5 + 0.5) * 255.0 + 0.5, 0, 255).astype(np.uint8)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgb, "RGB").save(OUT, optimize=True)
    print(f"{OUT.relative_to(ROOT)}: {SIZE}x{SIZE}, mean z {n[..., 2].mean():.3f}")


if __name__ == "__main__":
    main()
