# Blue Berets: Crash Recovery

A first-person UFO crash-recovery game that runs in the browser. You lead a black-kit recovery team out of an underground
bunker, track a craft with the help of off-site psionic assets, bring it down with a directed-energy emitter, breach the
hull, deal with whatever survived, recover the one piece that matters, and get out before the second craft arrives.

Four sites (Southwest US desert, Antarctic plateau, Amazon basin, Siberian tundra) and four kinds of visitor (Greys,
Insectoids, Reptilians, Nordics), each with its own craft, behaviour and crash.

**Play:** open `docs/index.html` from any static web server (it loads its scripts from `docs/js/` and one audio file per clip from `docs/audio/`).
With GitHub Pages enabled on the `docs/` folder the game is playable at the Pages URL.

This is a work of fiction. It is not affiliated with, endorsed by, or representative of the U.S. Department of Energy,
the Department of Defense / Department of War, the IceCube Neutrino Observatory, or any other real organisation. The
"DOE" markings on the vehicles are plain lettering and an original roundel, not an official seal.

## Controls

| Input | Action |
| --- | --- |
| W A S D, mouse | Move, look |
| Shift, Space, C, Z | Sprint, jump / vault / handbrake, crouch, prone |
| Q, E | Lean left, right |
| LMB, RMB, R, wheel | Fire, aim, reload, cycle weapons |
| 1 2 3 4 | Carbine, marksman rifle, sidearm, knife |
| 5, 6, T | Directed-energy emitter, laser designator, pulse-array burst |
| 7 | Radiation survey meter (recoverable items read hot) |
| G, B | Frag, flashbang |
| F | Interact: vehicles, bunker door, breaching charge, tag key debris, restrain, talk |
| X | Ask the psionic assets for an update |
| N, L, M | Night vision, flashlight, map |
| Esc / P, F1 / ` | Pause menu, debug menu |

Phones get on-screen sticks and buttons and the Low graphics preset.

**Controller:** any standard pad works through the browser's Gamepad API. Left stick moves, right stick looks, RT fires, LT aims (throttle and brake in a vehicle), A jumps, B crouches (hold for prone), X reloads, Y interacts, LB / RB throw frag / flashbang (both together: pulse array), L3 sprints, R3 toggles night vision, d-pad up asks the psionic assets, down is the flashlight, left / right change weapon, Back opens the map and Start pauses.

## The loop

Intercept → Bring it down → Secure the site → Recover → Extract.

Climb out of the bunker, take the 4x4 toward the contact (the team follows in their own truck), press X for a bearing,
hold the emitter on the hull until the craft's systems fail, follow it down, place a charge on the hatch, clear or
restrain the occupants, tag the recoverable item, then run for the landing zone.

**Combat rule:** nothing from the craft can hurt anyone until it has hit the ground. One flag per craft is set at first
terrain impact and every alien damage path checks it. The debug menu runs a 16-case automated test of this.

## Project layout

```
src/            game source, concatenated in name order by build.py
  index.tpl.html  page shell, HUD, menus
  01_core.js      maths, input, settings, maps
  02_world.js     terrain, sky, scatter, structures
  02x_buildings.js  outbuildings and set dressing per map (on pads levelled in 01_core.js)
  02y_bunker.js   the start bunker
  02z_plants.js   vegetation built from leaf cards
  03_fx.js        particles, post-processing, synthesized audio, menu music
  03z_samples.js  recorded effects and voice packs
  04_chars.js     characters, weapons, player
  04z_human.js    the human operators: bodies, faces, kit, gait
  05_craft.js     craft flight, crash, hatch and breach, vehicles
  055_lines.js    every line the team and the psionic assets can say
  06_game.js      team and alien AI, mission flow, psionics
  065_menu3d.js   command-centre main menu
  066_globe.js    satellite feed on the main screen
  067_intro.js    typed briefing
  068_killcam.js  slow-motion kill camera
  069_gamepad.js  controller support
  07_ui.js        frame loop, menus, HUD
audio.json      recorded sound effects and the briefing officer's lines (base64 MP3; source pack, unpacked by build.py)
voices.json     radio and briefing voice lines (base64 MP3; source pack, unpacked by build.py)
build.py        writes docs/index.html (page + small loader), docs/js/ (one script per src file) and docs/audio/ (one file per clip + manifests), all with ?v=<hash> URLs
docs/           the built game, ready to serve
tools/          voice-line generation: collect_lines.mjs, then gen_vo_kokoro.py, then pack.py
test/           headless checks (mission run, combat rule, structure flatness); need Playwright and a local server
```

## Building

```
python3 build.py
```

Needs only Python 3. three.js r160 is loaded from a CDN at run time.

## Headless tests

```
npm i --no-save playwright-core
python3 build.py && cp docs/index.html docs/test.html
python3 -m http.server 8765 -d docs &
node test/run.mjs dist        # or follow2, flat, sim, p3 (combat rule) ...
```

The runner uses `/usr/bin/google-chrome` if present, else `/opt/pw-browsers/chromium`; set `CHROME=/path/to/chrome`
to pick another. Where the three.js CDN is blocked, `npm i --no-save three@0.160.0` and set
`THREE_DIR=node_modules/three` to serve it locally.

## Credits

- Rendering: [three.js](https://threejs.org) (MIT).
- Voices: synthesized with [Kokoro](https://huggingface.co/hexgrad/Kokoro-82M) through sherpa-onnx using its stock voices,
  then processed (radio chain, briefing-room chain). No real person is impersonated.
- Sound effects: a mix of synthesized audio (Web Audio, in `03_fx.js`) and recorded clips for gunfire, reloads, casings,
  explosions and the truck engine. See `CREDITS.md` for what is known about each recorded clip's origin.
- Everything else (code, models, textures, music, writing) is original to this project.

All rights reserved. No licence is granted for reuse of this code or its assets.
