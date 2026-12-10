"""The resource world's landmarks as Blockbench models (the user, 2026-12-10): they were block-outs of plain boxes,
cylinders and cones (godot-game/scripts/world/prop_placeholder.gd). Each model keeps its block-out's size and
footprint, so the block-out's colliders still fit; the game scales the model by SCALE[name] (Blockbench units x
SCALE / 16 = metres).

  stone_arch            plains: sandstone arch of stacked blocks, broken keystone, rubble, orange lichen
  stone_ruin            forest: a ruined wall corner and four broken columns, moss on every ledge
  ice_spire             frost: a stepped ice spire with two smaller ones, snow on the steps, ice shards
  frozen_waterfall      frost: seven frozen columns with icicles and a snow cap, an icy pool at the foot
  hollow_tree           swamp: a giant hollow tree, three plank platforms with lanterns, a ladder, a canopy
  dreadstone_pit        swamp: a dark crater with a red glowing pool and eight leaning dreadstone shards
  log_bridge            forest: a fallen log with a plank walk on top, moss, mushrooms and branch stubs
  obsidian_vent         mountain: a ring of obsidian crystals round a lava vent, a cave mouth behind
  sunken_ruins          swamp: six half-sunk columns and a wall, algae and a water line
  giant_stone_peak_cairn  mountain: a three-layer cairn of stacked stones with snow and lichen
  boulder_light / boulder_dark / boulder_moss   the waterfall's rocks: 1 m boulders the game stretches to size

Usage: python3 build_landmarks.py [names...]
"""
import sys
from landmark_lib import Model, R, material, flat, column, taper, h2

SCALE = {"stone_arch": 4, "stone_ruin": 2, "ice_spire": 4, "frozen_waterfall": 2, "hollow_tree": 4, "dreadstone_pit": 2,
         "log_bridge": 2, "obsidian_vent": 2, "sunken_ruins": 2, "giant_stone_peak_cairn": 1,
         "boulder_light": 1, "boulder_dark": 1, "boulder_moss": 1}

SAND = R("#4e3420 #5e4028 #704c30 #845c38 #986c42 #ab7c4e #bd8e5e #cca070 #d9b384 #e5c79c")
GREY = R("#34342f #404039 #4c4c44 #59594f #66665b #747467 #838374 #929282 #a2a291 #b3b3a3")
MOSS = R("#1a2c12 #243c16 #2f4e1b #3c6120 #4b7426 #5c882d #6f9c36")
LICHEN_O = R("#6a3a12 #8a4e18 #ac6820 #c8842e #dca048")
LICHEN_G = R("#4a5a3a #63744c #7e8f60 #98a876")
ICE = R("#2a4c6a #36608a #4677a6 #5a90c0 #72a8d4 #8cbfe2 #a8d3ee #c6e5f7 #e2f3fd #f6fcff")
SNOW = R("#9fb6ca #b6cada #cad9e6 #dbe6ef #e8f0f6 #f4f8fb #ffffff")
BARK = R("#17110c #211810 #2b2016 #36291c #413222 #4c3b29 #584530 #645038")
LEAF = R("#0f1e0c #152a10 #1c3614 #234318 #2b511d #345f22 #3e6e28 #4a7e30")
PLANK = R("#3a2614 #4a321c #5a3e24 #6a4a2c #7a5834 #8a663e #9a7548")
ROPE = R("#5a4a30 #74613f #8e7a52 #a89466")
LOGB = R("#1e140c #2a1c10 #362416 #432d1c #503722 #5e4229")
RINGS = R("#5e4229 #7a5834 #946c42 #ae8552 #c49c66")
DREAD = R("#0c0305 #140507 #1c070a #25090d #2f0c11 #3a1015 #47151a #561c20")
RED = R("#7a0e14 #a3151d #c81f27 #e6382f #f86a4a #ffa07a")
PIT = R("#070203 #0d0304 #140506 #1b0708 #22090a")
SLIME = R("#16260c #213a10 #2e5214 #3e6c18 #52881c")
OBS = R("#07050b #0c0911 #120d18 #18121f #1f1727 #281e31 #352a40 #4a3f58 #6e6584")
LAVA = R("#6a1a04 #9a3008 #cc500e #f07418 #ff9c34 #ffd078")
BASALT = R("#1a1618 #221d20 #2a2428 #332c31 #3c343a #463d44")
SUNK = R("#1c221c #252d25 #2e382e #384338 #424f42 #4d5b4d #586858 #657565 #728272")
ALGAE = R("#11200c #182c10 #213a14 #2b4818 #36561d")
CAIRN = R("#30343c #3c4048 #484c56 #555a64 #626772 #707580 #7e838e #8d929c #9da2ab #aeb3bb")
LIGHT = R("#3c3c42 #4a4a51 #585860 #66666e #74747c #82828a #909098 #9e9ea6 #acacb3")
DARK = R("#28282e #32323a #3c3c45 #474750 #52525b #5d5d66 #686871 #74747c")
LANTERN = R("#a85a10 #d6861c #f4b03a #ffd670 #fff0b0")
IRON = R("#1a1a1e #26262b #333339 #414148 #505058")


def U(m, s):
    """Metres -> Blockbench units at this model's scale, on the half-unit grid."""
    return h2(m * 16 / s)


def stones(m, name, x0, x1, y0, y1, z0, z1, mat, rows, rng_seed, jitter=1.0, broken=None):
    """Masonry: a wall or pillar box cut into rows of blocks, each row nudged in or out a little so the courses read.
    broken(x) -> top height at x (a jagged ruined top), or None."""
    import random
    rnd = random.Random(rng_seed)
    hs = (y1 - y0) / rows
    long_x = (x1 - x0) >= (z1 - z0)
    span = (x1 - x0) if long_x else (z1 - z0)
    for r in range(rows):
        ya, yb = h2(y0 + r * hs), h2(y0 + (r + 1) * hs)
        n = max(1, round(span / max(6.0, hs * rnd.uniform(1.6, 2.4))))
        cuts = sorted({h2((x0 if long_x else z0) + span * (k + rnd.uniform(-.15, .15) if 0 < k < n else k) / n) for k in range(n + 1)})
        cuts[0], cuts[-1] = (x0, x1) if long_x else (z0, z1)
        for k in range(len(cuts) - 1):
            a, b = cuts[k], cuts[k + 1]
            if b - a < 1:
                continue
            mid = (a + b) / 2
            top = yb
            if broken is not None:
                lim = broken(mid)
                if ya >= lim:
                    continue
                top = min(yb, h2(max(ya + 1, lim)))
            j = h2(rnd.uniform(-jitter, jitter))
            if long_x:
                m.add(f"{name}_{r + 1}_{k + 1}", (a, ya, z0 + j), (b, top, z1 + j), mat)
            else:
                m.add(f"{name}_{r + 1}_{k + 1}", (x0 + j, ya, a), (x1 + j, top, b), mat)


def rubble(m, name, pts, mat, seed):
    import random
    rnd = random.Random(seed)
    for i, (x, z, s) in enumerate(pts):
        w, d, h = max(1, round(s * rnd.uniform(.8, 1.2))), max(1, round(s * rnd.uniform(.8, 1.2))), h2(max(1, s * rnd.uniform(.45, .8)))
        m.add(f"{name}_{i + 1}", (h2(x) - w / 2, 0, h2(z) - d / 2), (h2(x) + w / 2, h, h2(z) + d / 2), mat, (0, rnd.uniform(-40, 40), 0))


# ---- the models -----------------------------------------------------------------------------------------------
def stone_arch():
    s = SCALE["stone_arch"]
    m = Model("stone_arch", seed=11)
    sand = material(SAND, seed=3, strata=1.0, cracks=.12, lichen=(LICHEN_O, .16), base=.52, gain=.24, noise=.2)
    dark = material(SAND, seed=4, strata=1.0, cracks=.1, lichen=(LICHEN_O, .1), base=.38, gain=.2)
    pw, ph, pd = U(6, s), U(26, s), U(7, s)
    for side, nm in ((-1, "l"), (1, "r")):
        cx = side * U(12, s)
        m.group(f"pillar_{nm}")
        stones(m, f"pillar_{nm}", cx - pw / 2, cx + pw / 2, U(3, s), ph, -pd / 2, pd / 2, sand, 8, 70 + side, jitter=1.0)
        m.add(f"plinth_{nm}", (cx - U(4, s), 0, -U(3.75, s)), (cx + U(4, s), U(3, s), U(3.75, s)), dark)
        m.add(f"plinth_lip_{nm}", (cx - U(3.5, s), U(3, s), -U(3.5, s)), (cx + U(3.5, s), U(3, s) + 2, U(3.5, s)), dark)
    m.group("lintel")
    stones(m, "lintel", -U(16, s), U(16, s), ph, U(32, s), -pd / 2, pd / 2, sand, 2, 75, jitter=.5,
           broken=lambda x: U(32, s) - (6 if x > U(9, s) else 0))
    m.add("keystone", (-6, ph - 4, -pd / 2 - 1), (6, U(32, s) + 4, pd / 2 + 1), sand)
    m.add("band", (-U(10, s), U(23.5, s), -U(3, s)), (U(10, s), ph, U(3, s)), dark)
    m.group("rubble")
    rubble(m, "rubble", [(-30, 22, 7), (-22, -26, 5), (36, 24, 6), (58, -20, 8), (64, 18, 4), (-62, -12, 5), (12, 30, 4)], sand, 77)
    m.add("fallen_block", (40, 0, -40), (56, 8, -30), sand, (0, 25, 0))
    m.save(f"scale {s}")


def stone_ruin():
    s = SCALE["stone_ruin"]
    m = Model("stone_ruin", seed=12)
    st = material(GREY, seed=5, cracks=.14, lichen=(LICHEN_G, .14), cover=MOSS, cover_amt=.18, base=.5, gain=.24)
    k = 16 / s
    m.group("back_wall")
    stones(m, "back_wall", -5 * k, 5 * k, 0, 6 * k, h2(-5.6 * k), h2(-4.4 * k), st, 8, 81, jitter=.5,
           broken=lambda x: 6 * k - max(0, (x / k - 1.0)) * 6)
    m.group("side_wall")
    stones(m, "side_wall", h2(-5.6 * k), h2(-4.4 * k), 0, 4 * k, -5 * k + 5, 3 * k, st, 5, 82, jitter=.5,
           broken=lambda z: 4 * k - max(0, z / k) * 4)
    m.group("short_wall")
    stones(m, "short_wall", h2(4.4 * k), h2(5.6 * k), 0, h2(2.2 * k), -5 * k, 0, st, 3, 83, jitter=.5)
    m.group("columns")
    col = material(GREY, seed=6, cracks=.1, lichen=(LICHEN_G, .1), cover=MOSS, cover_amt=.22, base=.58, gain=.22)
    for i in range(4):
        x, z, hgt = h2((-3 + i * 2.2) * k), 4 * k, (3 + i) * k
        m.add(f"col_base_{i + 1}", (x - 7, 0, z - 7), (x + 7, 3, z + 7), st)
        column(m, f"col_{i + 1}", x, z, 3, h2(hgt) - (2 if i < 3 else 0), 5, col)
        if i >= 2:
            m.add(f"col_cap_{i + 1}", (x - 6.5, h2(hgt), z - 6.5), (x + 6.5, h2(hgt) + 3, z + 6.5), st)
    m.add("drum_1", (-10, 0, 46), (6, 9, 55), col, (0, 15, 0))
    m.add("drum_2", (14, 0, 50), (26, 8, 58), col, (0, -30, 0))
    m.group("rubble")
    rubble(m, "rubble", [(30, -20, 5), (34, -8, 4), (-28, 8, 5), (-14, -18, 3), (22, 28, 4)], st, 84)
    m.save(f"scale {s}")


def ice_spire():
    s = SCALE["ice_spire"]
    m = Model("ice_spire", seed=13)
    ice = material(ICE, seed=7, grain=("y", 1.3), cracks=.08, cover=SNOW, cover_amt=.2, base=.5, gain=.3, noise=.18, scale=.08)
    m.group("spire")
    taper(m, "spire", 0, 0, 0, U(46, s), U(7, s), U(.6, s), 12, ice, lean=(4, -2))
    m.group("spire_b")
    taper(m, "spire_b", U(6, s), U(3, s), 0, U(22, s), U(3, s), U(.4, s), 7, ice, rot_y=20, lean=(3, 2))
    m.group("spire_c")
    taper(m, "spire_c", -U(5, s), -U(4, s), 0, U(16, s), U(2.5, s), U(.4, s), 6, ice, rot_y=-15, lean=(-2, -2))
    m.group("shards")
    shard = material(ICE, seed=8, grain=("y", 2), base=.62, gain=.3, noise=.12)
    for i, (x, z, h, a) in enumerate([(40, -10, 20, 20), (-36, 14, 16, -25), (8, 40, 14, 15), (-16, -40, 18, -20), (30, 28, 10, 30)]):
        m.add(f"shard_{i + 1}", (x - 3, 0, z - 3), (x + 3, h, z + 3), shard, (a * .6, a * 2, a), (x, 0, z))
    m.group("snow")
    snow = flat(SNOW, base=.62, gain=.3, seed=9)
    for i, (x, z, w, d) in enumerate([(-30, -6, 26, 40), (26, -26, 30, 22), (18, 34, 34, 20), (-20, 30, 26, 20)]):
        m.add(f"drift_{i + 1}", (x - w / 2, 0, z - d / 2), (x + w / 2, 3, z + d / 2), snow, (0, 15 * i, 0))
    m.save(f"scale {s}")


def frozen_waterfall():
    s = SCALE["frozen_waterfall"]
    k = 16 / s
    m = Model("frozen_waterfall", seed=14)
    ice = material(ICE, seed=10, grain=("y", 1.6), cracks=.06, base=.55, gain=.28, noise=.14, scale=.1)
    m.group("columns")
    for i in range(7):
        h = h2((22 - (i % 3) * 3) * k)
        x, z = h2((-7 + i * 2.3) * k), h2((i % 2) * .8 * k)
        m.add(f"fall_{i + 1}", (x - 9.5, 0, z - 8), (x + 9.5, h, z + 8), ice)
        m.add(f"snow_cap_{i + 1}", (x - 10, h, z - 8.5), (x + 10, h + 3, z + 8.5), flat(SNOW, base=.62, gain=.3, seed=i))
        for j, dx in enumerate((-5, 1, 6)):
            top = h2(h * (.35 + .2 * ((i + j) % 3)))
            m.add(f"icicle_{i + 1}_{j + 1}", (x + dx - 1.5, top - 14 - 4 * j, z + 8), (x + dx + 1.5, top, z + 11), ice)
    m.group("pool")
    pool = material(ICE, seed=11, base=.7, gain=.2, noise=.1, cracks=.12, scale=.06)
    m.add("pool", (-80, 0, 0), (80, 16, 56), pool)
    m.add("pool_snow_l", (-84, 0, 4), (-64, 18, 52), flat(SNOW, base=.6, gain=.3, seed=31))
    m.add("pool_snow_r", (64, 0, 4), (84, 18, 52), flat(SNOW, base=.6, gain=.3, seed=32))
    m.save(f"scale {s}")


def hollow_tree():
    s = SCALE["hollow_tree"]
    m = Model("hollow_tree", seed=15)
    bark = material(BARK, seed=12, grain=("y", 2.2), cover=MOSS, cover_amt=.12, base=.45, gain=.22, noise=.18, wet=.25)
    m.group("trunk")
    taper(m, "trunk", 0, 0, 0, U(40, s) + 8, U(9, s), U(6.5, s), 8, bark, rot_y=5)
    for i in range(6):
        import math
        a = math.radians(i * 60 + 15)
        x, z = h2(math.cos(a) * 34), h2(math.sin(a) * 34)
        m.add(f"root_{i + 1}", (x - 6, 0, z - 14), (x + 6, 22 - (i % 2) * 6, z + 14), bark, (0, -i * 60 - 15, 0), (x, 0, z))
    m.add("hollow", (-10, 0, 30), (10, 28, 38), material(PIT, seed=13, base=.4, gain=.1, noise=.2), cull=False)
    m.add("hollow_rim_top", (-12, 28, 32), (12, 32, 40), bark)
    m.group("platforms")
    plank = material(PLANK, seed=14, grain=("x", 3), base=.5, gain=.24, noise=.12)
    iron = flat(IRON, base=.5, gain=.3, seed=15)
    for i, y in enumerate((14, 24, 33)):
        yu = U(y, s)
        m.add(f"platform_{i + 1}", (0, yu, 12), (56, yu + 2.5, 36), plank, (0, -23, 0), (24, yu, 24))
        m.add(f"rail_{i + 1}", (2, yu + 2.5, 34), (54, yu + 8, 36), plank, (0, -23, 0), (24, yu, 24))
        m.add(f"lantern_frame_{i + 1}", (42, yu + 2.5, 30), (46, yu + 8.5, 34), iron)
        m.add(f"lantern_{i + 1}_glow", (42.5, yu + 3, 30.5), (45.5, yu + 7.5, 33.5), flat(LANTERN, base=.75, gain=.15, seed=16))
    for i in range(10):
        y = 20 + i * 11
        m.add(f"ladder_rung_{i + 1}", (22, y, 25), (32, y + 1.5, 28), plank, (0, -40, 0), (27, y, 26.5))
    m.group("canopy")
    leaves = material(LEAF, seed=17, base=.45, gain=.3, noise=.26, scale=.14, lichen=(R("#4a7e30 #5a8e38 #6a9e40"), .12))
    taper(m, "canopy", 0, 0, U(38, s), U(52, s), U(14, s), U(5, s), 5, leaves, rot_y=10)
    taper(m, "canopy_top", U(3, s), -U(2, s), U(47, s), U(57, s), U(10, s), U(2.5, s), 4, leaves, rot_y=-12)
    for i, (x, z) in enumerate([(-48, 20), (40, -36), (-20, -50), (52, 30)]):
        m.add(f"vine_{i + 1}", (x - 1, 120, z - 1), (x + 1, 152, z + 1), flat(LEAF, base=.5, gain=.2, seed=20 + i))
    m.save(f"scale {s}")


def dreadstone_pit():
    s = SCALE["dreadstone_pit"]
    m = Model("dreadstone_pit", seed=16)
    rock = material(DREAD, seed=18, cracks=.1, veins=(RED, .009), base=.45, gain=.22, noise=.2)
    floor = material(PIT, seed=19, base=.45, gain=.15, noise=.3, veins=(RED, .004), lichen=(SLIME, .08))
    m.group("crater")
    m.add("rim_n", (-64, 0, -64), (64, 3, -32), floor)
    m.add("rim_s", (-64, 0, 32), (64, 3, 64), floor)
    m.add("rim_w", (-64, 0, -32), (-32, 3, 32), floor)
    m.add("rim_e", (32, 0, -32), (64, 3, 32), floor)
    m.add("pool_glow", (-32, 0, -32), (32, 1.5, 32), material(RED, seed=20, base=.55, gain=.1, noise=.35, scale=.12))
    import math
    m.group("shards")
    for i in range(8):
        a = i * 2 * math.pi / 8
        x, z = h2(math.cos(a) * 52), h2(math.sin(a) * 52)
        h = 28 + 8 * (i % 3)
        lean = 18 * (1 if i % 2 else -1)
        m.add(f"shard_{i + 1}", (x - 5, 0, z - 5), (x + 5, h, z + 5), rock, (0, -math.degrees(a), lean), (x, 0, z))
        m.add(f"shard_tip_{i + 1}", (x - 3, h, z - 3), (x + 3, h + 6, z + 3), rock, (0, -math.degrees(a), lean), (x, 0, z))
    m.group("rocks")
    rubble(m, "rock", [(-40, 0, 9), (0, -44, 8), (42, 10, 9), (6, 44, 7), (-30, -36, 6), (34, -34, 6)], rock, 85)
    m.save(f"scale {s}")


def log_bridge():
    s = SCALE["log_bridge"]
    m = Model("log_bridge", seed=17)

    def log_paint():
        side = material(LOGB, seed=21, grain=("z", 2.4), cover=MOSS, cover_amt=.14, base=.48, gain=.24, noise=.16)
        ring = flat(RINGS, base=.5, gain=.2, seed=22)

        def paint(X, Y, Z, n, e, cube, face):
            if face in ("north", "south"):
                import numpy as np
                r = np.hypot(X, Y - 7)
                rgb, _ = ring["paint"](X, Y, Z, n, e, cube, face)
                band = (np.floor(r * 1.1) % 2 == 0)
                rgb = np.where(band[..., None], rgb * .82, rgb)
                rgb = np.where((r > 4.5)[..., None], LOGB[2], rgb)
                return rgb, None
            return side["paint"](X, Y, Z, n, e, cube, face)
        return {"paint": paint, "glow": False, "card": False, "skip": ()}
    lp = log_paint()
    m.group("log")
    m.add("log_a", (-5.5, 3.5, -72), (5.5, 10.5, 72), lp)
    m.add("log_b", (-3.5, 1.5, -72), (3.5, 12.5, 72), lp)
    m.add("stub_1", (5, 6, -30), (11, 9, -26), lp, (0, 0, 20), (5, 7, -28))
    m.add("stub_2", (-12, 5, 24), (-5, 8, 28), lp, (0, 0, -15), (-5, 7, 26))
    m.group("walk")
    plank = material(PLANK, seed=23, grain=("x", 3), base=.52, gain=.22, noise=.12)
    for i in range(14):
        z0 = -70 + i * 10
        m.add(f"plank_{i + 1}", (-5, 12, z0), (5, 14.5, z0 + 9), plank, (0, (i % 3 - 1) * 3, 0))
    rope = flat(ROPE, base=.5, gain=.25, seed=24)
    for i, z in enumerate((-60, 0, 60)):
        m.add(f"tie_{i + 1}", (-6, 2, z), (6, 13, z + 1.5), rope)
    m.group("mushrooms")
    cap = flat(R("#5a1a14 #7a2418 #a03420 #c44a2a #dc6a40"), base=.55, gain=.25, seed=25)
    stem = flat(R("#a49482 #c4b49e #ddd0bc"), base=.6, gain=.2, seed=26)
    for i, (x, z) in enumerate([(5.5, 40), (-6, -44), (5.5, -12)]):
        sx = 1 if x > 0 else -1
        x0 = x if sx > 0 else x - 3
        m.add(f"mush_stem_{i + 1}", (x0, 5, z), (x0 + 3, 6.5, z + 2), stem)
        m.add(f"mush_cap_{i + 1}", (x0 - .5, 6.5, z - 1), (x0 + 3.5, 8, z + 3), cap)
    m.save(f"scale {s}")


def obsidian_vent():
    s = SCALE["obsidian_vent"]
    m = Model("obsidian_vent", seed=18)
    obs = material(OBS, seed=27, base=.4, gain=.34, noise=.12, scale=.08, edge=.22, grain=("y", 1.1),
                   veins=(R("#4a3f58 #6e6584 #9a92b0"), .004))
    basalt = material(BASALT, seed=28, cracks=.12, base=.48, gain=.24, noise=.22)
    import math
    m.group("crystals")
    for i in range(7):
        a = i * 2 * math.pi / 7
        x, z = h2(math.cos(a) * 56), h2(math.sin(a) * 56)
        h = 16 + (i % 3) * 12
        rot = -math.degrees(a)
        m.add(f"crystal_{i + 1}", (x - 12, 0, z - 12), (x + 12, h, z + 12), obs, (0, rot, 0), (x, 0, z))
        m.add(f"crystal_tip_{i + 1}", (x - 6, h, z - 6), (x + 6, h + 8, z + 6), obs, (8, rot + 20, -6), (x, h, z))
        m.add(f"shard_{i + 1}", (x + 10, 0, z - 3), (x + 16, 12 + (i % 2) * 6, z + 3), obs, (0, rot, 18), (x + 13, 0, z))
    m.group("vent")
    m.add("vent_rim", (-24, 0, -24), (24, 2, 24), basalt)
    m.add("lava_glow", (-20, 0, -20), (20, 2.5, 20), material(LAVA, seed=29, base=.6, gain=.1, noise=.4, scale=.15))
    for i, (x, z, a) in enumerate([(-30, 10, 30), (26, -22, -20), (8, 34, 70)]):
        m.add(f"lava_crack_{i + 1}_glow", (x - 10, 0, z - 1), (x + 10, 1, z + 1), material(LAVA, seed=30 + i, base=.55, gain=.1, noise=.3), (0, a, 0), (x, 0, z))
    m.group("cave")
    m.add("cave_rock", (-40, 0, -84), (40, 56, -60), basalt)
    m.add("cave_rock_top", (-34, 56, -82), (30, 64, -62), basalt, (0, 0, 4))
    m.add("cave_rock_l", (-48, 0, -80), (-38, 40, -64), basalt, (0, 10, 0))
    m.add("cave_rock_r", (38, 0, -80), (48, 32, -64), basalt, (0, -10, 0))
    m.add("cave_mouth", (-16, 0, -61), (16, 36, -57.5), material(PIT, seed=31, base=.3, gain=.05, noise=.2), cull=False)
    m.save(f"scale {s}")


def sunken_ruins():
    s = SCALE["sunken_ruins"]
    k = 16 / s
    m = Model("sunken_ruins", seed=19, ground=-4)
    st = material(SUNK, seed=32, cracks=.12, cover=MOSS, cover_amt=.2, lichen=(ALGAE, .2), wet=.45, base=.52, gain=.22)
    m.group("columns")
    for i in range(6):
        x, z = h2((-8 + i * 3.2) * k), h2((i % 2) * 4 * k)
        top = h2(-4 + (2 + (i % 3) * 2.2) * k)
        column(m, f"col_{i + 1}", x, z, -4, top, 7, st, rot_y=i * 7)
        if i % 3 == 2:
            m.add(f"col_cap_{i + 1}", (x - 8, top, z - 8), (x + 8, top + 3, z + 8), st)
        else:
            m.add(f"col_break_{i + 1}", (x - 4, top, z - 3), (x + 3, top + 3, z + 4), st, (0, 20, 0))
    m.group("wall")
    stones(m, "wall", -36, 36, -4, 16, -37, -27, st, 3, 91, jitter=.5, broken=lambda x: 16 - max(0, x - 10) * .4)
    m.group("fallen")
    m.add("drum_1", (-20, -4, 10), (-4, 4, 19), st, (0, 30, 0))
    m.add("drum_2", (30, -4, -12), (42, 3, -3), st, (0, -15, 0))
    rubble(m, "rubble", [(-50, -16, 6), (56, 20, 5), (8, -18, 4)], st, 92)
    m.save(f"scale {s}")


def giant_stone_peak_cairn():
    s = SCALE["giant_stone_peak_cairn"]
    m = Model("giant_stone_peak_cairn", seed=20)
    st = material(CAIRN, seed=33, cracks=.1, lichen=(LICHEN_O, .18), cover=SNOW, cover_amt=.22, base=.5, gain=.26)
    import random
    rnd = random.Random(7)
    layers = [(40, 0, 19, 0), (29, 19, 35, 23), (17.5, 35, 49.5, 52)]
    for li, (w, y0, y1, rot) in enumerate(layers):
        m.group(f"layer_{li + 1}")
        n = 4 if li < 2 else 2
        for i in range(n):
            ox = h2(((i % 2) - .5) * w / 2 + rnd.uniform(-1, 1))
            oz = h2(((i // 2) - .5) * w / 2 + rnd.uniform(-1, 1)) if n == 4 else h2(rnd.uniform(-1, 1))
            ww = round(w / 2 + rnd.uniform(1, 3)) if n == 4 else round(w * .6)
            hh = h2((y1 - y0) * rnd.uniform(.85, 1.0))
            m.add(f"stone_{li + 1}_{i + 1}", (ox - ww / 2, y0, oz - ww / 2), (ox + ww / 2, y0 + hh, oz + ww / 2), st,
                  (rnd.uniform(-4, 4), rot + rnd.uniform(-12, 12), rnd.uniform(-4, 4)), (ox, y0, oz))
    m.add("top_stone", (-4, 49.5, -3), (4, 55, 3), st, (0, 30, 6))
    rubble(m, "pebble", [(26, 8, 4), (-25, -10, 3), (6, 27, 3), (-12, 26, 2)], st, 93)
    m.save(f"scale {s}")


def boulder(name, stops, moss=False, seed=0):
    m = Model(name, seed=40 + seed)
    st = material(stops, seed=34 + seed, cracks=.1, base=.5, gain=.26, noise=.2, scale=.3,
                  cover=MOSS if moss else None, cover_amt=.3 if moss else 0, lichen=(LICHEN_G, .1))
    m.add("core", (-6, 0, -6), (6, 13, 6), st)
    m.add("slab_x", (-8, 1, -4), (8, 11, 4), st)
    m.add("slab_z", (-4, 1, -8), (4, 11, 8), st)
    m.add("top", (-4, 13, -4), (4, 16, 4), st)
    m.add("shoulder_x", (-7, 9, -3), (7, 14, 3), st)
    m.add("shoulder_z", (-3, 9, -7), (3, 14, 7), st)
    m.add("foot", (-7, 0, -7), (7, 3, 7), st)
    m.save("1 m boulder")


ALL = {
    "stone_arch": stone_arch, "stone_ruin": stone_ruin, "ice_spire": ice_spire, "frozen_waterfall": frozen_waterfall,
    "hollow_tree": hollow_tree, "dreadstone_pit": dreadstone_pit, "log_bridge": log_bridge, "obsidian_vent": obsidian_vent,
    "sunken_ruins": sunken_ruins, "giant_stone_peak_cairn": giant_stone_peak_cairn,
    "boulder_light": lambda: boulder("boulder_light", LIGHT, seed=1),
    "boulder_dark": lambda: boulder("boulder_dark", DARK, seed=2),
    "boulder_moss": lambda: boulder("boulder_moss", LIGHT, moss=True, seed=3),
}

if __name__ == "__main__":
    for n in (sys.argv[1:] or ALL):
        ALL[n]()
