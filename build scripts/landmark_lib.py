"""Shared builder for the resource world's landmark models (build_landmarks.py).

A Model is a list of cubes, each with a material. Every face is painted in world space (the cube's points after its
rotation), so cracks, strata, moss, snow and grain run on over the edges of neighbouring cubes. A face that is
covered by other cubes, or under the ground, gets no UV. The faces are shelf-packed into the smallest square
texture that fits, padded by fix_texture_bleed.pad_file (no texture bleeding), written as a .bbmodel, and turned
into a .glb by tools/bbmodel_to_gltf.py.

2 texels per Blockbench unit (D-053); sizes are whole or half units so every face is whole texels. Cubes named
*_glow become emissive in the game (bbmodel_to_gltf.py).
"""
import base64, io, json, math, os, shutil, subprocess, sys, uuid
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__)).replace("\\", "/")
ROOT = os.path.dirname(HERE)
REPO_MODELS = ROOT + "/godot-game/assets/models/landmarks/"
HOME_OUT = os.path.expanduser("~").replace("\\", "/") + "/blockbench_models/landmarks/"
PPU = 2
FACES = ("north", "east", "south", "west", "up", "down")
NORMAL = {"north": (0, 0, -1), "south": (0, 0, 1), "east": (1, 0, 0), "west": (-1, 0, 0), "up": (0, 1, 0), "down": (0, -1, 0)}


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def R(s):
    return np.array([hexc(c) for c in s.split()], float)


def ramp(t, stops):
    """t 0..1 -> colour from a list of stops (no blending between stops: crisp pixel bands)."""
    i = np.clip(np.round(np.asarray(t) * (len(stops) - 1)), 0, len(stops) - 1).astype(int)
    return stops[i]


def _hash(ix, iy, iz, seed):
    h = (ix * 374761393 + iy * 668265263 + iz * 1440662683 + seed * 2147483647) & 0xffffffff
    h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
    return ((h ^ (h >> 16)) & 0xffff) / 65535.0


def vnoise(x, y, z, seed=0):
    """Smooth 3D value noise, about one feature per unit."""
    ix, iy, iz = (np.floor(v).astype(np.int64) for v in (x, y, z))
    fx, fy, fz = x - ix, y - iy, z - iz
    fx, fy, fz = (f * f * (3 - 2 * f) for f in (fx, fy, fz))
    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (fx if dx else 1 - fx) * (fy if dy else 1 - fy) * (fz if dz else 1 - fz)
                out = out + w * _hash(ix + dx, iy + dy, iz + dz, seed)
    return out


def fbm(x, y, z, seed=0, oct=3):
    t, a, f, s = 0, 1.0, 1.0, 0
    for o in range(oct):
        t = t + a * vnoise(x * f, y * f, z * f, seed + o * 17)
        s += a
        a *= .5
        f *= 2.03
    return t / s


def rot_matrix(rot):
    """Blockbench order: X, then Y, then Z (matrix Rz * Ry * Rx)."""
    rx, ry, rz = (math.radians(a) for a in rot)
    X = np.array([[1, 0, 0], [0, math.cos(rx), -math.sin(rx)], [0, math.sin(rx), math.cos(rx)]])
    Y = np.array([[math.cos(ry), 0, math.sin(ry)], [0, 1, 0], [-math.sin(ry), 0, math.cos(ry)]])
    Z = np.array([[math.cos(rz), -math.sin(rz), 0], [math.sin(rz), math.cos(rz), 0], [0, 0, 1]])
    return Z @ Y @ X


def face_dims(frm, to, face):
    dx, dy, dz = (to[i] - frm[i] for i in range(3))
    return {"north": (dx, dy), "south": (dx, dy), "east": (dz, dy), "west": (dz, dy), "up": (dx, dz), "down": (dx, dz)}[face]


def face_points(frm, to, face, w, h):
    (x0, y0, z0), (x1, y1, z1) = frm, to
    U, V = np.meshgrid((np.arange(w) + 0.5) / w, (np.arange(h) + 0.5) / h)
    if face == "north": X, Y, Z = x1 - U * (x1 - x0), y1 - V * (y1 - y0), np.full_like(U, z0)
    elif face == "south": X, Y, Z = x0 + U * (x1 - x0), y1 - V * (y1 - y0), np.full_like(U, z1)
    elif face == "east": X, Y, Z = np.full_like(U, x1), y1 - V * (y1 - y0), z1 - U * (z1 - z0)
    elif face == "west": X, Y, Z = np.full_like(U, x0), y1 - V * (y1 - y0), z0 + U * (z1 - z0)
    elif face == "up": X, Y, Z = x0 + U * (x1 - x0), np.full_like(U, y1), z0 + V * (z1 - z0)
    else: X, Y, Z = x0 + U * (x1 - x0), np.full_like(U, y0), z1 - V * (z1 - z0)
    edge = np.minimum(np.minimum(U, 1 - U) * w, np.minimum(V, 1 - V) * h) / PPU   # units from the face's edge
    return X, Y, Z, edge


class Cube:
    def __init__(self, name, frm, to, mat, rot=(0, 0, 0), origin=None, cull=True, solid=True):
        self.name, self.mat, self.cull, self.solid = name, mat, cull, solid
        self.frm = [float(v) for v in frm]
        self.to = [float(v) for v in to]
        for a, b in zip(self.frm, self.to):
            assert b > a, f"{name}: empty cube {frm} {to}"
            assert abs(a * PPU - round(a * PPU)) < 1e-6 and abs(b * PPU - round(b * PPU)) < 1e-6, f"{name}: not on the texel grid {frm} {to}"
        self.rot = tuple(round(((float(r) + 180) % 360) - 180, 3) for r in rot)
        self.origin = [float(v) for v in (origin if origin is not None else [(a + b) / 2 for a, b in zip(self.frm, self.to)])]
        self.M = rot_matrix(self.rot)
        self.Minv = self.M.T

    def world(self, X, Y, Z):
        o = np.array(self.origin)
        P = np.stack([X - o[0], Y - o[1], Z - o[2]], -1) @ self.M.T + o
        return P[..., 0], P[..., 1], P[..., 2]

    def contains(self, X, Y, Z, eps=0.02):
        o = np.array(self.origin)
        P = np.stack([X - o[0], Y - o[1], Z - o[2]], -1) @ self.Minv.T + o
        f, t = self.frm, self.to
        return ((P[..., 0] > f[0] + eps) & (P[..., 0] < t[0] - eps) & (P[..., 1] > f[1] + eps) & (P[..., 1] < t[1] - eps)
                & (P[..., 2] > f[2] + eps) & (P[..., 2] < t[2] - eps))


class Model:
    def __init__(self, name, ground=0.0, seed=1):
        self.name, self.ground, self.seed = name, ground, seed
        self.cubes = []
        self.groups = {}             # group name -> [cube]
        self._group = name

    def group(self, name):
        self._group = name
        return self

    def add(self, name, frm, to, mat, rot=(0, 0, 0), origin=None, cull=True, solid=True):
        c = Cube(name, frm, to, mat, rot, origin, cull, solid)
        c.group = self._group
        self.cubes.append(c)
        self.groups.setdefault(self._group, []).append(c)
        return c

    # ---- painting --------------------------------------------------------------------------------------------
    def _covered(self, cube, X, Y, Z, n):
        """Texels of this face hidden by another solid cube (just outside the face) or under the ground."""
        if not cube.cull:
            return np.zeros(X.shape, bool)
        d = 0.26
        Xo, Yo, Zo = X + n[0] * d, Y + n[1] * d, Z + n[2] * d
        hid = Yo < self.ground - 0.3
        for o in self.cubes:
            if o is cube or not o.solid or o.mat.get("card"):
                continue
            hid |= o.contains(Xo, Yo, Zo)
        return hid

    def paint(self):
        rects = []
        for c in self.cubes:                       # is any of the cube's top open to the sky? (cover drapes over it)
            w, h = (max(1, int(round(v * PPU))) for v in face_dims(c.frm, c.to, "up"))
            X, Y, Z, _ = face_points(c.frm, c.to, "up", w, h)
            X, Y, Z = c.world(X, Y, Z)
            n = c.M @ np.array(NORMAL["up"], float)
            c.top_open = n[1] > .3 and not self._covered(c, X, Y, Z, n).all()
        for c in self.cubes:
            c.faces = {}
            for face in FACES:
                if face in c.mat.get("skip", ()):
                    c.faces[face] = None
                    continue
                w, h = (int(round(v * PPU)) for v in face_dims(c.frm, c.to, face))
                if w == 0 or h == 0:
                    c.faces[face] = None
                    continue
                X, Y, Z, edge = face_points(c.frm, c.to, face, w, h)
                X, Y, Z = c.world(X, Y, Z)
                n = c.M @ np.array(NORMAL[face], float)
                hid = self._covered(c, X, Y, Z, n)
                if hid.all():
                    c.faces[face] = None
                    continue
                rgb, alpha = c.mat["paint"](X, Y, Z, n, edge, c, face)
                if alpha is not None and not alpha.any():
                    c.faces[face] = None
                    continue
                a = np.full(X.shape, 255, np.uint8) if alpha is None else np.where(alpha, 255, 0).astype(np.uint8)
                c.faces[face] = len(rects)
                rects.append({"w": w, "h": h, "rgb": np.clip(rgb, 0, 255).astype(np.uint8), "a": a})
        return rects

    def save(self, scale_note=""):
        rects = self.paint()
        area = sum((r["w"] + 2) * (r["h"] + 2) for r in rects)
        tex = 64
        while True:
            if tex * tex >= area * 1.08:
                ok, pos = self._pack(rects, tex)
                if ok:
                    break
            tex *= 2
            assert tex <= 4096, f"{self.name}: too many texels ({area})"
        img = np.zeros((tex, tex, 4), np.uint8)
        for r, (x, y) in zip(rects, pos):
            img[y:y + r["h"], x:x + r["w"], :3] = r["rgb"]
            img[y:y + r["h"], x:x + r["w"], 3] = r["a"]
        elements = []
        rng_uuid = np.random.default_rng(self.seed)
        uid = lambda: str(uuid.UUID(bytes=bytes(rng_uuid.integers(0, 256, 16, dtype=np.uint8)), version=4))
        for c in self.cubes:
            faces = {}
            for face in FACES:
                k = c.faces[face]
                if k is None:
                    faces[face] = {"uv": [0, 0, 0, 0], "texture": None}
                else:
                    x, y = pos[k]
                    r = rects[k]
                    faces[face] = {"uv": [x, y, x + r["w"], y + r["h"]], "texture": 0}
            e = {"name": c.name, "box_uv": False, "render_order": "default", "locked": False, "export": True, "scope": 0,
                 "allow_mirror_modeling": True, "from": c.frm, "to": c.to, "autouv": 0, "color": 0,
                 "origin": c.origin, "faces": faces, "type": "cube", "uuid": uid()}
            if any(abs(v) > 1e-6 for v in c.rot):
                e["rotation"] = list(c.rot)
            c.uuid = e["uuid"]
            elements.append(e)
        groups, outliner = [], []
        for gname, cubes in self.groups.items():
            g = {"name": gname, "uuid": uid(), "export": True, "locked": False, "scope": 0, "selected": False,
                 "visibility": True, "origin": [0, 0, 0], "rotation": [0, 0, 0], "color": 0, "children": [],
                 "reset": False, "shade": True, "mirror_uv": False, "autouv": 0, "isOpen": True, "primary_selected": False}
            groups.append(g)
            outliner.append({"uuid": g["uuid"], "isOpen": False, "children": [c.uuid for c in cubes]})
        buf = io.BytesIO()
        Image.fromarray(img, "RGBA").save(buf, "PNG")
        src = "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode()
        texture = {"name": f"{self.name}.png", "path": "", "folder": "", "namespace": "", "id": "0", "group": "", "scope": 0,
                   "width": tex, "height": tex, "uv_width": tex, "uv_height": tex, "particle": False,
                   "use_as_default": False, "layers_enabled": False, "sync_to_project": "", "file_format": "png",
                   "render_mode": "default", "render_sides": "double", "wrap_mode": "limited", "pbr_channel": "color",
                   "fps": 7, "force_translucent": False, "frame_time": 1, "frame_order_type": "loop", "frame_order": "",
                   "frame_interpolate": False, "visible": True, "internal": True, "saved": True, "uuid": uid(), "source": src}
        model = {"meta": {"format_version": "5.0", "model_format": "free", "box_uv": False}, "name": self.name,
                 "model_identifier": "", "visible_box": [1, 1, 0], "variable_placeholders": "",
                 "variable_placeholder_buttons": [], "timeline_setups": [], "unhandled_root_fields": {},
                 "resolution": {"width": tex, "height": tex}, "elements": elements, "groups": groups, "outliner": outliner,
                 "textures": [texture], "animations": []}
        os.makedirs(HOME_OUT, exist_ok=True)
        os.makedirs(REPO_MODELS, exist_ok=True)
        path = HOME_OUT + self.name + ".bbmodel"
        with open(path, "w", encoding="utf8", newline="") as fh:
            json.dump(model, fh, indent="\t")
        sys.path.insert(0, HERE)
        import fix_texture_bleed
        fix_texture_bleed.pad_file(path, [HOME_OUT + self.name + ".png"])
        repo = REPO_MODELS + self.name + ".bbmodel"
        shutil.copyfile(path, repo)
        subprocess.run([sys.executable, ROOT + "/tools/bbmodel_to_gltf.py", repo], check=True, stdout=subprocess.DEVNULL)
        print(f"{self.name:28s} {len(self.cubes):4d} cubes  {tex}px texture  {scale_note}")

    @staticmethod
    def _pack(rects, tex, gap=2):
        order = sorted(range(len(rects)), key=lambda i: (-rects[i]["h"], -rects[i]["w"]))
        pos = [None] * len(rects)
        x = y = shelf = 0
        for i in order:
            r = rects[i]
            if r["w"] > tex:
                return False, None
            if x + r["w"] > tex:
                x, y, shelf = 0, y + shelf + gap, 0
            if y + r["h"] > tex:
                return False, None
            pos[i] = (x, y)
            x += r["w"] + gap
            shelf = max(shelf, r["h"])
        return True, pos


# ---- materials ----------------------------------------------------------------------------------------------
LIGHT = np.array([0.35, 0.85, 0.4])
LIGHT /= np.linalg.norm(LIGHT)


def _lit(n):
    return float(np.dot(n, LIGHT))


def material(stops, seed=0, grain=None, cracks=0.0, strata=0.0, cover=None, cover_amt=0.0, lichen=None, edge=0.08,
             base=.5, gain=.22, noise=.22, scale=.18, glow=False, card=False, alpha=None, skip=(), drip=None, wet=0.0, veins=None):
    """A painter for world-space blocky surfaces.
    stops: colour ramp dark -> light. grain: (axis, freq) streaks along an axis (bark, wood, ice).
    cracks: amount of dark crack lines. strata: horizontal bands. cover: (stops) moss/snow on upward faces and tops.
    lichen: (stops, amount) speckled patches. veins: (stops, amount) bright veins (quartz, glowing cracks)."""
    def paint(X, Y, Z, n, e, cube, face):
        lit = _lit(n)
        t = base + gain * lit + noise * (fbm(X * scale, Y * scale, Z * scale, seed) - .5) * 2
        t = t + .06 * (vnoise(X * .9, Y * .9, Z * .9, seed + 5) - .5)
        if grain:
            ax, fq = grain
            q = {"x": (Y, Z), "y": (X, Z), "z": (X, Y)}[ax]
            g = np.sin((q[0] * .9 + q[1] * .7 + 2.5 * fbm(q[0] * .08, q[1] * .08, X * 0 + seed, seed + 9)) * fq)
            t = t + .07 * g
        if strata:
            b = np.sin(Y * .55 + 1.5 * fbm(X * .05, Y * .05, Z * .05, seed + 3))
            t = t + strata * np.where(b > .55, .1, np.where(b < -.7, -.08, 0))
        t = t + edge * np.clip(1 - e / 1.0, 0, 1) * (1 if n[1] > -.5 else -1)          # a soft bevel
        if cracks:
            c = np.abs(fbm(X * .22, Y * .22, Z * .22, seed + 11) - .5)
            t = t - cracks * (c < .022)
        rgb = ramp(np.clip(t, 0, 1), stops)
        if veins:
            vs, va = veins
            v = np.abs(fbm(X * .14 + 3, Y * .14, Z * .14, seed + 21) - .5)
            m = v < va
            rgb = np.where(m[..., None], ramp(np.clip(.55 + .4 * lit + .2 * (vnoise(X, Y, Z, seed + 23) - .5), 0, 1), vs), rgb)
        if lichen:
            ls, la = lichen
            m = (fbm(X * .3, Y * .3, Z * .3, seed + 31) > 1 - la) & (vnoise(X * 1.7, Y * 1.7, Z * 1.7, seed + 33) > .4)
            rgb = np.where(m[..., None], ramp(np.clip(.5 + .3 * lit, 0, 1), ls), rgb)
        if cover is not None and cover_amt:
            up = max(0.0, n[1])
            top = cube.to[1] if not any(cube.rot) else Y.max()
            k = fbm(X * .12, Y * .05, Z * .12, seed + 41)
            m = (up > .5) & (k < .5 + cover_amt)
            if getattr(cube, "top_open", False):
                m = m | ((up <= .5) & (n[1] > -.5) & (Y > top - (cover_amt * 6) * k * 2))
            tc = .45 + .35 * lit + .25 * (vnoise(X * .8, Y * .8, Z * .8, seed + 43) - .5)
            rgb = np.where(m[..., None], ramp(np.clip(tc, 0, 1), cover), rgb)
        if drip is not None:
            ds, da = drip
            m = (n[1] < .5) & (np.abs(np.sin(X * 1.3 + Z * 1.1)) > 1 - da) & ((Y - cube.frm[1]) < 6 * vnoise(X, Z, Y * 0, seed + 51))
            rgb = np.where(m[..., None], ramp(np.clip(.4 + .4 * lit, 0, 1), ds), rgb)
        if wet:
            rgb = rgb * (1 - wet * np.clip(1 - (Y - cube.frm[1]) / 6, 0, 1))[..., None]
        a = None if alpha is None else alpha(X, Y, Z, n, e, cube, face)
        return rgb, a
    return {"paint": paint, "glow": glow, "card": card, "skip": skip}


def flat(stops, base=.55, gain=.25, seed=0, noise=.1, scale=.3, skip=()):
    return material(stops, seed=seed, base=base, gain=gain, noise=noise, scale=scale, edge=.05, skip=skip)


# ---- shape helpers ------------------------------------------------------------------------------------------
def h2(v):
    return round(v * 2) / 2


def column(m, name, cx, cz, y0, y1, r, mat, rot_y=0.0, solid=True):
    """A round-looking column from two crossed boxes (an octagon from above)."""
    a, b = h2(r), h2(r * .62)
    o = [cx, (y0 + y1) / 2, cz]
    m.add(name + "_a", (cx - a, y0, cz - b), (cx + a, y1, cz + b), mat, (0, rot_y, 0), o, solid=solid)
    m.add(name + "_b", (cx - b, y0, cz - a), (cx + b, y1, cz + a), mat, (0, rot_y, 0), o, solid=solid)


def taper(m, name, cx, cz, y0, y1, r0, r1, steps, mat, rot_y=0.0, lean=(0, 0)):
    """A stepped cone or tapering trunk: `steps` stacked columns shrinking from r0 to r1, optionally leaning."""
    hs = (y1 - y0) / steps
    for i in range(steps):
        r = r0 + (r1 - r0) * (i + .5) / steps
        ya, yb = h2(y0 + i * hs), h2(y0 + (i + 1) * hs) + (0.5 if i < steps - 1 else 0)
        f = i / max(1, steps - 1)
        column(m, f"{name}_{i + 1}", h2(cx + lean[0] * f), h2(cz + lean[1] * f), ya, yb, max(.5, r), mat, rot_y + i * 9)
