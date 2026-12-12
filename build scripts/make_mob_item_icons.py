"""TEST icons for the mob drops (D-151, J00BA 2026-12-12): each mob's hide, leather and trophy, made from the old
hunting animals' 48 x 48 pixel art (godot-game/sprites/items). Where an old picture fits it is copied as it is;
otherwise it is recoloured: each pixel's brightness is mapped onto a ramp of the mob's colour, keeping the shading
and the outline. Replace with drawn icons when they exist.
Run from the repo root: python "build scripts/make_mob_item_icons.py"
"""
import os
import numpy as np
from PIL import Image

ITEMS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'godot-game', 'sprites', 'items')

# new icon -> (old icon, colour or None to copy as it is)
ICONS = {
    'hide_pig': ('hide_hare', '#e8a0a0'), 'leather_pig': ('leather_hare', '#e8a0a0'), 'trophy_curly_tail': ('trophy_brush_tail', '#f0a8b0'),
    'hide_cow': ('hide_boar', '#9a6a48'), 'leather_cow': ('leather_boar', '#9a6a48'), 'trophy_cow_horn': ('trophy_boar_tusk', '#ece4d0'),
    'hide_highland_cow': ('hide_goldhorn_stag', '#c8743a'), 'leather_highland_cow': ('leather_goldhorn_stag', '#c8743a'),
    'trophy_highland_horn': ('trophy_thunder_curl', '#e8d0a0'),
    # the wolf's own pictures stay: hide_wolf, leather_wolf, trophy_wolf_fang
    'hide_ogre': ('hide_mossmane_behemoth', '#7a9a44'), 'leather_ogre': ('leather_mossmane_behemoth', '#7a9a44'),
    'trophy_ogre_tusk': ('trophy_boar_tusk', '#d8c878'),
    'hide_pale_dragon': ('hide_starwyrm', '#d8ecff'), 'leather_pale_dragon': ('leather_starwyrm', '#d8ecff'),
    # trophy_frozen_heart stays
    'hide_dragon': ('hide_eclipse_dragon', None), 'leather_dragon': ('leather_eclipse_dragon', None), 'trophy_dragon_eye': ('trophy_void_eye', None),
    'hide_stone_golem': ('hide_boar', '#8c8c96'), 'leather_stone_golem': ('leather_boar', '#8c8c96'), 'trophy_golem_core': ('trophy_prism_shard', '#f0a040'),
    'hide_ember_dragon': ('hide_cinder_salamander', None), 'leather_ember_dragon': ('leather_cinder_salamander', None),
    # trophy_ember_scale stays
}


def hx(s):
    return np.array([int(s[i:i + 2], 16) for i in (1, 3, 5)], float)


def recolour(im, colour):
    a = np.array(im.convert('RGBA')).astype(float)
    lum = a[..., :3] @ np.array([.299, .587, .114]) / 255
    seen = lum[a[..., 3] > 0]
    lo, hi = (np.percentile(seen, 3), np.percentile(seen, 97)) if seen.size else (0, 1)
    t = np.clip((lum - lo) / max(hi - lo, 1e-3), 0, 1)
    c = hx(colour)
    stops = [c * .22, c * .6, c, c + (255 - c) * .55]
    xs = np.linspace(0, 1, len(stops))
    rgb = np.stack([np.interp(t, xs, [s[k] for s in stops]) for k in range(3)], -1)
    out = a.copy()
    out[..., :3] = np.clip(rgb, 0, 255)
    return Image.fromarray(out.round().astype(np.uint8))


for new, (old, colour) in ICONS.items():
    im = Image.open(os.path.join(ITEMS, old + '.png')).convert('RGBA')
    (im if colour is None else recolour(im, colour)).save(os.path.join(ITEMS, new + '.png'))
    print(new)
