# Original audio source

Every bundled WAV is generated deterministically by `Scripts/synthesize-audio.py` from mathematical oscillators and seeded procedural noise. The process reads no samples, soundfonts, MIDI, recordings, or third-party audio files and was composed specifically for Tetherstrike.

The music inventory contains a title loop, three rotating sector-combat loops, two boss loops, and an ending cue. Effects cover all four primary tiers, missile, bomb, tether extension/capture, four pickup types, shield hit/recharge, explosions, player destruction, alerts, and menu movement/selection.

Regenerate with the bundled workspace Python or any Python 3 installation:

```sh
python3 Scripts/synthesize-audio.py
```

Outputs are 44.1 kHz, 16-bit stereo PCM WAV files. Runtime playback and master/music/effects mixing use AVFoundation.
