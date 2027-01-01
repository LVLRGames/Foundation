# The player's character

`demo/city_demo.tscn` shows the player from behind, over the right shoulder. **V** switches to their own eyes and back. Everything else is as before: **WASD**, **Shift** to sprint, **Space** to jump, the mouse to look around. The character turns to where it walks, whatever the camera looks at, and turns its head after the camera. In the river it swims.

No clip is played. `addons/marionette` makes the pose anew every physics tick from how the player moves and what is under each foot. It only watches: `demo/world_to_chair_player.gd` still decides where the player goes, with the same capsule and speeds.

## Where its parts are

| File | What it does |
|---|---|
| `demo/world_to_chair_player.gd` | `third_person` shows the character. Call `reset_motion()` after moving the player somewhere else. |
| `demo/character/character.gd` | The character: reads the player, turns the body, draws the pose between two ticks, hides it from a camera at its head. |
| `demo/character/character_motion.gd` | A Marionette rule: run, jump, fall, swim, breathing, feet and hips on steps and slopes. |
| `demo/character/character_solver.gd` | Puts the pose on the bones: knees forward, elbows back. |
| `demo/character/view_camera.gd` | The camera. It comes closer where walls, ceilings or the ground are in its way. |
| `demo/character/character.gdshader` | Matte, unfiltered pixels, and the fade near the camera. |
| `demo/character/*.tres` | Gait, ground probes and which bone is which. |

`addons/marionette` is a copy without changes. Its editor dock is not enabled; switch the plugin on in the project settings to use it.

Bodies walk up stairs on a smooth slope. `city_builder.gd` therefore adds the visible steps as `Treads` on collision layer 2, which only the feet of the character feel for.

## Tuning

- Length of steps, stance and how hard a landing bends the knees: `style.tres`. The stride is in leg lengths and has to suit the speed, or feet slide.
- Swing of a running leg and the strokes of a swimmer: `RUN_SWING` and `STROKE` in `character_motion.gd`.
- How fast the body turns, and from where the head fades: `TURN` and `HIDE` in `character.gd`.
- Distance, shoulder and field of view: the constants of `view_camera.gd`.
- Size: `nodes/root_scale` in the import settings of `character_base_procedural.glb`. At 1.244 its eyes are where the player's are. Its hair is then a little above the 1.8 m capsule.

The boots are part of the shins, so the ankles cannot bend.

## Test

`godot --headless --fixed-fps 60 --path . --script res://tests/run_player_tests.gd` takes about 20 seconds. It checks the binding, both views, feet on flat ground and on the stairs of a real building, facing, jumping, a teleport, and the camera in small rooms.
