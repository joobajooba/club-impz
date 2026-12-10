"""The Clothing traits (implingz_collection.md section 6), shapes from docs/imp-traits/layers/clothing_*.png, fitted to the model.
None is the bare body, so it has no file. Viewer's left is -X (lit); the Imp's own left is +X.
Grid to model: y38->65, y55->27 (crotch), y63->0. Thighs reach x +-18.1, z 16.9 down to y 17, so skirts clear them."""
import math
import sys
import numpy as np
from cloth_lib import *

TORSO = dict(c=(0, 46, 0), r=(19, 28, 15))
_S = S


def S(stops, fabric=.035, **kw):
    """Every outfit paints at 2 px per unit; cloth also gets a fine weave so big faces aren't flat. fabric=0 for metal."""
    if fabric:
        kw['mods'] = list(kw.get('mods', ())) + [weave(fabric)]
    return _S(stops, **kw)


def seam(stops, tone=.2):
    """A dashed stitch line just inside each edge, in a darker shade of the garment."""
    return (stitch(.5, 1.), stops, tone)


def folds(y0, y1, amt=.08, k=.7):
    """Soft vertical folds that fade in toward the hem (y0) and out by y1."""
    def m(P, N, t):
        u = np.where(np.abs(N[..., 0]) > .5, P[..., 2], P[..., 0])
        f = np.clip((y1 - P[..., 1]) / (y1 - y0), 0, 1)
        return t - amt * f * (np.sin(u * k + np.sin(P[..., 1] * .3)) > .55)
    return m


def hem_band(t, sh, hem, g=1., h=2., name='hem'):
    """A raised turned-up hem round the bottom of a top, over the hip box."""
    t.box(name, (-18.5 - g, hem - g / 2, -9.5 - g), (18.5 + g, hem - g / 2 + h, 14.5 + g), sh, bone='Pelvis')


def cuffs(t, sh, part='arm', g=1., h=3.):
    """Raised cuffs at the bottom of short sleeves (part 'arm') or long ones ('fore')."""
    p = PART[part + '_l']
    span = p['to'][1] - p['fr'][1]
    b = .5 if part == 'arm' else 1.5        # the forearm's lowest units are inside the hand
    t.both('cuff', part, sh, g=g, skip_bot=b, skip_top=span + 2 * g - h - b)


def hip(t, sh, hem=27.5, name='hip'):
    """The thighs push out through the pelvis below y 37 (to x +-18.1, z 14), so anything over them needs this."""
    t.box(name, (-18.5, hem, -9.5), (18.5, 37.5, 14.5), sh, bone='Pelvis')


def top(t, sh, hem=28.5, g=.5, **kw):
    t.wrap('body_top', 'chest', sh, g=g, **kw)
    t.wrap('body_low', 'pelvis', sh, g=g, skip_bot=int(round(hem - (27 - g))), **kw)
    hip(t, sh, hem)


def ring(t, name, sh, g, drop, h):
    """A band round the chest, h tall, starting drop below the chin (the head starts at y 63)."""
    skip = int(round(65.12 + g - 63.6)) + drop
    t.wrap(name, 'chest', sh, g=g, skip_top=skip, skip_bot=int(round(22 + 2 * g - skip - h)))


def collar(t, sh, g=1.5, h=4):
    ring(t, 'collar', sh, g, 0, h)


def short(t, sh, g=.5):
    t.both('sleeve', 'arm', sh, g=g)


def long(t, sh, g=.5):
    t.both('sleeve', 'arm', sh, g=g, skip_bot=4)
    t.both('forearm', 'fore', sh, g=g)


def hood(t, sh, ring=None):
    collar(t, ring or sh, g=2, h=5)
    t.box('hood', (-11, 54.5, -15.5), (11, 67.5, -9.5), sh)
    t.mirror('hood_end', (9, 59.5, -11.5), (14, 64.5, 2.5), sh)
    # the hood's rolled lip, a little lighter, so it reads as fabric folded back
    t.box('hood_lip', (-10, 66, -15), (10, 68.5, -10.5), sh)


def hoodie_extras(t, cols, cord='#e8e8e8'):
    """Ribbed waistband and cuffs, and two drawstrings with metal tips hanging from the neck."""
    rib = S(cols, base=.5, gain=.34, mods=[ribbed(1, .1)])
    hem_band(t, rib, 28.5, g=1, h=3)
    cuffs(t, rib, 'fore', g=1, h=3.5)
    c = ['#6d6d6d', '#a8a8a8', cord, '#ffffff', '#ffffff']
    for k, x in enumerate((-7, 7)):
        t.box(f'cord_{k + 1}', (x - .5, 50, 12), (x + .5, 58, 13), S(c, base=.62, gain=.3, per_cube=True, fabric=0), rot=(-5, 0, 0), origin=(x, 58, 12.5))
        t.box(f'aglet_{k + 1}', (x - .5, 48.5, 12.5), (x + .5, 50.5, 13.5), S(['#4a4a4a', '#6d6d6d', '#9a9a9a', '#c8c8c8', '#e8e8e8'], base=.6, gain=.3, per_cube=True, fabric=0), rot=(-5, 0, 0), origin=(x, 58, 12.5))


FEATHER_MASK = lambda cx, cy: (lambda P, N: (N[..., 2] > .5) & (np.abs(((P[..., 0] - cx) * .77 - (P[..., 1] - cy) * .64)) < 2.6 - np.abs((P[..., 0] - cx) * .64 + (P[..., 1] - cy) * .77) * .34))
QUILL = lambda cx, cy: (lambda P, N: (N[..., 2] > .5) & (np.abs((P[..., 0] - cx) * .77 - (P[..., 1] - cy) * .64) < .55) & (np.abs((P[..., 0] - cx) * .64 + (P[..., 1] - cy) * .77) < 9.5))


def tee(t, cols, decals=(), hem=28.5):
    """A short-sleeved tee: stitched side seams, soft hem folds, raised hem and sleeve cuffs, ribbed collar."""
    body = S(cols, **TORSO, base=.58, gain=.42, mods=[fall(28, 40, .12), folds(28, 40, .07)], decals=list(decals))
    top(t, body, hem=hem)
    short(t, S(cols, base=.6, gain=.36, mods=[folds(46, 58, .06, .9)]))
    band = S(cols, base=.56, gain=.36)        # plain bands, no dashed stitching (J00BA 2026-12-10)
    hem_band(t, band, hem, g=1, h=2)
    cuffs(t, band, 'arm', g=1, h=2.5)
    collar(t, S(cols, base=.42, gain=.3, mods=[ribbed(1, .1)]), g=1, h=2.5)


def white_tee():
    t = Cloth('clothing_white_tee')
    tee(t, ['#8e969b', '#b4bdc3', '#bdc4c8', '#e8eaec', '#fdfdfd'])
    t.save()


SKULL = ['......ssssssss......',
         '....sswwwwwwwwss....',
         '...swwwwwwwwwwwws...',
         '..swwwwwwwwwwwwwws..',
         '.swwwwwwwwwwwwwwwws.',
         '.swwwwwwwwwwwwwwwws.',
         'swwwwwwwwwwwwwwwwwws',
         'swwwddddwwwwddddwwws',
         'swwddddddwwddddddwws',
         'swwddddddwwddddddwws',
         'swwwddddwwwwddddwwws',
         '.swwwwwwwddwwwwwwws.',
         '.sswwwwwwddwwwwwwss.',
         '..sswwwwddddwwwwss..',
         '...sswwwwwwwwwwss...',
         '....swwwwwwwwwws....',
         '....swdwdwdwdwws....',
         '....swdwdwdwdwws....',
         '.....swwwwwwwws.....',
         '......ssssssss......']


def blue_skull_tee():
    t = Cloth('clothing_blue_skull_tee')
    b = ['#0d2f6e', '#13449d', '#3f76d8', '#639bff', '#86b3ff']
    tee(t, b, bitmap(SKULL, 0, 59.5, {'w': '#fdfdfd', 's': '#9badb7', 'd': '#1a2a4e'}, cell=.5))
    t.save()


def skelly_tee():
    t = Cloth('clothing_skelly_tee')
    d = ['#12181a', '#1d2528', '#2d3a3f', '#3b4a50', '#4a5a61']

    def ribs(P, N):
        x, y = np.abs(P[..., 0]), P[..., 1]
        f = N[..., 2] > .5
        spine = (x < 1) & (y > 30) & (y < 60)
        rib = (x >= 1) & (x < 9.5 - np.maximum(0, 48 - y) * .22) & (((y + x * .28) % 3.5) < 1.5) & (y > 41) & (y < 59.5)
        collar_bone = (np.abs(y - 59.5 + x * .12) < .75) & (x < 9)
        # two hip wings flaring up and out from the base of the spine
        pelvis = (x >= 1) & (y > 30.5) & (y < 35) & (x < 2.5 + (y - 30.5) * 1.1) & ~((y < 32) & (x > 2.5))
        return f & (spine | rib | collar_bone | pelvis)
    # bone white on the lit side, cooler grey on the shaded side
    tee(t, d, [(ribs, ['#9badb7', '#dbd6d6', '#fdfdfd'], lambda P, N: np.where(P[..., 0] < 1, .95, .45))], hem=26.5)
    t.save()


LIME = ['#3e7410', '#529416', '#66b71b', '#8bfb25', '#a6ff55']


def robinhood_tee():
    t = Cloth('clothing_robinhood_tee')
    logo = [(FEATHER_MASK(1, 49), ['#242424', '#242424'], .5), (QUILL(1, 49), ['#4a4a4a', '#4a4a4a'], .5)]
    tee(t, LIME, logo)
    t.save()


def pocket(t, sh, y0=28.5, y1=38.5):
    t.box('pocket', (-9, y0, 14.5), (9, 37.5, 16.5), sh, bone='Pelvis')
    # a raised top edge, so the pouch reads as sewn on
    t.box('pocket_lip', (-9.5, 36.5, 14), (9.5, 38, 17), sh, bone='Pelvis')


def robinhood_hoodie():
    t = Cloth('clothing_robinhood_hoodie')
    logo = [(FEATHER_MASK(2, 52), ['#222034', '#222034'], .5), (QUILL(2, 52), ['#3a3850', '#3a3850'], .5)]
    sh = S(LIME, **TORSO, base=.58, gain=.42, mods=[fall(28, 40, .14)], decals=logo)
    top(t, sh)
    long(t, S(LIME, base=.58, gain=.34))
    hood(t, S(LIME, base=.5, gain=.34))
    pocket(t, S(LIME, base=.44, gain=.3))
    hoodie_extras(t, LIME, '#222034')
    t.save()


def demon_hoodie():
    t = Cloth('clothing_demon_hoodie')
    g = ['#2d2830', '#403a43', '#575159', '#827986', '#9a91a0']
    face = ['.r................r.',
            '.rr..............rr.',
            '.rrr............rrr.',
            '..rrrRRRRRRRRRRrrr..',
            '...RRRRRRRRRRRRRR...',
            '..RRRRRRRRRRRRRRRR..',
            '.RRRRRRRRRRRRRRRRRR.',
            '.RRddddRRRRRRddddRR.',
            '.RRRddyyRRRRyyddRRR.',
            '.RRRRddRRRRRRddRRRR.',
            '.RRRRRRRRDDRRRRRRRR.',
            '..RRRRRRRRRRRRRRRR..',
            '..RRddddddddddddRR..',
            '...RRdwdwdwdwdwdRR..',
            '....RRddddddddRR....',
            '.....RRRRRRRRRR.....',
            '.......DDDDDD.......']
    dec = bitmap(face, 0, 58.5, {'r': '#ed3838', 'R': '#b71a1a', 'D': '#940e0e', 'd': '#3a0a0a', 'y': '#ffd23a', 'w': '#fdfdfd'}, cell=.5)
    sh = S(g, **TORSO, base=.56, gain=.42, mods=[fall(28, 40, .12)], decals=dec)
    top(t, sh)
    long(t, S(g, base=.56, gain=.34))
    hood(t, S(g, base=.48, gain=.34))
    pocket(t, S(g, base=.4, gain=.28))
    hoodie_extras(t, g, '#d8d0dc')
    t.save()


def vest():
    t = Cloth('clothing_vest')
    w = ['#7f898c', '#a5afb2', '#d1dbe1', '#eef2f4', '#fcfdfd']

    def neck(P, N):
        x, y = np.abs(P[..., 0]), P[..., 1]
        scoop = (y > 54) & (x < 3.5 + (y - 54) * .55) & (np.abs(N[..., 2]) > .5)
        return ~(scoop | ((y > 62.4) & (N[..., 1] > .5)))
    # lit white on the viewer's left half, pale grey on the right (the art's hard split)
    half = lambda P, N, t: t - .3 * (P[..., 0] > 2.5)
    sh = S(w, **TORSO, base=.72, gain=.26, mods=[half, fall(30, 40, .1), ribbed(1, .05)], cut=neck)
    t.wrap('body_top', 'chest', sh, solid=False)
    t.wrap('body_low', 'pelvis', sh, skip_bot=4)
    hip(t, sh, 30.5)
    hem_band(t, S(w, **TORSO, base=.66, gain=.26, mods=[half, ribbed(1, .08)], decals=[seam(w, .45)]), 30.5, g=1, h=2)
    t.save()


def bikini():
    t = Cloth('clothing_bikini')
    p = ['#7a0f57', '#bc1b89', '#e23aa9', '#ff5bcb', '#ff8fdd']

    def top_keep(P, N):
        x, y = np.abs(P[..., 0]), P[..., 1]
        fr, bk = N[..., 2] > .5, N[..., 2] < -.5
        cup = fr & (y > 49.5) & (y < 60) & (np.abs(x - 6) < (60 - y) * .62)
        band = (y > 49.5) & (y < 52.5) & (np.abs(N[..., 1]) < .5)
        # straps go up the front, and on the back stop well below the neck so they stay on the body (J00BA 2026-12-10)
        strap = ((fr & (y > 52)) | (bk & (y > 52) & (y < 58))) & (np.abs(x - 6) < 1.1)
        return cup | band | strap

    def low_keep(P, N):
        x, y = np.abs(P[..., 0]), P[..., 1]
        fr, bk = N[..., 2] > .5, N[..., 2] < -.5
        vee = fr & (y < 36.5) & (y > 27 + x * .5)
        side = (np.abs(N[..., 0]) > .5) & (y > 33) & (y < 37)
        rear = bk & (y < 37) & (y > 27 + x * .3)
        under = N[..., 1] < -.5
        return vee | side | rear | under
    flower = lambda cx, top_: bitmap(['.b.b.', 'bbbbb', '.bcb.', 'bbbbb', '.b.b.'], cx, top_, {'b': '#639bff', 'c': '#bbd0f6'})
    dec_top = flower(-6, 56) + flower(6, 56)
    t.wrap('top', 'chest', S(p, **TORSO, base=.62, gain=.4, cut=top_keep, decals=dec_top), g=.5, solid=False)
    t.box('bottom', (-18.5, 26.5, -9.5), (18.5, 36.5, 14.5), S(p, **TORSO, base=.6, gain=.4, cut=low_keep, decals=flower(0, 35)), bone='Pelvis', solid=False)
    tie = S(p, base=.62, gain=.34, per_cube=True)
    for side in (1, -1):
        sx = 'l' if side > 0 else 'r'
        t.box(f'knot_{sx}', (side * 18.5 - 1, 33.5, 1), (side * 18.5 + 1, 36.5, 4), tie, bone='Pelvis')
        t.box(f'loop_{sx}', (side * 19 - .5, 35, -1), (side * 19 + .5, 38, 2), tie, bone='Pelvis', rot=(-30, 0, 0), origin=(side * 19, 35, 1))
        t.box(f'end_{sx}', (side * 19 - .5, 29.5, 2), (side * 19 + .5, 34, 3), tie, bone='Pelvis', rot=(12, 0, side * 8), origin=(side * 19, 34, 2.5))
    # the back clasp of the top
    t.box('clasp', (-2, 50, -11.5), (2, 52.5, -10.5), tie, rot=(5, 0, 0), origin=(0, 47.12, -.79))
    pet = S(['#3b6ed8', '#4f86ef', '#639bff', '#86b3ff', '#bbd0f6'], base=.7, gain=.3, per_cube=True, fabric=0)
    for k, (x, y, bone) in enumerate(((-6, 54, 'Chest'), (6, 54, 'Chest'), (0, 33, 'Pelvis'))):
        z = 10.5 if bone == 'Chest' else 15
        t.box(f'flower_{k + 1}', (x - 1, y - 1, z), (x + 1, y + 1, z + 1), pet, bone=bone)
    t.save()


def polka_dress():
    t = Cloth('clothing_polka_dress')
    r = ['#430807', '#650f0d', '#9e1d18', '#b82a24', '#cf3a33']

    def dots(P, N):
        u = np.where(np.abs(N[..., 0]) > .5, P[..., 2], P[..., 0])
        v = P[..., 1]
        row = np.floor(v / 4)
        return (np.abs(N[..., 1]) < .5) & (((u + row * 2) % 4) < 1.1) & ((v % 4) < 1.1)

    def neck(P, N):
        x, y = np.abs(P[..., 0]), P[..., 1]
        scoop = (y > 55) & (x < 4 + (y - 55) * .55) & (np.abs(N[..., 2]) > .5)
        return ~(scoop | ((y > 62.4) & (N[..., 1] > .5)))
    sh = S(r, **TORSO, base=.56, gain=.42, decals=[(dots, ['#fdfdfd', '#fdfdfd'], .5)], cut=neck, mods=[fall(14, 44, .16)])
    t.wrap('bodice', 'chest', sh, solid=False)
    sk = S(r, c=(0, 30, 3), r=(26, 36, 22), base=.56, gain=.42, decals=[(dots, ['#fdfdfd', '#fdfdfd'], .5)], mods=[fall(14, 44, .16)])
    t.wrap('waist', 'pelvis', sk)
    hip(t, sk)
    t.box('skirt_1', (-17.5, 20.5, -11.5), (17.5, 27.5, 17.5), sk, bone='Pelvis')
    t.box('skirt_2', (-19, 14.5, -12), (19, 20.5, 19), sk, bone='Pelvis')
    rib = ['#0d0d10', '#1c1c22', '#2e2e36', '#44444e', '#5a5a66']
    t.box('ribbon', (-17.5, 38, -10.5), (17.5, 40.5, 12.5), S(rib, **TORSO, base=.55, gain=.4, fabric=.02), bone='Pelvis')
    bow = S(rib, base=.62, gain=.34, per_cube=True, fabric=.02)
    t.box('bow_knot', (-1.5, 37.5, -12), (1.5, 41, -10)
          , bow, bone='Pelvis')
    t.mirror('bow_loop', (1.5, 37, -12.5), (6, 42, -10.5), bow, bone='Pelvis', rot=(0, 0, -12), origin=(1.5, 39.5, -11.5))
    t.mirror('bow_tail', (1, 29, -12), (2.5, 37.5, -11), bow, bone='Pelvis', rot=(0, 0, 14), origin=(1.5, 37.5, -11.5))
    frill = S(r, base=.5, gain=.4, mods=[lambda P, N, t_: t_ + .14 * ((np.where(np.abs(N[..., 0]) > .5, P[..., 2], P[..., 0]) % 3) < 1.5) - .07])
    t.box('frill', (-19.5, 13, -12.5), (19.5, 15, 19.5), frill, bone='Pelvis')
    t.save()


def puffer():
    t = Cloth('clothing_puffer')
    n = ['#10132a', '#171b34', '#21284e', '#313866', '#455085']
    pad = lambda P, N, t: t + .16 * (np.abs(((P[..., 1] + .5) % 4) - 2) < 1.2) - .14 * (((P[..., 1] + .5) % 4) < .9)
    rg = S(n, **TORSO, base=.52, gain=.42, mods=[pad])
    under = S(n[:3], base=.3, gain=.1)
    t.wrap('under_top', 'chest', under)
    t.wrap('under_low', 'pelvis', under, skip_bot=2)
    # alternating padded rings: real depth, not paint
    for i, (drop, g) in enumerate(((3, 1.5), (7, 1), (11, 1.5), (15, 1))):
        ring(t, f'chest_{i + 1}', rg, g, drop, 4)
    for i, (y1, g) in enumerate(((48.5, 1), (44.5, 1.5), (40.5, 1))):
        p_top = 48 + g
        t.wrap(f'belly_{i + 1}', 'pelvis', rg, g=g, skip_top=int(round(p_top - y1)), skip_bot=int(round((y1 - 4) - (27 - g))))
    t.box('hip_1', (-18.5, 32.5, -11), (18.5, 36.5, 15), rg, bone='Pelvis')
    t.box('hip_2', (-18.5, 28.5, -10), (18.5, 32.5, 14), rg, bone='Pelvis')
    limb = S(n, base=.56, gain=.34, mods=[lambda P, N, t: t - .16 * ((P[..., 1] % 5) < 1)])
    t.both('sleeve', 'arm', limb, g=1, skip_bot=4)
    t.both('forearm', 'fore', limb, g=1)
    collar(t, S(n, base=.46, gain=.34), g=2, h=5)
    t.box('zip', (-1, 28.5, 12), (1, 62.5, 16), S(['#0d0f22', '#10132a', '#171b34', '#21284e', '#313866'], base=.4, gain=.1), bone='Pelvis')
    rib = S(n, base=.42, gain=.3, mods=[ribbed(1, .1)])
    hem_band(t, rib, 28.5, g=1.5, h=2.5)
    cuffs(t, rib, 'fore', g=1.5, h=3)
    t.box('zip_pull', (-1, 58, 15.5), (1, 61.5, 16.5), S(['#5c5c66', '#8a8a96', '#b8b8c4', '#dcdce6', '#f2f2f8'], base=.6, gain=.3, per_cube=True, fabric=0), bone='Pelvis')
    t.save()


def gi():
    t = Cloth('clothing_gi')
    o = ['#5e1403', '#7f1b05', '#c1491b', '#f07219', '#f7933c']
    nv = ['#0b1a33', '#12274c', '#1c3a6c', '#25497f', '#2f5a96']

    def vneck(P, N):
        return (N[..., 2] > .5) & (np.abs(P[..., 0]) < (P[..., 1] - 50) * .62)

    def cross(P, N):
        return (N[..., 2] > .5) & (np.abs((P[..., 0] + (P[..., 1] - 50) * .62)) < .7) & (P[..., 1] > 40) & (P[..., 1] < 50)

    def emblem(P, N):
        return (N[..., 2] > .5) & (((P[..., 0] - 7.5) ** 2 + (P[..., 1] - 54) ** 2) < 11)

    def emblem_core(P, N):
        return (N[..., 2] > .5) & (((P[..., 0] - 7.5) ** 2 + (P[..., 1] - 54) ** 2) < 3)
    sh = S(o, **TORSO, base=.56, gain=.42, decals=[(vneck, nv, .55), (cross, o, .1), (emblem, ['#17140f', '#17140f'], .5), (emblem_core, ['#f4e7c9', '#f4e7c9'], .5)])
    top(t, sh, hem=26.5)
    short(t, S(o, base=.58, gain=.36))
    t.both('wrist', 'fore', S(nv, base=.56, gain=.32), g=.5, skip_top=9, skip_bot=2)
    # navy sash, its knot and hanging ends
    t.box('sash', (-19.5, 33.5, -10.5), (19.5, 38.5, 15.5), S(nv, **TORSO, base=.58, gain=.36), bone='Pelvis')
    t.box('knot', (-3, 32.5, 15.5), (3, 39.5, 17.5), S(nv, base=.62, gain=.3), bone='Pelvis')
    t.mirror('sash_end', (.5, 18.5, 15.5), (4.5, 33.5, 16.5), S(nv, base=.48, gain=.3), bone='Pelvis', rot=(-6, 0, 6), origin=(2.5, 33.5, 16))
    # baggy trousers, gathered at the ankle
    baggy = S(o, base=.56, gain=.4, mods=[lambda P, N, t: t - .1 * ((P[..., 0] * .6 + P[..., 1]) % 7 < 1.4)])
    t.both('thigh', 'thigh', baggy, g=1.5)
    t.both('shin', 'shin', baggy, g=1, skip_bot=5)
    lap = S(nv, base=.62, gain=.34)
    t.box('collar_l', (-1, 44, 10), (3, 62, 11.5), lap, rot=(5, 0, 32), origin=(0, 50, 10.5))
    t.box('collar_r', (-3, 50, 9.5), (1, 62, 11), lap, rot=(5, 0, -32), origin=(0, 50, 10.5))
    t.both('ankle', 'shin', S(o, base=.48, gain=.36, mods=[ribbed(1.5, .12)]), g=1.5, skip_bot=4.5, skip_top=12)
    t.mirror('sash_loop', (2.5, 33, 15.5), (6.5, 39, 17), S(nv, base=.58, gain=.3, per_cube=True), bone='Pelvis', rot=(0, 0, 20), origin=(3, 36, 16))
    t.save()


def trench():
    t = Cloth('clothing_trench')
    k = ['#111014', '#19181d', '#1f2729', '#2c3638', '#3a4749']

    def opening(P, N):
        return ~((N[..., 2] > .5) & (np.abs(P[..., 0]) < 5.5 + np.maximum(0, 45 - P[..., 1]) * .05))
    sh = S(k, **TORSO, base=.56, gain=.42, cut=opening)
    t.wrap('body_top', 'chest', sh, solid=False)
    t.wrap('body_low', 'pelvis', sh, skip_bot=1, solid=False)
    long(t, S(k, base=.56, gain=.34))
    tail = S(k, base=.58, gain=.34, mods=[fall(10, 30, .16)])
    t.mirror('tail_front', (5.5, 8.5, 11), (18.5, 33.5, 14), tail, bone='Pelvis', rot=(-22, 0, 0), origin=(12, 33.5, 12.5))
    t.mirror('tail_side', (16, 8.5, -11), (19, 33.5, 12), tail, bone='Pelvis', rot=(0, 0, 10), origin=(17.5, 33.5, 1))
    t.box('tail_back', (-19, 8.5, -12), (19, 33.5, -9), tail, bone='Pelvis', rot=(5, 0, 0), origin=(0, 33.5, -9.5))
    # wide lapels flaring at the shoulders, a collar behind the neck
    lap = S(k, base=.7, gain=.3)
    t.mirror('lapel', (5, 49, 8.5), (10, 63, 11.5), lap, rot=(-5, 0, 0), origin=(7.5, 56, 10))
    t.mirror('lapel_peak', (9, 57, 6), (18, 62, 10), lap, rot=(0, 0, -18), origin=(11, 59.5, 8))
    t.box('collar_back', (-13, 56, -15), (13, 70, -10), lap)
    # grey belt across the bare torso, with its buckle
    g = ['#3f3f42', '#5b5b5f', '#7a7a7f', '#96969b', '#b0b0b5']
    t.box('belt', (-16.5, 37.5, -10), (16.5, 41.5, 12), S(g, **TORSO, base=.55, gain=.36), bone='Pelvis')
    t.box('buckle', (-3, 36.5, 12), (3, 42.5, 13), S(['#3b3320', '#6d5d30', '#9c8748', '#c2ab62', '#dcc87e'], base=.56, gain=.3), bone='Pelvis')
    ep = S(k, base=.66, gain=.3, per_cube=True)
    t.mirror('epaulette', (9, 61.5, -6), (16, 63.5, 4), ep, rot=(0, 0, -14), origin=(9, 62, 0))
    t.mirror('ep_button', (9.5, 63, -2), (11, 64, 0), S(['#1f1a10', '#3b3320', '#6d5d30', '#9c8748', '#c2ab62'], base=.6, gain=.3, per_cube=True, fabric=0), rot=(0, 0, -14), origin=(9, 62, 0))
    cuffs(t, S(k, base=.62, gain=.3, decals=[seam(k, .55)]), 'fore', g=1, h=3)
    tb = S(['#1f1a10', '#3b3320', '#6d5d30', '#9c8748', '#c2ab62'], base=.62, gain=.3, per_cube=True, fabric=0)
    for k2, y in enumerate((45, 51, 57)):
        t.mirror(f'button_{k2 + 1}', (6.5, y - 1, 10.5), (8.5, y + 1, 11.5), tb)
    t.mirror('belt_loop', (12, 36.5, 11.5), (13.5, 42.5, 12.5), S(k, base=.6, gain=.3, per_cube=True), bone='Pelvis')
    t.save()


def waterproof_coat():
    t = Cloth('clothing_waterproof_coat')
    y = ['#626200', '#98980b', '#d6d600', '#ffff00', '#ffff79']

    def seam(P, N):
        return (N[..., 2] > .5) & (np.abs(P[..., 0]) < 1)
    # plain coat: the diagonal quilt lines are gone (J00BA 2026-12-10), only the centre seam stays
    dec = [(seam, ['#626200', '#626200'], .5)]
    sh = S(y, **TORSO, base=.62, gain=.34, decals=dec)
    t.wrap('body_top', 'chest', sh)
    t.wrap('body_low', 'pelvis', S(y, c=(0, 30, 3), r=(26, 36, 22), base=.62, gain=.34, decals=dec))
    hip(t, S(y, c=(0, 30, 3), r=(26, 36, 22), base=.62, gain=.34, decals=dec))
    sk = S(y, c=(0, 30, 3), r=(26, 36, 22), base=.6, gain=.36, decals=dec, mods=[fall(16, 30, .16)])
    t.box('hem_1', (-17.5, 22.5, -11.5), (17.5, 27.5, 17.5), sk, bone='Pelvis')
    t.box('hem_2', (-19, 16.5, -12.5), (19, 22.5, 18.5), sk, bone='Pelvis')
    long(t, S(y, base=.62, gain=.32))
    ruff = S(y, base=.66, gain=.32, mods=[lambda P, N, t: t - .14 * ((P[..., 0] % 6) < 1)])
    collar(t, ruff, g=4, h=5)
    t.mirror('ruff_tip', (12, 58, -2), (21, 62, 5), ruff, rot=(0, 0, -22), origin=(14, 60, 1.5))
    tog = S(['#3a2a12', '#5c431c', '#7f5f2a', '#a27a38', '#c49a50'], base=.62, gain=.3, per_cube=True, fabric=0)
    for k, yy in enumerate((32, 39, 46, 53)):
        t.box(f'toggle_{k + 1}', (-1.5, yy - .5, 15), (1.5, yy + .5, 16), tog, bone='Pelvis')
    t.mirror('pocket_flap', (5, 30, 14.5), (13, 33, 16), S(y, base=.56, gain=.3, decals=[(stitch(.5, 1.), y, .3)], per_cube=True), bone='Pelvis')
    cuffs(t, S(y, base=.56, gain=.3, decals=[(stitch(.5, 1.), y, .3)]), 'fore', g=1, h=3)
    t.save()


def elegant():
    t = Cloth('clothing_elegant')
    s_ = ['#2f2c29', '#484541', '#696a6a', '#7b777f', '#94909a']

    def shirt(P, N):
        return (N[..., 2] > .5) & (np.abs(P[..., 0]) < (P[..., 1] - 44) * .42)
    btn = [(lambda P, N, yy=yy: (N[..., 2] > .5) & ((P[..., 0] - 1.5) ** 2 + (P[..., 1] - yy) ** 2 < 1.1), ['#24211f', '#24211f'], .5) for yy in (38, 43)]
    pkt = [(lambda P, N: (N[..., 2] > .5) & (np.abs(np.abs(P[..., 0]) - 9) < 3.5) & (np.abs(P[..., 1] - 35) < .55), ['#2f2c29', '#2f2c29'], .5)]
    closure = [(lambda P, N: (N[..., 2] > .5) & (np.abs(P[..., 0] - .5) < .55) & (P[..., 1] < 44), ['#2f2c29', '#2f2c29'], .5)]
    sh = S(s_, **TORSO, base=.56, gain=.4, decals=[(shirt, ['#dfe1e2', '#f6f6f6'], .7)] + closure + pkt)
    top(t, sh)
    long(t, S(s_, base=.56, gain=.34))
    t.mirror('lapel', (3, 45, 8.5), (8, 62, 11.5), S(s_, base=.72, gain=.28), rot=(-5, 0, -14), origin=(5.5, 62, 10))
    tie = ['#b7b69c', '#dbdabc', '#edecdc', '#fbf9dd', '#fdfce9']
    t.box('cravat_knot', (-2.5, 56.5, 9.5), (2.5, 62.5, 12.5), S(tie, base=.6, gain=.3), rot=(-5, 0, 0), origin=(0, 58, 11))
    t.box('cravat', (-2, 47.5, 9.5), (2, 56.5, 11.5), S(tie, base=.5, gain=.3), rot=(-5, 0, 0), origin=(0, 52, 10.5))
    # matching trousers, down to the feet
    tr = S(['#2f2c29', '#3e3b38', '#575556', '#6b686d', '#7f7b83'], base=.56, gain=.36)
    t.both('thigh', 'thigh', tr)
    t.both('shin', 'shin', tr)
    dark = S(['#1d1b19', '#2f2c29', '#484541', '#5b585e', '#6e6a73'], base=.6, gain=.3, per_cube=True, fabric=0)
    for k, y in enumerate((38, 43)):
        t.box(f'button_{k + 1}', (1, y - 1, 11.5), (3, y + 1, 12.5), dark, bone='Pelvis')
    t.mirror('pocket_flap', (5.5, 34, 11), (12.5, 36, 12.5), S(s_, base=.62, gain=.3, per_cube=True), bone='Pelvis')
    t.box('pocket_square', (7, 55, 10.5), (11, 57.5, 11.5), S(['#7a1414', '#a82020', '#c83a3a', '#e05a5a', '#f08080'], base=.62, gain=.3, per_cube=True), rot=(5, 0, 0), origin=(0, 47.12, -.79))
    t.mirror('shirt_point', (1, 59, 10), (4.5, 63, 11.5), S(['#bfc1c2', '#dfe1e2', '#f6f6f6', '#ffffff', '#ffffff'], base=.6, gain=.3, per_cube=True), rot=(5, 0, -25), origin=(1, 63, 10.5))
    cuffs(t, S(['#bfc1c2', '#dfe1e2', '#f6f6f6', '#ffffff', '#ffffff'], base=.6, gain=.3), 'fore', g=.75, h=2)
    crease = lambda P, N, t_: t_ + .1 * (np.abs(N[..., 2]) > .5) * (np.abs(P[..., 0] - np.sign(P[..., 0]) * 11) < .5)
    t.both('trouser_hem', 'shin', S(['#2f2c29', '#3e3b38', '#575556', '#6b686d', '#7f7b83'], base=.5, gain=.34, mods=[crease]), g=1, skip_top=15)
    t.save()


def pyjamas():
    t = Cloth('clothing_pyjamas')
    b = ['#34497c', '#4c69a7', '#7b98d7', '#90abe2', '#a9c0ee']

    def cell(P, N):
        u = np.where(np.abs(N[..., 0]) > .5, P[..., 2], P[..., 0])
        v = P[..., 1]
        side = np.abs(N[..., 1]) < .5
        return u, v, side

    def moon(P, N):
        u, v, side = cell(P, N)
        row = np.floor(v / 12)
        uu = (u + row * 6) % 12 - 6
        vv = v % 12 - 6
        return side & ((uu ** 2 + vv ** 2) < 7.5) & (((uu - 1.3) ** 2 + (vv - .6) ** 2) >= 4)

    def star(P, N):
        u, v, side = cell(P, N)
        row = np.floor((v + 6) / 12)
        uu = (u + row * 6) % 12 - 6
        vv = (v + 6) % 12 - 6
        return side & (((np.abs(uu) < 1.5) & (np.abs(vv) < .5)) | ((np.abs(uu) < .5) & (np.abs(vv) < 1.5)))
    dec = [(moon, ['#b4dbff', '#b4dbff'], .5), (star, ['#f7eaa0', '#f7eaa0'], .5)]
    top(t, S(b, **TORSO, base=.56, gain=.4, decals=dec), hem=28.5)
    short(t, S(b, base=.56, gain=.34, decals=dec))
    collar(t, S(b, base=.34, gain=.28), g=1, h=2)
    t.both('shorts', 'thigh', S(b, base=.54, gain=.36, decals=dec), g=.5)
    pipe = S(['#c9d6f2', '#dfe7f8', '#eef3fc', '#fafcff', '#ffffff'], base=.5, gain=.3)
    hem_band(t, pipe, 28.5, g=1, h=1.5)
    cuffs(t, pipe, 'arm', g=1, h=1.5)
    t.both('leg_cuff', 'thigh', pipe, g=1, skip_top=17)
    t.box('placket', (-1.5, 28, 13.5), (1.5, 48, 14.5), S(b, base=.5, gain=.3), bone='Pelvis')
    btn = S(['#c9b46a', '#e0cc82', '#f2e3a6', '#fff4c8', '#fffbe6'], base=.6, gain=.3, per_cube=True, fabric=0)
    for k, y in enumerate((31, 37, 43)):
        t.box(f'button_{k + 1}', (-1, y - 1, 14.5), (1, y + 1, 15.5), btn, bone='Pelvis')
    t.box('pocket', (3, 51, 10.5), (9, 56, 11.5), S(b, base=.6, gain=.3, decals=[(lambda P, N: P[..., 1] > 55, ['#eef3fc', '#ffffff'], .5)]), rot=(5, 0, 0), origin=(0, 47.12, -.79))
    t.save()


def ragged_vest():
    t = Cloth('clothing_ragged_vest')
    b = ['#2b120e', '#3f1b15', '#663931', '#8f563b', '#a56b4e']

    def wear(P, N, t_):
        x, y, z = P[..., 0], P[..., 1], P[..., 2]
        return t_ - .14 * (np.sin(x * .7 + np.sin(y * .5) * 2) * np.sin(y * .6 + z * .4) > .55)

    def vcut(P, N):
        x, y = np.abs(P[..., 0]), P[..., 1]
        v = (N[..., 2] > .5) & (x < (y - 49) * .7)
        return ~(v | ((y > 62.4) & (N[..., 1] > .5)))

    def jag(P, N):
        u = np.where(np.abs(N[..., 0]) > .5, P[..., 2], P[..., 0])
        return P[..., 1] > 14 + np.abs((u % 8) - 4) * 2.1
    t.wrap('body_top', 'chest', S(b, **TORSO, base=.56, gain=.4, mods=[wear], cut=vcut), solid=False)
    sk = dict(c=(0, 30, 3), r=(26, 36, 22))
    t.wrap('body_low', 'pelvis', S(b, **sk, base=.56, gain=.4, mods=[wear]))
    hip(t, S(b, **sk, base=.56, gain=.4, mods=[wear]))
    t.box('tatters', (-18, 13.5, -11), (18, 27.5, 18), S(b, **sk, base=.54, gain=.4, mods=[wear, fall(14, 27, .12)], cut=jag), bone='Pelvis', faces=('north', 'east', 'south', 'west', 'up'), solid=False)
    for k, (x0, y0, w_, h_, col) in enumerate(((-10, 50, 5, 5, ['#2b2a1e', '#3f3d2b', '#5d5a3f', '#77744f', '#8f8b60']), (5, 32, 6, 5, ['#1e2430', '#2b3445', '#3f4d63', '#566780', '#6d809a']))):
        bone = 'Chest' if y0 > 45 else 'Pelvis'
        z = 10 if bone == 'Chest' else 11.5
        t.box(f'patch_{k + 1}', (x0, y0, z), (x0 + w_, y0 + h_, z + .5), S(col, base=.6, gain=.3, per_cube=True, decals=[(lambda P, N: (edge_dist() < .75) & (edge_dist() >= .25) & ((np.floor((P[..., 0] + P[..., 1]) * 2) % 2) < 1), ['#d8cfa8', '#e8e0c0'], .5)]), bone=bone,
              **({'rot': (5, 0, 0), 'origin': (0, 47.12, -.79)} if bone == 'Chest' else {}))
    thread = S(b, base=.4, gain=.3, per_cube=True)
    for k, (x, a) in enumerate(((-11, 10), (3, -8), (13, 6))):
        t.box(f'thread_{k + 1}', (x, 10.5, 16.5), (x + .5, 14.5, 17), thread, bone='Pelvis', rot=(0, 0, a), origin=(x, 14.5, 16.75))
    t.save()


def worker_vest():
    t = Cloth('clothing_worker_vest')
    l = ['#1d1614', '#2d2321', '#4c413a', '#5b483d', '#6f5a4c']

    def mottle(P, N, t_):
        x, y, z = P[..., 0], P[..., 1], P[..., 2]
        return t_ + .07 * np.sin(x * .55 + y * .2) * np.sin(y * .45 - z * .3 + x * .15)

    def vcut(P, N):
        x, y = np.abs(P[..., 0]), P[..., 1]
        v = (N[..., 2] > .5) & (x < (y - 54) * .7)
        return ~(v | ((y > 62.4) & (N[..., 1] > .5)))
    t.wrap('body_top', 'chest', S(l, **TORSO, base=.56, gain=.4, mods=[mottle], cut=vcut), solid=False)
    t.wrap('body_low', 'pelvis', S(l, **TORSO, base=.56, gain=.4, mods=[mottle]))
    hip(t, S(l, **TORSO, base=.52, gain=.4, mods=[mottle]))
    # short caps on the shoulders
    t.both('cap', 'arm', S(l, base=.58, gain=.36, mods=[mottle]), g=1, skip_bot=9)
    # the bottom ends in a V between the legs, in front and behind
    vee = lambda P, N: P[..., 1] > 13 + np.abs(P[..., 0]) * .85
    apron = S(l, base=.5, gain=.34, mods=[mottle, fall(14, 30, .12)], cut=vee, decals=[seam(['#a89070', '#c8b090'], .5)])
    t.box('apron_front', (-15, 13, 11), (15, 33, 14), apron, bone='Pelvis', rot=(-16, 0, 0), origin=(0, 33, 12.5), solid=False)
    t.box('apron_back', (-15, 13, -12), (15, 33, -9), apron, bone='Pelvis', rot=(14, 0, 0), origin=(0, 33, -10.5), solid=False)
    # grey belt, square bronze buckle
    g = ['#2c2c2e', '#47474a', '#606064', '#7a7a7e', '#94949a']
    t.box('belt', (-19.5, 33.5, -10.5), (19.5, 38.5, 15.5), S(g, **TORSO, base=.52, gain=.34), bone='Pelvis')
    t.box('buckle', (-4, 32, 15.5), (4, 40, 16.5), S(['#4f3412', '#7d5620', '#a97a33', '#c8984a', '#e0b868'], base=.56, gain=.3, decals=[(lambda P, N: (N[..., 2] > .5) & (np.abs(P[..., 0]) < 1.6) & (np.abs(P[..., 1] - 36) < 1.6), ['#2d2321', '#2d2321'], .5)]), bone='Pelvis')
    pk = S(l, base=.6, gain=.34, mods=[mottle], decals=[seam(['#a89070', '#c8b090'], .5)], per_cube=True)
    t.mirror('pocket', (4, 41, 11.5), (11, 47, 12.5), pk, bone='Pelvis')
    t.mirror('pocket_flap', (3.5, 45.5, 12.5), (11.5, 47.5, 13.5), S(l, base=.68, gain=.3, mods=[mottle], per_cube=True), bone='Pelvis')
    rv = S(['#4f3412', '#7d5620', '#a97a33', '#c8984a', '#e0b868'], base=.7, gain=.3, per_cube=True, fabric=0)
    for k, (x, y) in enumerate(((4.5, 46.5), (10.5, 46.5))):
        t.mirror(f'rivet_{k + 1}', (x - .5, y - .5, 13.5), (x + .5, y + .5, 14), rv, bone='Pelvis')
    t.box('prong', (-.5, 33.5, 16.5), (.5, 38.5, 17), S(['#2c2c2e', '#47474a', '#606064', '#7a7a7e', '#94949a'], base=.6, gain=.3, per_cube=True, fabric=0), bone='Pelvis')
    t.save()


def armour():
    t = Cloth('clothing_armour')
    a = ['#282e3a', '#3d4962', '#7d8baa', '#a7b3ce', '#cbdbfc']
    sh = S(a, **TORSO, base=.6, gain=.42, fabric=0, mods=[bevel(.08)])
    t.wrap('breast', 'chest', sh)
    t.wrap('waist', 'pelvis', sh, skip_bot=11)
    # moulded pecs and a six-pack: real plates
    plate = S(a, base=.66, gain=.34, per_cube=True, fabric=0, mods=[bevel(.1)])
    t.mirror('pec', (.5, 50, 9.5), (11.5, 59, 11.5), plate, rot=(-5, 0, 0), origin=(6, 55, 10.5))
    for i, y in enumerate((48.5, 45, 41.5)):
        t.mirror(f'ab_{i + 1}', (.5, y - 3, 11.5), (6.5, y, 12.5), plate, bone='Pelvis')
    # checkered skirt, small blue and white check
    check = lambda P, N: ((np.floor(np.where(np.abs(N[..., 0]) > .5, P[..., 2], P[..., 0]) / 2) + np.floor(P[..., 1] / 2)) % 2) < 1
    ck = S(['#3d5a9e', '#4e6fb5', '#6a8ac7', '#7d9bd6', '#90aee2'], c=(0, 25, 3), r=(26, 30, 22), base=.56, gain=.36, decals=[(check, ['#c6cfe2', '#f2f5fb'], lambda P, N: .5 - .4 * P[..., 0] / 20)])
    hip(t, ck, name='skirt_top')
    t.box('skirt', (-18, 17.5, -11.5), (18, 27.5, 17.5), ck, bone='Pelvis')
    steel = S(a, base=.6, gain=.38, per_cube=True, fabric=0, mods=[bevel(.1)])
    collar(t, S(a, base=.5, gain=.38, fabric=0, mods=[bevel(.1)]), g=1.5, h=3)
    t.mirror('pauldron', (8, 58, -9.5), (17, 64, 7.5), steel, rot=(0, 0, -14), origin=(10, 60, 0))
    t.mirror('pauldron_point', (13, 62, -4), (17, 67, 2), steel, rot=(0, 0, -30), origin=(14, 63, -1))
    stud = S(['#3d4962', '#5d6a85', '#a7b3ce', '#cbdbfc', '#eef3ff'], base=.72, gain=.24, per_cube=True, fabric=0)
    for k, (x, y) in enumerate(((10, 47), (10, 42))):
        t.mirror(f'rivet_{k + 1}', (x - .5, y - .5, 11.5), (x + .5, y + .5, 12), stud, bone='Pelvis')
    t.box('belt', (-19, 36, -10.5), (19, 39.5, 15), S(['#1a1d24', '#262a33', '#363b47', '#474d5c', '#5a6172'], **TORSO, base=.56, gain=.36, decals=[seam(['#6a7186', '#8a91a6'], .5)]), bone='Pelvis')
    t.save()


def bevel(amt=.12, w=.5):
    """Metal plates: a lit bevel round every face edge, so each plate reads as its own piece."""
    return lambda P, N, t: t + amt * (edge_dist() < w)


def arc(t, name, start, angles, seg, th, depth, sh, z0=0., bone='Chest', taper=(0, 0), rim=None, ppu=None, q=.5):
    """A curved plate as a chain of boxes in the front (XY) plane, starting at start (x, y) on the Imp's left (+X),
    each seg long and turned by its angle (degrees, up from horizontal). Mirrored to the right. Returns the tip.
    rim: a shader for raised strips along the plate's front and back edges. q: the size step the boxes snap to."""
    snap = lambda v: max(q, round(v / q) * q)
    x, y = start
    for i, a in enumerate(angles):
        th_i = snap(th - taper[0] * i)
        d_i = snap(depth - taper[1] * i)
        L = seg + q
        fr = (x - q, y - th_i / 2, z0 - d_i / 2)
        to = (x - q + L, y + th_i / 2, z0 + d_i / 2)
        t.mirror(f'{name}_{i + 1}', fr, to, sh, rot=(0, 0, a), origin=(x, y, z0), bone=bone, ppu=ppu)
        if rim:
            # a slim raised lip along the top of the front and back edges, so the white face still shows below it
            for side, zz in (('f', z0 + d_i / 2 - .25), ('b', z0 - d_i / 2 - .5)):
                t.mirror(f'{name}_rim{side}_{i + 1}', (x - q, y + th_i / 2 - .75, zz), (x - q + L, y + th_i / 2 + .25, zz + .75), rim, rot=(0, 0, a), origin=(x, y, z0), bone=bone, ppu=ppu)
        r = math.radians(a)
        x, y = x + seg * math.cos(r), y + seg * math.sin(r)
    return x, y


def smooth(angles):
    """Twice as many angles, the new ones half way between, so a curve has double the segments."""
    out = []
    for a, b in zip(angles, angles[1:] + [angles[-1] + (angles[-1] - angles[-2])]):
        out += [a, (a + b) / 2]
    return out


def battle_armour():
    t = Cloth('clothing_battle_armour')
    b = ['#1a2c39', '#273f50', '#506f96', '#567c94', '#7296b0']
    g = ['#5e4a0e', '#7f6414', '#c89e1f', '#ddc062', '#f6e8ae']
    w = ['#8f8f8a', '#b5b5b0', '#d1d1cd', '#eeede8', '#fdfcf8']
    lit = lambda P, N: .66 - .22 * (P[..., 0] > 0)
    gold_rim = (trim(1), g, lit)
    vgold = (lambda P, N: (N[..., 2] > .5) & (np.abs(np.abs(P[..., 0]) - (P[..., 1] - 47) * .6) < .75) & (P[..., 1] > 47), g, .62)
    seg_line = (lambda P, N: (np.abs(N[..., 1]) < .5) & (((P[..., 1] - .5) % 4.5) < .5), b[:3], .3)
    metal = dict(fabric=0, mods=[bevel(.1)])
    # the plate: a smooth breast with the gold V, segmented belly plates below
    t.wrap('plate_top', 'chest', S(b, **TORSO, base=.56, gain=.42, decals=[vgold], **metal))
    t.wrap('plate_low', 'pelvis', S(b, **TORSO, base=.5, gain=.42, decals=[seg_line], **metal), skip_bot=2)
    hip(t, S(b, **TORSO, base=.46, gain=.42, **metal), 28.5)
    # raised gold collar round the neck, and gold rims down both sides of the breastplate
    collar(t, S(g, base=.58, gain=.34, **metal), g=1.5, h=2.5)
    t.mirror('side_rim', (12, 44, -11), (13.5, 61, 9.5), S(g, base=.56, gain=.3, **metal), rot=(5, 0, 0), origin=(0, 47.12, -.79))
    # overlapping ab plates: each row stands a little proud and tilts out at its bottom edge
    ab = S(b, base=.6, gain=.36, decals=[(trim(.5), b[1:4], .3)], per_cube=True, **metal)
    for i, y in enumerate((45, 41, 37)):
        t.mirror(f'ab_{i + 1}', (.5, y - 4, 11), (9.5, y, 13), ab, bone='Pelvis', rot=(-6, 0, 0), origin=(5, y, 12))
    # back plate with a raised spine ridge
    t.box('spine', (-1.5, 44, -12.5), (1.5, 62, -11), S(b, base=.5, gain=.3, decals=[(lambda P, N: (N[..., 2] < -.5) & (np.abs(P[..., 0]) < .5), g, .55)], **metal), rot=(5, 0, 0), origin=(0, 47.12, -.79))
    # gold waist band with a round blue boss in front
    t.box('band', (-19.5, 33.5, -10.5), (19.5, 37.5, 15.5), S(g, **TORSO, base=.56, gain=.36, decals=[(lambda P, N: np.abs(P[..., 1] - 35.5) < .5, g[:3], .3)], **metal), bone='Pelvis')
    t.box('boss', (-2.5, 33, 15.5), (2.5, 38, 17), S(b, base=.7, gain=.3, decals=[(trim(.5), g, .7)], per_cube=True, **metal), bone='Pelvis')
    # blue shoulder caps under the pads
    cap = S(b, base=.56, gain=.4, decals=[(trim(.75), g, lit)], per_cube=True, **metal)
    t.mirror('shoulder_cap', (7.5, 57, -9.5), (17.5, 64, 7.5), cap, rot=(0, 0, -12), origin=(10, 60, 0))
    # the pads: white plates curving up and out like wings, gold rimmed, the lower plate tucked under the upper
    # gold only round the big top and bottom faces, so the thin sides stay white with a gold line
    def pad_rim(P, N):
        """Gold along the pad's long front and back edges only, so the segments join into one plate."""
        z, fr, to, n = LOC['p'][..., 2], LOC['fr'], LOC['to'], LOC['n']
        if abs(n[2]) > .5:
            return LOC['p'][..., 1] > to[1] - .75
        if abs(n[1]) > .5:
            return (z < fr[2] + .75) | (z > to[2] - .75)
        return np.zeros(z.shape, bool)
    pad_line = lambda P, N: np.zeros(P.shape[:-1], bool)
    pad = S(w, base=.62, gain=.34, decals=[(pad_rim, g, lit), (pad_line, g, .5)], per_cube=True, **metal)
    pad2 = S(w, base=.48, gain=.34, decals=[(pad_rim, g, lit), (pad_line, g, .4)], per_cube=True, **metal)
    # Double detail on the pads (J00BA 2026-12-10): 4 px per unit, twice the segments at half the length for a
    # smoother curve, raised gold rims along both edges, and an engraved gold line with a dark groove down the top.
    def inlay(P, N):
        n, p, fr, to = LOC['n'], LOC['p'], LOC['fr'], LOC['to']
        if abs(n[1]) < .5:
            return np.zeros(p.shape[:-1], bool)
        zc = (fr[2] + to[2]) / 2
        return np.abs(p[..., 2] - zc) < .5
    def groove(P, N):
        n, p, fr, to = LOC['n'], LOC['p'], LOC['fr'], LOC['to']
        if abs(n[1]) < .5:
            return np.zeros(p.shape[:-1], bool)
        zc = (fr[2] + to[2]) / 2
        return (np.abs(p[..., 2] - zc) >= .5) & (np.abs(p[..., 2] - zc) < .75)
    # one smooth form for the whole pad, so the segments shade as a single curved plate with no seams
    PAD = dict(c=(0, 64, -1), r=(34, 12, 14))
    def pad_face(base):
        return S(w, **PAD, base=base, gain=.34, decals=[(groove, w[:3], .35), (inlay, g, lit)], fabric=0)
    pad2 = S(w, **PAD, base=.48, gain=.34, fabric=0)
    rim_sh = S(g, **PAD, base=.62, gain=.3, fabric=0)
    tip = arc(t, 'pad', (10.5, 63), smooth([6, 12, 20, 30, 42]), 2.5, 4.5, 18, pad_face(.62), z0=-1, taper=(.25, -.75), rim=rim_sh, ppu=4, q=.25)
    arc(t, 'pad_under', (11.5, 59), smooth([0, 8, 17, 28]), 2.25, 3.5, 16, pad2, z0=-1, taper=(.25, -.75), ppu=4, q=.25)
    t.mirror('pad_tip', (tip[0] - 3, tip[1] - 1.75, -13.5), (tip[0] + .5, tip[1] + 1.75, 11.5), S(g, base=.62, gain=.3, decals=[(lambda P, N: edge_dist() < .25, g[2:], .75)], per_cube=True, **metal), rot=(0, 0, 47), origin=(tip[0] - 1, tip[1], -1), ppu=4)
    stud = S(g, base=.72, gain=.24, per_cube=True, fabric=0)
    for k, z in enumerate((-6, 4)):
        t.mirror(f'rivet_{k + 1}', (14, 64, z - 1), (15.5, 65.5, z + 1), stud, rot=(0, 0, 10), origin=(14, 64, z))
    # white pointed hip flaps, two layers, sticking out at the waist
    flap_cut = lambda P, N: (np.abs(N[..., 0]) > .5) | (P[..., 1] > 24 + np.abs(P[..., 2] - 1) * 1.1)
    flap = S(w, base=.6, gain=.34, decals=[(trim(1), g, lit)], per_cube=True, cut=flap_cut, **metal)
    t.mirror('flap', (15.5, 24, -7), (18.5, 40, 9), flap, bone='Pelvis', rot=(0, 0, 22), origin=(16, 40, 1), solid=False)
    t.mirror('flap_2', (13.5, 26, -5), (16, 38, 7), S(w, base=.5, gain=.34, decals=[(trim(1), g, lit)], per_cube=True, **metal), bone='Pelvis', rot=(0, 0, 12), origin=(14, 38, 1))
    # blue-grey tasset at the front to y 17, gold edged, with a raised centre ridge; a short one behind
    point = lambda P, N: P[..., 1] > 17 + np.abs(P[..., 0]) * .9
    edge = lambda P, N: (np.abs(P[..., 1] - (17 + np.abs(P[..., 0]) * .9)) < 1.5) | (np.abs(P[..., 0]) > 8.5)
    t.box('tasset', (-10, 17, 15), (10, 33.5, 17), S(b, base=.58, gain=.36, decals=[(edge, g, .62)], cut=point, **metal), bone='Pelvis', rot=(-8, 0, 0), origin=(0, 33.5, 16), solid=False)
    t.box('tasset_ridge', (-1, 20, 17), (1, 32, 18), S(b, base=.7, gain=.3, per_cube=True, **metal), bone='Pelvis', rot=(-8, 0, 0), origin=(0, 33.5, 16))
    back_point = lambda P, N: P[..., 1] > 22 + np.abs(P[..., 0]) * .8
    t.box('tasset_back', (-8, 22, -12), (8, 33.5, -10.5), S(b, base=.46, gain=.32, decals=[(lambda P, N: (np.abs(P[..., 1] - (22 + np.abs(P[..., 0]) * .8)) < 1.5) | (np.abs(P[..., 0]) > 6.5), g, .55)], cut=back_point, **metal), bone='Pelvis', rot=(8, 0, 0), origin=(0, 33.5, -11), solid=False)
    t.save()


ALL = (armour, battle_armour, bikini, blue_skull_tee, demon_hoodie, elegant, gi, polka_dress, puffer, pyjamas, ragged_vest, robinhood_hoodie, robinhood_tee, skelly_tee, trench, vest, waterproof_coat, white_tee, worker_vest)

if __name__ == '__main__':
    for f in ALL:
        f()
