# Devlog

## Round 1: Godot rebuild
- Switched from the browser prototype to Godot 4.5.1 (Forward+, Jolt).
- Blender pipeline: MPFB humans (14 characters), CMU mocap retarget (8 clips), procedural cars (sedan, SUV, police), Poly Haven props and textures.
- Procedural 9x9 grid city with five districts, signals, lamps, trees, furniture.
- Player on foot (walk, jog, sprint, jump, punch, pistol), 3rd and 1st person cameras, driving.
- Traffic AI with signals, pedestrians, police pursuit by wanted level.
- HUD with live minimap, main menu, pause, settings.

## Round 2: visual verification
- Scripted screenshot harness (tools/shoot.sh, scripts/debug/shot_driver.gd) on software Vulkan.
- Found: first frames stall for minutes while lavapipe compiles pipelines. The harness now quits cleanly on a watchdog so the pipeline cache is saved.
- Fixed: stale class cache broke main.gd (run `godot --headless --import` after adding class_name scripts).
- Fixed: black shadows (sky ambient contribution and fill colour), tiny dark windows (bigger, lighter glass), menu clipped at small resolutions (canvas_items stretch, 1920x1080 base).
- Added: automatic mesh LODs for flattened props, shorter visibility ranges.
- Added: Tab toggles a zoomed-out minimap.
- Added: mission system with 5 story missions (markers, objectives, timers, targets, rewards).

## Round 3: bugs found by looking
- All procedural city quads were wound counter-clockwise. Godot treats clockwise as front, so sidewalks, park grass, junctions, kerbs and the outer faces of every building were culled (you saw the far walls from inside, and the sky's ground colour where the pavement should be). Fixed in City._quad; roads, which were authored the other way, now also get upward normals.
- Quads without UVs produced NaN tangents; they now get planar world UVs.
- MPFB exports every character material as alpha blend: skin showed through clothes. Materials are converted to opaque / alpha scissor on load.
- Stationary mocap clips (idle, punch, shoot, fall) kept the capture-volume heading, so characters stood sideways. Retarget now turns each clip so the pelvis faces forward.
- Aim pose from the shoot clip folded the arm across the chest. Replaced with procedural two-bone IK (AimModifier, a SkeletonModifier3D) and a gun oriented from the aim direction.
- Retarget wrote .blend files into the project; Godot tried to import them through Blender and stalled. They now go to the build folder and *.blend is git-ignored.
- First-person driving: windscreen too dark from inside, eye too low. Glass goes near-clear in first person.
- Night was black: night ambient and moonlight raised, sky ambient contribution fades out at night, cars switch headlights on automatically.
- Test harness: headless logic plan (missions, shops, property, save, respray, busted: 9/9 pass), compatibility-renderer low-cost captures for fast visual checks.

## Round 4: performance
- Props (trees, lamps) were invisible in Forward+ while their shadows rendered: MultiMesh visibility-range fade (FADE_SELF). Fade disabled.
- Frame CPU time was about 1.1 s in long runs: every car synthesized engine audio per sample in GDScript. Engines now synthesize only when running and within 45 m of the camera, at 11 kHz, with no per-sample allocations. CPU time per frame is now about 5 ms.
- Draw calls 4030 to about 1650: traffic signals used six meshes and three unique materials per head (about 1900 draws for the city); now one merged body mesh plus one lamp mesh with three shared state materials. Cars (about 250 with parked ones) drop out past 190 m.
- Flat ground no longer casts shadows; outskirts use a darker field material; park grass less saturated.
- Known: the Compatibility renderer draws the physical sky grey. Forward+ is the target renderer.

## Round 5: first player feedback
- Car entry never worked with the key: the F press that put the player in the car was also seen by the car in the same frame, which put the player straight back out. Both directions are now guarded, and a shop, home or respray prompt takes the key first. Tested on the starter car and a parked car.
- Map: Tab (or M) opens a full-screen, north-up map of the whole city with the player arrow.
- Arms: the retargeted mocap arms folded across the chest. Arms are now posed by IK: hanging at the sides, swinging with the opposite leg; the aim pose is unchanged.
- Character creator on New Game: 13 bodies, outfit and hair colours, preview turntable; then Story (mission 1 starts at once, with a marker on the nearest car) or Free Roam (pause menu toggles the story).
- Settings: key rebinding for every action, Gameplay tab (speed units, HUD, minimap, hints, camera distances, car camera re-centre, traffic and pedestrian density).
- `Play Harbor City.bat` starts the game without the editor.
