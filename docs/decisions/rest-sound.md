### Six own sounds, chime as the standard
**Question:** Which sounds, and which one does an install have that had "Sound" on?
**Choice:** Iron, Ring bell, Three beeps, Chime, Deep, Click-click, synthesised by `scripts/make-rest-sounds.py`, equal loudness (loudest 200 ms, K-weighted), peaks at most -1 dBFS. Standard: Chime. The old `RestOver.wav` is removed.
**Why:** No samples, so no licence question; the chime is the closest to what was there.

### "None" is the earlier switch turned off
**Question:** How is the on/off value migrated?
**Choice:** `timerSoundOn` stays and is `false` for None; the new key `restSound` holds only the last chosen sound. Backups carry both.
**Why:** No migration step, and an install or backup from before reads correctly.

### What counts as headphones
**Question:** When is silent mode not respected in the open app?
**Choice:** When the output is wired, Bluetooth, USB audio or the car, or "Ring like an alarm" is on. AirPlay counts as a speaker. A Bluetooth speaker cannot be told apart from headphones.
**Why:** iOS tells the kind of port, not what hangs on it.

### A tap in the list is always heard
**Question:** Does the preview follow the silent-mode rule of the end of a rest?
**Choice:** No. It goes through the short duck session whatever the route; "No sound" stays silent. The end of a rest keeps the rule, and the text under the list says so.
**Why:** The user asked to hear it; a quiet tap on a phone in silent mode looks like a fault.

### On the speaker the sound is a system sound
**Question:** How is silent mode respected, and what about other audio?
**Choice:** On the speaker: a system sound (ringer volume, follows the switch, no audio session); other audio is not turned down. Otherwise (and for every tap in the list): an audio session (`playback`, mix, duck) that is active only for the length of the sound.
**Why:** iOS does not tell an app where the silent switch is; only a system sound or the ambient category follows it.

### The alarm plays the sound again and again
**Question:** Which file does the alarm of "Ring like an alarm" get?
**Choice:** A second file per sound: the sound repeated with short pauses for 28 s (IMA4 in CAF). With None the alarm keeps the system's alarm sound.
**Why:** Developers report that AlarmKit may play a custom sound only once; a single chime would break "until you stop it". An alarm the user switched on must not be silent.
