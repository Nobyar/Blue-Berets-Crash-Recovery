# Credits and asset provenance

## Code, art, music, writing
Original to this project. All models and textures are generated in code at run time; the menu score is synthesized live.

## Libraries
- three.js r160, MIT licence, loaded from jsDelivr.

## Voices (`voices.json`)
Every line is synthesized, not recorded from an actor:
- Piper text-to-speech (MIT) with the `en_US-libritts-high` voice (trained on LibriTTS, CC BY 4.0) and `en_US-ryan-high`.
- Post-processing is in `tools/gen_vo_us.py`.

## Sound effects (`audio.json`)
29 short recorded clips: carbine, marksman rifle, pistol and suppressed shots; magazine out / in, charging handle, slide;
three shell-casing drops; two explosions; one flashbang; six truck-engine loops; one diesel idle.

These were cut from free sound libraries gathered during development. The truck and diesel loops trace to CC0 recordings on
Freesound. The weapon, casing and explosion clips came from two free weapon sound libraries whose licence files were not
kept with the working copy, so their terms are **not confirmed**. If this repository is to be reused or redistributed
beyond personal play, those clips should be re-sourced from a clearly licensed pack or replaced with the synthesized
fallbacks the game already contains (Settings → turn off recorded samples).
