"""Renders every sound in assets/audio for Mole Velocity.

All audio is synthesised from scratch by tools/audiokit.py (no samples, no
third-party recordings), so it is original and reproducible:

    python3 tools/make_audio.py          # needs numpy, scipy, soundfile

Sound effects are 16-bit mono WAV; the music loop is stereo Ogg Vorbis.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np

import audiokit as ak

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
KEY = 74  # D5 - the theme is in D minor, so every chime agrees with the music
fx = ak.SFX(key=KEY, voice="marimba", scale="minor")
low = ak.SFX(key=KEY - 12, voice="pizz", scale="minor")
bell = ak.SFX(key=KEY, voice="bell", scale="minor")


def mono(parts):
    return ak._mono(parts)


SOUNDS = {
    # --- interface (tap layer)
    "tap": (low.tap(), dict(loud_db=-19)),
    "back": (low.back(), dict(loud_db=-19)),
    "toggle_on": (low.toggle(True), dict(loud_db=-19, max_len=0.25)),
    "toggle_off": (low.toggle(False), dict(loud_db=-19, max_len=0.25)),
    "equip": (fx.pickup(1), dict(loud_db=-17, max_len=0.3)),
    "buy": (bell.unlock(), dict(loud_db=-15, verb=0.2)),
    "deny": (low.error(), dict(loud_db=-22, max_len=0.3)),
    "new_best": (bell.win(), dict(loud_db=-15, verb=0.3)),
    # --- the dig (ambience of the drill at work)
    "dig": (fx.dig(), dict(loud_db=-22, max_len=0.16)),
    "dig_hard": (mono([(fx.dig(), 0.0, 0.0), (fx.clank(), 0.0, -8.0)]), dict(loud_db=-19, max_len=0.3)),
    "clunk": (mono([(fx.thud(), 0.0, 0.0), (fx.clank(), 0.01, -6.0)]), dict(loud_db=-17, max_len=0.35)),
    "boost": (fx.boost(), dict(loud_db=-16, max_len=0.8)),
    # --- finds (success layer)
    "gem": (mono([(fx.clink(), 0.0, -3.0), (fx.pickup(2), 0.02, -2.0)]), dict(loud_db=-17, max_len=0.35)),
    "fuel": (mono([(low.pop(0), 0.0, 0.0), (fx.pickup(0), 0.05, -4.0), (fx.pickup(2), 0.12, -4.0)]), dict(loud_db=-16, max_len=0.5)),
    "crack": (fx.clink(), dict(loud_db=-20, max_len=0.2)),
    "cascade": (mono([(fx.crumble(), 0.0, 0.0), (fx.clink(), 0.04, -4.0), (fx.clink(), 0.11, -6.0), (bell.chime(2), 0.1, -8.0)]), dict(loud_db=-15, max_len=1.0, verb=0.15)),
    "fossil": (bell.perfect(), dict(loud_db=-15, verb=0.25)),
    "band": (mono([(fx.mallet(0), 0.0, 0.0), (fx.mallet(2), 0.09, 0.0), (fx.mallet(4), 0.18, 0.0)]), dict(loud_db=-17, max_len=0.8)),
    "tutorial_done": (bell.success(), dict(loud_db=-15, verb=0.2)),
    # --- trouble (failure layer)
    "sizzle": (fx.sizzle(), dict(loud_db=-18, max_len=0.5)),
    "alarm": (fx.alarm(), dict(loud_db=-17, max_len=0.7)),
    "fail_fuel": (mono([(fx.engine(0.5), 0.0, -2.0), (low.lose(), 0.3, 0.0)]), dict(loud_db=-15, max_len=1.4, verb=0.15)),
    "fail_heat": (mono([(fx.sizzle(), 0.0, 0.0), (fx.steam(), 0.1, -3.0), (low.lose(), 0.25, -1.0)]), dict(loud_db=-15, max_len=1.4, verb=0.15)),
}

# Ambience layer: a steady, driving pulse - always going down.
THEME = dict(
    bpm=122, root=50, mode="minor", bars=16, seed=64, prog=[0, 0, 5, 6, 0, 3, 4, 4],
    reverb=dict(decay=1.1, bright=0.5, wet_db=-11), peak_db=-4.0,
    tracks=[
        dict(type="pad", gain=-27, send=0.4, kw=dict(cutoff=1300.0)),
        dict(type="bass", pattern="eighths", gain=-13),
        dict(type="arp", inst="marimba", pattern="up16", gain=-20, oct=1, send=0.2),
        dict(type="melody", inst="chip", style="sing", gain=-21, oct=1, send=0.3),
        dict(type="drums", pattern="four", gain=-15),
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
