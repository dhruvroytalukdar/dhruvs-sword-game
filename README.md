# Dhruv's Sword Game

A 3D one-versus-one sword duel built with [Godot 4](https://godotengine.org).
Read your opponent's attack direction, block or parry it, and punish with
combos. The plan has four steps:

1. **Offline combat prototype** (this version): full combat on one PC, split
   screen for two players, a training arena, animated fighters.
2. Online play with a friend on another network (netfox rollback netcode).
3. Content: three distinct fighters and two dressed arenas.
4. Menus, lobby, settings and a Windows release build.

## Running it

1. Install **Godot 4.8** (standard build, not .NET) from
   [godotengine.org/download](https://godotengine.org/download).
2. Open Godot, click **Import**, and pick this folder's `project.godot`.
3. Press **F5** (Run Project).

The first launch offers the training arena. In a **Local duel** player 1 uses
keyboard and mouse and player 2 uses a controller (with two controllers, each
player gets one).

## Controls

| Action | Keyboard and mouse | Controller |
| --- | --- | --- |
| Move | WASD | Left stick |
| Guard (hold) | Right mouse | LT |
| Guard direction | Flick mouse left/up/right, or arrow keys | Right stick or D-pad |
| Light attack | Left mouse | RB |
| Heavy attack | Shift + left mouse | RT |
| Parry | Q | LB |
| Guard break | E | X |
| Dodge | Space + direction | A + direction |
| Feint (cancel a heavy) | F | B |
| Pause | Esc | Menu |
| Training: change dummy / hide help | Tab / H | Y / View |

## How combat works

- Attacks come from the **left, top or right**. The attacker's stance is shown
  by the arrows around them; a red arrow means an attack is coming from that
  side. **Match the red arrow on your screen** with your guard to block.
- **Parry**: press parry with your guard on the right side in the last 150 ms
  before the hit. The attacker is staggered and your next light attacks are a
  guaranteed Riposte Flurry. A missed parry leaves you open.
- **Guard break** beats someone who just blocks; press guard break within
  300 ms of being grabbed to counter. A landed one throws the opponent down.
- **Seeing your opponent**: your own fighter is drawn see-through and the
  opponent solid with a bright outline (blue for player 1, red for player 2),
  so your body never hides their attack.
- **Dodge** has 200 ms of invulnerability. **Feint** cancels a heavy to bait a
  parry. Everything costs **stamina**; at zero you are exhausted for 2 seconds.

| Combo | Input |
| --- | --- |
| Triple Strike | Light, light, light |
| Rising Cleave | Light, light, heavy |
| Crusher | Top heavy, top heavy |
| Feint Trap | Heavy, feint, guard break |
| Riposte Flurry | Parry, light, light |
| Lunge Slash | Dodge forward, light |
| Throw Punish | Guard break, throw, heavy |

A combo continues if the next action starts within 300 ms of the last hit or
block. All numbers live in `src/combat/move_library.gd` and
`src/combat/combat_tuning.gd`.

## Project layout

```
src/
  autoload/    Settings, InputHub (device tracking), Sfx, Router (scene changes)
  combat/      Rules: enums, moves, combos, tuning, hit resolution
  fighter/     Fighter simulation (fighter.gd), profiles, and its looks:
               model (fighter_model.gd), animation (fighter_animator.gd,
               pose_sampler.gd), guard arrows (fighter_visuals.gd)
  input/       Bindings and input sources: keyboard/mouse, gamepad, dummy AI
  match/       DuelMatch (rounds, hit stop), cameras, combat feedback
  arenas/      Castle courtyard and training yard scenes
  ui/          Main menu, HUD, pause, results, training panel
data/fighters/ Fighter profiles (Knight, Ronin, Warlord, Training Dummy)
assets/audio/  Generated sound effects
assets/models/ KayKit character models, animations and swords (CC0)
tests/         Automated combat tests
tools/         generate_sfx.py (re-creates the sounds)
```

### Design notes for adding features

- **The simulation is separate from the visuals.** `Fighter.tick()` advances
  combat by one 60 Hz physics tick from a `FighterIntent` and never reads
  devices, timers or animations. That keeps it deterministic, which is what the
  rollback netcode in step 2 needs. `FighterVisuals` only reads that state.
- **Animations follow the simulation.** `FighterAnimator` does not play clips
  at their own speed: it computes each clip's time from the fighter's state
  (for example windup progress), so the sword passes through the target on
  the exact tick the hit is resolved. Swings from the right are the left
  swings played backwards. Clips are mixed in three layers: walking legs,
  guard arms, and whole-body actions.
- **Each player's camera draws fighters differently** using render layers
  (`ViewLayers`): your own see-through copy, the opponent's outlined copy.
- **Input sources** turn a device into intents. A network source in step 2 is
  just another `InputSource`.
- **Combat events** (`Fighter.combat_event`) drive sound, sparks, HUD, stats
  and training tasks, so new feedback never touches the rules.
- **New moves or combos** are a few lines in `MoveLibrary`.
- **New fighters** are a profile in `data/fighters/`: any model with the
  KayKit Adventurers skeleton works, plus which hand-held parts to keep and
  an optional weapon.

## Tests

```
godot --headless --path . --script res://tests/run_tests.gd
```

Covers hits, blocks, parries, guard breaks, dodges, stamina, death, every
combo, input buffering, and that every fighter's model builds and its
animations line up with the simulation.

## Credits

Character models, animations and swords: [KayKit Adventurers Character
Pack](https://kaylousberg.itch.io/kaykit-adventurers) by Kay Lousberg
([kaylousberg.com](https://www.kaylousberg.com)), CC0. See
`assets/models/kaykit/LICENSE.txt`.

## Sounds

All sound effects are synthesised by `tools/generate_sfx.py` (needs numpy), so
there are no licence questions. Run `python tools/generate_sfx.py` to rebuild
them after changing a recipe.
