"""Renders every sound in assets/audio for Orbit Hopper.

All audio is synthesised from scratch by tools/audiokit.py (no samples, no
third-party recordings), so it is original and reproducible:

    python3 tools/make_audio.py          # needs numpy, scipy, soundfile

Sound effects are 16-bit mono WAV; the music loop is stereo Ogg Vorbis.
Each planet kind in data/planets.json gets its own capture chime: the note is
the kind's `chime` degree, the timbre follows its gravity (light = glassy
bell, strong = bell over a wooden octave, ring planet = rising arpeggio).
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import numpy as np

import audiokit as ak

OUT = os.path.join(HERE, "..", "assets", "audio")
KEY = 76  # E5 - the theme is in E lydian, so every chime agrees with the music
PENTA = [0, 2, 4, 7, 9]
fx = ak.SFX(key=KEY, voice="bell", scale="lydian")
soft = ak.SFX(key=KEY - 12, voice="epiano", scale="lydian")


def mono(parts):
    return ak._mono(parts)


def deg(i):
    return KEY - 5 + 12 * (i // 5) + PENTA[i % 5]


def chime(kind):
    i = int(kind["chime"])
    note = ak.inst_bell(ak.hz(deg(i)), 0.12, bright=0.7, tau=0.34)
    if kind.get("ring"):
        return mono([(note, 0.0, 0.0), (ak.inst_bell(ak.hz(deg(i) + 7), 0.1, bright=0.75, tau=0.3), 0.08, -2.0),
                     (ak.inst_bell(ak.hz(deg(i) + 12), 0.1, bright=0.8, tau=0.4), 0.16, -3.0)])
    if kind["gravity"] == "strong":
        return mono([(ak.inst_marimba(ak.hz(deg(i) - 12), 0.16), 0.0, -1.0), (note, 0.0, -2.0)])
    return mono([(note, 0.0, 0.0), (ak.inst_bell(ak.hz(deg(i) + 12), 0.08, bright=0.8, tau=0.2), 0.03, -9.0)])


with open(os.path.join(HERE, "..", "data", "planets.json"), encoding="utf-8") as f:
    KINDS = json.load(f)["kinds"]

SOUNDS = {
    # --- interface (tap layer)
    "tap": (soft.tap(), dict(loud_db=-19)),
    "back": (soft.back(), dict(loud_db=-19)),
    "toggle_on": (soft.toggle(True), dict(loud_db=-19, max_len=0.25)),
    "toggle_off": (soft.toggle(False), dict(loud_db=-19, max_len=0.25)),
    "equip": (fx.pickup(1), dict(loud_db=-17, max_len=0.3)),
    "locked": (soft.error(), dict(loud_db=-21, max_len=0.35)),
    "buy": (fx.unlock(), dict(loud_db=-15, verb=0.3)),
    "new_best": (fx.win(), dict(loud_db=-15, verb=0.35)),
    # --- the run (success layer)
    "launch": (mono([(fx.whoosh(True), 0.0, 0.0), (fx.zip(), 0.0, -10.0)]), dict(loud_db=-18, max_len=0.4)),
    "snap": (fx.boing(), dict(loud_db=-20, max_len=0.35)),
    "discover": (fx.perfect(), dict(loud_db=-15, verb=0.3)),
    "streak": (mono([(fx.chime(2), 0.0, 0.0), (fx.chime(4), 0.09, 0.0), (fx.chime(7), 0.18, 0.0)]), dict(loud_db=-16, max_len=0.9, verb=0.2)),
    "fuel": (mono([(fx.magnet(), 0.0, -3.0), (fx.chime(5), 0.12, 0.0)]), dict(loud_db=-16, max_len=0.6)),
    "revisit": (soft.back(), dict(loud_db=-22, max_len=0.3)),
    # --- the run (failure layer)
    "rescue": (mono([(fx.rewind(), 0.0, 0.0), (fx.warning(), 0.0, -9.0)]), dict(loud_db=-16, max_len=0.8)),
    "die": (fx.lose(), dict(loud_db=-15, max_len=1.3, verb=0.35)),
}
for kind in KINDS:
    SOUNDS["chime_%d" % int(kind["chime"])] = (chime(kind), dict(loud_db=-14, max_len=1.0, verb=0.3))

# Ambience layer: slow, weightless, lots of space between the notes.
THEME = dict(
    bpm=84, root=52, mode="lydian", bars=16, seed=31, prog=[0, 0, 1, 1, 5, 5, 4, 4],
    reverb=dict(decay=2.4, bright=0.45, wet_db=-6), peak_db=-4.0,
    tracks=[
        dict(type="pad", gain=-19, send=0.6, kw=dict(cutoff=1300.0)),
        dict(type="bass", pattern="whole", gain=-13),
        dict(type="arp", inst="bell", pattern="sparse", gain=-18, oct=1, send=0.45),
        dict(type="melody", inst="epiano", style="calm", gain=-16, oct=1, send=0.4),
        dict(type="drums", pattern="pulse", gain=-22),
    ],
)


def main():
    os.makedirs(OUT, exist_ok=True)
    print(f"{'sound':16s} {'sec':>5s} {'peak':>7s} {'rms':>7s} {'centroid':>9s}")
    for name, (raw, opts) in SOUNDS.items():
        x = ak.finish_sfx(raw, **opts)
        assert np.isfinite(x).all() and len(x) > 200, name
        ak.save_wav(os.path.join(OUT, name + ".wav"), x)
        st = ak.stats(x)
        print(f"{name:16s} {st['sec']:5.2f} {st['peak_db']:7.1f} {st['rms_db']:7.1f} {st['centroid_hz']:9d}")
    song = ak.Song(THEME).render()
    assert np.isfinite(song).all()
    ak.save_ogg(os.path.join(OUT, "theme.ogg"), song)
    st = ak.stats(song)
    print(f"{'theme (music)':16s} {st['sec']:5.2f} {st['peak_db']:7.1f} {st['rms_db']:7.1f} {st['centroid_hz']:9d}")


if __name__ == "__main__":
    main()
