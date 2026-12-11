# Harbor City

Open-world crime sandbox built in Godot 4.5 (Forward+, Jolt physics).
All art is generated in Blender from CC0 sources: Poly Haven textures and models,
MakeHuman/MPFB characters, CMU motion capture.

## Features

- 9x9 block city, five districts (downtown towers, midtown, residential houses, park, industrial yard).
- Day/night cycle with physical sky, lit windows at night, street lamps, signals.
- Player on foot (walk, jog, sprint, jump, punch, pistol with aim and reload), third and first person.
- Drivable cars with damage, smoke, headlights, horn; enter any car (drivers get pulled out).
- Traffic that obeys signals, pedestrians that flee gunfire, police pursuit by wanted level, arrests (busted).
- 5 story missions (yellow markers), 6 shops (gun store, food, respray), 3 properties to buy.
- Owned properties are save points and pay income every in-game midnight. Continue from the main menu.
- HUD: minimap (Tab zooms out), health and armour, money, stars, weapon, clock, speed, objectives.
- Settings: quality presets, GI, SSAO, SSR, fog, shadows, render scale, FOV, mouse, volume.

## Run

Open the folder in Godot 4.5.1 and press F5, or:

    godot --path .

## Controls

| Action | Key |
| --- | --- |
| Move | W A S D |
| Sprint | Shift |
| Jump | Space |
| Punch / shoot | Left mouse |
| Aim | Right mouse |
| Weapon cycle | Q |
| Reload | R |
| Enter / exit car | F or E |
| Handbrake | Space (in car) |
| Horn | H |
| Headlights | L |
| Camera (3rd / 1st person) | V |
| Pause | Esc or P |
| Map | Tab |
| Self test | 0 |

## Layout

- `scenes/main.tscn`, `scripts/main.gd`: entry point.
- `scripts/core`: settings (persisted graphics options), game state (money, wanted level), self test.
- `scripts/world`: procedural city (9x9 blocks, districts, roads, signals, props), day/night, traffic lights.
- `scripts/player`: player controller, humanoid visual/animation, camera rig.
- `scripts/vehicles`: drivable car, traffic AI and police pursuit.
- `scripts/npc`: pedestrians, cops, spawn manager.
- `scripts/ui`: HUD with minimap, menus and settings.
- `tools/blender`: asset pipeline (humans, mocap retarget, cars, prop preparation).
- `tools/shoot.sh`: scripted screenshot runs used for visual testing.

## Asset pipeline

    tools/make_characters.sh                      # MPFB humans + retargeted CMU clips
    blender -b -P tools/blender/build_car.py -- sedan
    blender -b -P tools/blender/prep_props.py

Sources are downloaded to /opt/assets (not in the repo).

## Credits

Poly Haven (CC0), MakeHuman / MPFB assets (CC0), CMU Graphics Lab Motion Capture Database.
