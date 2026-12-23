# Credits and asset provenance

## Code, art, music, writing
Original to this project. All models and textures are generated in code at run time; the menu score is synthesized live.

## Imagery (`img/`)
The main-menu globe uses NASA imagery, which is in the public domain (NASA Visible Earth, https://visibleearth.nasa.gov/):
- `img/earth_day.jpg`: Blue Marble Next Generation true-colour Earth with bathymetry, 4096x2048.
- `img/earth_aux.jpg`: a data map packed from three NASA images, 2048x1024: red = city lights (Earth at Night),
  green = cloud cover (Blue Marble clouds), blue = water mask (used for sun glint on the sea).
These were taken from the copies redistributed with the three-globe examples (MIT) and webgl-earth (thematicmapping.org),
resized and recompressed for the game.

## Libraries
- three.js r160, MIT licence, loaded from jsDelivr.

## Voices (`voices.json`, and the briefing lines in `audio.json`)
Every line is synthesized, not recorded from an actor:
- Kokoro-82M v1.0 text-to-speech (Apache 2.0), run through sherpa-onnx (Apache 2.0), with its stock voices: am_onyx
  (briefing officer), am_michael, am_fenrir, am_puck, am_liam, am_echo, am_adam (the team), af_heart (Oracle), af_nicole
  (the whispers).
- Pronunciation fixes are in `tools/lexicon_extra.txt`; the radio, briefing-room and whisper chains are in
  `tools/gen_vo_kokoro.py`. Each line was checked against its text with Whisper small.en (MIT) when it was rendered.

## Sound effects (`audio.json`)
29 short recorded clips: carbine, marksman rifle, pistol and suppressed shots; magazine out / in, charging handle, slide;
three shell-casing drops; two explosions; one flashbang; six truck-engine loops; one diesel idle.

These were cut from free sound libraries gathered during development. The truck and diesel loops trace to CC0 recordings on
Freesound. The weapon, casing and explosion clips came from two free weapon sound libraries whose licence files were not
kept with the working copy, so their terms are **not confirmed**. If this repository is to be reused or redistributed
beyond personal play, those clips should be re-sourced from a clearly licensed pack or replaced with the synthesized
fallbacks the game already contains (Settings → turn off recorded samples).

## Typefaces

- **Barlow Condensed** (Medium, SemiBold, Bold) by The Barlow Project Authors, SIL Open Font Licence 1.1:
  `godot/fonts/OFL-BarlowCondensed.txt`. HUD and menu text of the Godot build.
- **Share Tech Mono** by Carrois Type Design, SIL Open Font Licence 1.1: `godot/fonts/OFL-ShareTechMono.txt`. Readouts.
