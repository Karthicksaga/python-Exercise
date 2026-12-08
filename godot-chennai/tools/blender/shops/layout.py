"""The cell layout of ``assets/shops/shop_atlas.png`` (2048 x 2048), shared by the atlas painter
(``build_atlas.py``) and the model builder (``build_shops.py``). Pure Python, no imports from
Blender or Pillow. Cells are squares of 128 or 256 px with 4 px of bleed inside each edge; they
are packed in the order written here, big ones first, so the layout never changes by chance.

A key ``m:<asset>:<image>`` is the diffuse (with ambient occlusion) of a Poly Haven model, a plain
key is a photograph or a painted cell of ``build_atlas.py``.
"""
from __future__ import annotations

ATLAS = 2048
UNIT = 128
PAD = 4


def M(asset: str, image: str | None = None) -> str:
    return f"m:{asset}:{image or asset}"


# model diffuses that are seen large
BIG_MODELS = [M(a) for a in (
    "bananas plastic_monobloc_chair_01 "
    "steel_frame_shelves_01 cardboard_box_01 wooden_display_shelves_01 television_02 boombox metal_jerrycan "
    "small_lpg_tank wooden_bookshelf_worn tool_cart "
    "metal_tool_chest").split()]
BIG_MODELS += [M("book_encyclopedia_set_01", "book_encyclopedia_set_01_cover")]
BIG_MODELS += [M("BarberShopChair_01", "BarberShopChair_01"), M("cement_bag")]

SMALL_MODELS = [M(a) for a in (
    "food_apple_01 food_pomegranate_01 lemon food_lime_01 metal_jug yellow_onion sweet_potato "
    "food_ginger_01 brass_pot_01 brass_pot_02 plastic_thermos oil_tin plastic_jerrycan medical_box "
    "hamburger_buns croissant strawberry_chocolate_cake carrot_cake pipe_wrench combination_wrench "
    "adjustable_wrench screwdrivers_02 cross_pein_hammer measuring_tape_01 spray_paint_bottles "
    "metal_toolbox wooden_ladder potted_plant_04 office_notepads "
    "stationery_supplies tire_pump small_oil_can_01 bench_vice_01").split()]
SMALL_MODELS += [M("boombox", "boombox_speakers"), M("book_encyclopedia_set_01", "book_encyclopedia_set_01_paper"),
                 M("spray_paint_bottles", "spray_paint_bottles_dirty")]

# photographs and painted cells: (key, size)
PAINTED = [
    ("sw", 256),            # flat colour swatches (SWATCHES, 8 x 8)
    ("wood", 256), ("wood_dark", 256), ("ply_paint", 256), ("steel", 256), ("tin", 256), ("shutter", 256),
    ("floor_red", 256), ("floor_con", 256), ("wall_back", 256), ("wall_side", 256), ("hessian", 256),
    ("tarp", 256), ("apron", 256), ("concrete", 256),
    ("fish_silver", 256), ("fish_red", 256), ("carrom", 256),
    ("glasscase", 256), ("books", 256), ("sweets", 256),
    ("ice", 128), ("tomato", 128), ("brinjal", 128), ("greens", 128), ("drumstick", 128), ("phones", 128),
    ("jar_mix", 128), ("jar_murukku", 128), ("jar_biscuit", 128), ("jar_candy", 128), ("packets", 128),
    ("medboxes", 128), ("cartons", 128), ("marigold", 128), ("jasmine", 128), ("leaf", 128), ("cane", 128),
    ("kerb", 128), ("soil", 128), ("rubber", 128), ("tea", 128), ("bread", 128), ("mirror", 128),
    ("fab_jacquard", 128), ("fab_quatrefoil", 128), ("fab_gingham", 128), ("fab_linen", 128),
    ("fab_pattern5", 128), ("fab_pattern7", 128), ("fab_satin", 128),
    ("crate_red", 128), ("crate_blue", 128), ("crate_green", 128), ("wicker", 128), ("tiles", 128), ("magazines", 128),
]

SWATCHES = {
    "white": "#e8e4da", "cream": "#e6d3a3", "teal": "#1f7f78", "teal_l": "#7fc1b5", "black": "#17181a",
    "charcoal": "#33363a", "grey": "#8b8f93", "silver": "#c4c8cc", "red": "#a83226", "maroon": "#6e2430",
    "orange": "#d9761e", "yellow": "#e0b32a", "lime": "#8fae2e", "green": "#2f7040", "blue": "#2d5d9c",
    "blue_l": "#8db4d6", "pink": "#cc6d85", "purple": "#6a3f72", "brown": "#6b4526", "tan": "#b48a5a",
    "juice_orange": "#e38b1c", "juice_red": "#a92a35", "juice_green": "#9bb53a", "juice_yellow": "#e3c13c",
    "juice_pink": "#d4596a", "milk": "#efe6d2", "glass": "#d3dedb", "lamp": "#fdfdf2", "gold": "#b8943c",
    "mint": "#a8cbb0", "salmon": "#d99a82", "sky": "#9fc3d6",
}


HEAPS = ("red", "maroon", "lime", "yellow", "orange", "purple", "green", "tan", "milk", "pink")
PAINTED += [(f"heap_{c}", 128) for c in HEAPS]


def _pack() -> dict[str, tuple[int, int, int, int]]:
    wanted = [(k, s) for k, s in PAINTED] + [(k, 256) for k in BIG_MODELS] + [(k, 128) for k in SMALL_MODELS]
    n = ATLAS // UNIT
    used = [[False] * n for _ in range(n)]
    cells: dict[str, tuple[int, int, int, int]] = {}
    for key, size in sorted(wanted, key=lambda c: -c[1]):  # stable: written order within a size
        u = size // UNIT
        for y in range(0, n - u + 1, u):
            for x in range(0, n - u + 1, u):
                if not any(used[y + j][x + i] for i in range(u) for j in range(u)):
                    break
            else:
                continue
            break
        else:
            raise ValueError(f"the atlas is full at {key}")
        for i in range(u):
            for j in range(u):
                used[y + j][x + i] = True
        assert key not in cells, key
        cells[key] = (x * UNIT, y * UNIT, size, size)
    return cells


CELLS = _pack()


def uv(cell: str, u: float, v: float) -> tuple[float, float]:
    """Blender UV (v up) of the point (u, v) of a cell, v measured from the cell's top.
    ``sw:<name>`` is a colour swatch: every (u, v) lands inside its square."""
    if cell.startswith("sw:"):
        index = list(SWATCHES).index(cell[3:])
        x, y, w, _h = CELLS["sw"]
        step = w / 8
        px = x + (index % 8 + 0.3 + 0.4 * min(1.0, max(0.0, u))) * step
        py = y + (index // 8 + 0.3 + 0.4 * min(1.0, max(0.0, v))) * step
    else:
        x, y, w, h = CELLS[cell]
        px = x + PAD + u * (w - 2 * PAD)
        py = y + PAD + v * (h - 2 * PAD)
    return (px / ATLAS, 1.0 - py / ATLAS)
