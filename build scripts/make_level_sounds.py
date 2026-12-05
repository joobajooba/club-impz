"""Club Impz level-up sounds, synthesised (xp_system.md section 6: a short sound for a skill level, a different
one for a player level). Writes 16-bit mono 22050 Hz .wav files to godot-game/assets/sounds/. numpy only.

  level_up_skill    a short two-note rising chime, soft mallet (G5 then C6)
  level_up_player   a bigger rising arpeggio (C5 E5 G5 C6) with a faint high shimmer; also prestige

The HUD plays them on the Interface bus (ui/hud.gd). SOUND_OUT overrides the folder.
"""
import os, wave
import numpy as np

SR = 22050
OUT = os.environ.get("SOUND_OUT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "godot-game", "assets", "sounds")


def note(freq, dur, decay=4.0, bright=0.35):
    """A soft mallet note: the fundamental, a quickly fading octave and a faint bell partial, fast attack."""
    t = np.arange(int(SR * dur)) / SR
    x = (np.sin(2 * np.pi * freq * t)
         + bright * np.sin(2 * np.pi * 2 * freq * t) * np.exp(-t * decay * 1.5)
         + 0.12 * np.sin(2 * np.pi * 2.76 * freq * t) * np.exp(-t * decay * 3))
    return x * np.minimum(1.0, t / 0.006) * np.exp(-t * decay)


def mix(parts, total):
    out = np.zeros(int(SR * total))
    for start, sig, gain in parts:
        i = int(SR * start)
        n = min(len(sig), len(out) - i)
        out[i:i + n] += sig[:n] * gain
    return out


def write(name, x, peak):
    x = x / max(1e-9, np.abs(x).max()) * peak
    f = int(SR * 0.01)
    x[-f:] *= np.linspace(1.0, 0.0, f)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


skill = mix([(0.0, note(784, 0.5, 6.0), 0.8), (0.11, note(1047, 0.6, 5.0), 1.0)], 0.75)
player = mix([(0.0, note(523, 0.8), 0.7), (0.1, note(659, 0.8), 0.75), (0.2, note(784, 0.9, 3.5), 0.8),
              (0.32, note(1047, 1.1, 2.6), 1.0), (0.32, note(1568, 1.0, 3.5, 0.2), 0.25)], 1.5)
write("level_up_skill", skill, 0.7)
write("level_up_player", player, 0.75)
print("wrote level_up_skill.wav, level_up_player.wav to", os.path.abspath(OUT))
