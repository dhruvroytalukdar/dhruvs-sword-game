# Bladebound

A 3D one-versus-one sword duel built with [Godot 4](https://godotengine.org).
Read your opponent's attack direction, block or parry it, and punish with
combos. The plan has four steps:

1. **Offline combat prototype**: full combat on one PC, split screen for two
   players, a training arena, animated fighters.
2. **Online play**: you and a friend on different networks, with rollback
   netcode and a connection panel.
3. **Content** (in progress): three distinct muscular fighters (Gladiator,
   Barbarian, Ranger) and two dressed arenas.
4. Menus, lobby, settings and a Windows release build.

## Running it

1. Install **Godot 4.8** (standard build, not .NET) from
   [godotengine.org/download](https://godotengine.org/download).
2. Open Godot, click **Import**, and pick this folder's `project.godot`.
3. Press **F5** (Run Project).

The first launch offers the training arena. In a **Local duel** player 1 uses
keyboard and mouse and player 2 uses a controller (with two controllers, each
player gets one).

## Windows build

To make the shareable `.exe` (needs the Godot 4.8 export templates: in the
editor, Editor > Manage Export Templates > Download):

```
godot --headless --path . --export-release "Windows Desktop" build/windows/Bladebound.exe
```

The game is packed into that one file. To share it, zip the `.exe` (Windows
may warn that it is unsigned: More info > Run anyway).

## Playing online

Both players need the same version of the game. Pick **Play online** in the
main menu.

- **Room code (easiest):** one player clicks **Host a game**, presses
  **Copy** and sends the code in any chat. The other pastes it and clicks
  **Join**. A free public [noray](https://github.com/foxssake/noray) server
  introduces the two computers so they talk directly; if a router blocks
  that, it relays the traffic instead (a bit more lag). The servers are free
  community ones, so if neither answers, use a direct connection.
- **Direct connection:** the host clicks **Host directly** and tells the
  friend one of the addresses shown; the friend types it and clicks
  **Connect**. Works on the same Wi-Fi, over a free VPN such as
  [Tailscale](https://tailscale.com) or [Radmin VPN](https://www.radmin-vpn.com),
  or with UDP port 7777 forwarded on the host's router.
- If Windows asks whether to let the game through the firewall, click
  **Allow**.

Once connected, both pick a fighter, the host picks the arena and clicks
**Start match**. During a match:

- The **connection panel** (top right) shows signal bars, ping and packet
  loss. Press **H** (controller: **View**) for details: jitter, packet loss in
  each direction, the route (direct, NAT punch-through or relay), how often the
  game corrected a guess about your friend's input, and a 30-second graph.
- **Esc** opens a menu without pausing (the fight goes on, your fighter stands
  with its guard up) and offers **Leave match**.

### How the netcode works

Both computers run the same simulation and send each other only their inputs
(about 60 small packets a second). Your own inputs take effect after 2 ticks
(33 ms) so that, at normal ping, your friend's computer has them in time. When
your friend's input has not arrived yet, the game guesses that they keep doing
what they were doing; when the real input differs, it rewinds and replays the
last few ticks (**rollback**), usually invisible. Every half second the host
sends a checksum of the game state; if the other computer ever differs, it
takes the host's state and carries on. See `src/net/`.

To test with a bad network on one PC, run two copies with fake lag and loss:
`godot --path . -- --fake-lag=80 --fake-jitter=15 --fake-loss=5` (one-way
milliseconds, milliseconds, percent).

## Controls

| Action | Keyboard and mouse | Xbox controller | PlayStation controller |
| --- | --- | --- | --- |
| Move | WASD | Left stick | Left stick |
| Guard (hold) | Right mouse | LT | L2 |
| Guard direction | Flick mouse left/up/right, or arrow keys | Right stick or D-pad | Right stick or D-pad |
| Light attack | Left mouse | RB | R1 |
| Heavy attack | Shift + left mouse | RT | R2 |
| Parry | Q | LB | L1 |
| Guard break | E | X | Square |
| Dodge | Space + direction | A + direction | Cross + direction |
| Feint (cancel a heavy) | F | B | Circle |
| Pause | Esc | Menu | Options |
| Training: change dummy / hide help | Tab / H | Y / View | Triangle / Share |

Controller buttons go by position, not by the letter printed on them: dodge
is always the bottom face button. The in-game controls list names the
buttons for the controller that is plugged in (Xbox, PlayStation or
Nintendo labels), see `Bindings.pad_family()`.

Online and in training every controller drives your fighter. Windows
sometimes lists other devices as controllers (gaming keyboards and mice,
wheels, virtual or duplicate pads), and one with a stick or trigger stuck
away from centre would walk your fighter on its own, so an axis whose first
reading is far from centre is ignored until it moves (`InputHub.pad_axis()`).
Settings shows every controller the game sees, with live stick and trigger
values. Controllers only work in the focused window, so two copies on one PC
don't both follow the same controller.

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
  autoload/    Settings, InputHub (device tracking), Sfx, Music, Router
               (scene changes)
  combat/      Rules: enums, moves, combos, tuning, hit resolution
  fighter/     Fighter simulation (fighter.gd), profiles, and its looks:
               model (fighter_model.gd), animation (fighter_animator.gd,
               pose_sampler.gd), guard arrows (fighter_visuals.gd)
  input/       Bindings and input sources: keyboard/mouse, gamepad, dummy AI
  match/       DuelMatch (rounds, hit stop, save/load state), cameras,
               combat feedback
  net/         Online play: Online autoload (connecting, lobby messages,
               ping and loss), RollbackSession (netcode), OnlineDriver
               (runs a match online), InputCodec, NetStats
  arenas/      Castle courtyard and training yard scenes
  ui/          Main menu, online lobby, HUD, connection panel, pause,
               results, training panel
addons/        netfox.noray and netfox.internals (room codes via noray)
data/fighters/ Fighter profiles (Gladiator, Barbarian, Ranger, Training Dummy)
assets/audio/  Generated sound effects
assets/music/  Background music (from OpenGameArt, see LICENSE.txt)
assets/fonts/  Cinzel, Cinzel Decorative and Alegreya (OFL)
assets/characters/quaternius/  Muscular body, outfits and hair (CC0)
assets/animations/  fighter_animations.res (the clips the game plays) and
               source/ (the animation libraries they are taken from)
assets/models/ KayKit swords, and the Knight used as a source of dodges (CC0)
tests/         Automated tests, plus a two-copy online test
tools/         generate_sfx.py (re-creates the sounds),
               build_fighter_animations.gd (re-creates the clips)
```

### Design notes for adding features

- **The simulation is separate from the visuals.** `Fighter.tick()` advances
  combat by one 60 Hz physics tick from a `FighterIntent` and never reads
  devices, timers or animations. That keeps it deterministic, which is what the
  rollback netcode needs. `FighterVisuals` only reads that state.
- **Everything the simulation depends on is saved by `save_state()`** in
  `Fighter` and `DuelMatch`. A new field that affects combat must be added
  there, or online matches will drift apart (the checksum repair will catch
  it, but the test in `tests/test_netcode.gd` fails first).
- **Presentation follows the state.** Banners, sounds and sparks are shown
  from the match state and deduplicated, because online play may simulate a
  tick twice.
- **Animations follow the simulation.** `FighterAnimator` does not play clips
  at their own speed: it computes each clip's time from the fighter's state
  (for example windup progress), so the sword passes through the target on
  the exact tick the hit is resolved. Swings from the right are the left
  swings played backwards. Clips are mixed in three layers: walking legs,
  guard arms, and whole-body actions.
- **Menus are built in code** with `UiStyle` (colours, fonts, the theme the
  router sets on the window). The game's name comes from the project setting
  `application/config/name`; the title screen and window use it.
  `MenuBackdrop` is the 3D scene behind the main menu and lobby.
- **Each player's camera draws fighters differently** using render layers
  (`ViewLayers`): your own see-through copy, the opponent's outlined copy.
- **Input sources** turn a device into intents. Online, the local player's
  intent is packed by `InputCodec` and sent; the friend's arrives the same way.
- **Combat events** (`Fighter.combat_event`) drive sound, sparks, HUD, stats
  and training tasks, so new feedback never touches the rules.
- **New moves or combos** are a few lines in `MoveLibrary`.
- **New fighters** are a profile in `data/fighters/`: a body with the
  Quaternius (Unreal mannequin) skeleton, a skin texture, outfit and hair
  parts (`OutfitPart`), the bones the clothes cover (the skin under them is
  cut away so it can't poke through), and a sword with its length.
- **New animations** come from the libraries in `assets/animations/source/`.
  Add the clip's name to `tools/build_fighter_animations.gd` and run
  `godot --headless --path . --script res://tools/build_fighter_animations.gd`.
  It copies the clips the game uses into `fighter_animations.res`, keeps
  lunging clips on the spot (the simulation moves fighters, not the clip),
  and retargets the KayKit dodges and strafes onto the new skeleton.

## Tests

```
godot --headless --path . --script res://tests/run_tests.gd
```

Covers hits, blocks, parries, guard breaks, dodges, stamina, death, every
combo, input buffering, that every fighter's model builds and its animations
line up with the simulation, and the netcode: two matches playing each other
over a fake network that delays, reorders and loses packets must end in
exactly the state an offline replay of the same inputs reaches.

`tests/net_e2e.sh` starts two copies of the game, connects them over
localhost, lets two AI fighters duel for 20 seconds and checks both copies
agree (add `--fake-lag=60 --fake-jitter=15 --fake-loss=5` for a bad network).
`tests/net_e2e.sh --pad=host` (or `--pad=join`, `--pad=both`) tests the
controller online instead: simulated stick and trigger input goes through the
real input path, next to a "phantom" controller with a stuck stick, and each
step's movement and speed is checked.

## Credits

Fonts: [Cinzel and Cinzel Decorative](https://github.com/NDISCOVER/Cinzel) by
Natanael Gama and [Alegreya](https://github.com/huertatipografica/Alegreya)
by Huerta Tipografica, SIL Open Font License 1.1. See
`assets/fonts/LICENSE.txt`.

Fighters: [Universal Base Characters](https://quaternius.itch.io/universal-base-characters)
and [Modular Character Outfits - Fantasy](https://quaternius.itch.io/modular-character-outfits-fantasy)
by Quaternius, CC0. See `assets/characters/quaternius/LICENSE.txt`.

Animations: [Universal Animation Library](https://quaternius.itch.io/universal-animation-library)
and [Universal Animation Library 2](https://quaternius.itch.io/universal-animation-library-2)
by Quaternius, CC0. See `assets/animations/source/LICENSE.txt`.

Swords, and the dodge and strafe animations: [KayKit Adventurers Character
Pack](https://kaylousberg.itch.io/kaykit-adventurers) by Kay Lousberg
([kaylousberg.com](https://www.kaylousberg.com)), CC0. See
`assets/models/kaykit/LICENSE.txt`.

Room codes: [netfox.noray](https://github.com/foxssake/netfox) (v1.49.12,
MIT licence, see `addons/netfox.noray/LICENSE`) and the free public
[noray](https://github.com/foxssake/noray) servers run by Fox's Sake Studio
and tomfol.io.

## Music

Menus and training: "Fantasy: Lament for a Warrior's Soul" by RandomMind
(CC0). Duels: "Darkness March" by Alexandr Zhelanov
(https://soundcloud.com/alexandr-zhelanov), licensed under
[CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/). Both from
[OpenGameArt](https://opengameart.org); see `assets/music/LICENSE.txt`. The
`Music` autoload cross-fades between them.

## Sounds

All sound effects are synthesised by `tools/generate_sfx.py` (needs numpy), so
there are no licence questions. Run `python tools/generate_sfx.py` to rebuild
them after changing a recipe.
