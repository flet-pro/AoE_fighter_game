# Art of Engineering: tabletop fighting game

Team **ok with anything**: Petewat Chaoha, Cara Cong, Seisen Fu,
Jun Hong Lim, and Ethan Zhang.

A local two-player learning project using **Godot 3.6.3**. Planned hardware:
a Raspberry Pi 4, an Arduino Uno, a 1024 x 600 display, and two controllers.
Each player has one joystick and four buttons labeled A, B, C, and D.

## Current status

The project contains a two-fighter test arena.
The arena plays a looping eight-frame background at 1024 × 600.
Both fighters use the same Fighter scene and script, with different artwork
and keyboard controls. Movement, jumping, punch animation, and opponent-facing
logic are implemented.

Punches connect at close range as well as at full reach. The fighter script
applies punch damage and updates both health bars through a health-change
signal. Fighters can crouch, guard, and play a knockdown animation at
zero health. The HUD announces which fighter was knocked out and both
players' controls lock. A game over screen then returns to the title screen by itself.
Punches deal 10 damage. Grounded side kicks deal 15 damage and have a
0.3-second cooldown after the animation ends. Simultaneous finishing
hits produce a draw. A crouching fighter can shuffle slowly left or right. Holding down crouches in place, and punches miss a
crouching fighter. Holding guard blocks hits standing, crouching
(crouch block), or in the air (air guard). A guarding fighter cannot move on
the ground or attack.

Each fighter has a blue guard bar and a yellow stamina bar under the health bar.
The guard bar drains while guard is held (20 per second) and when a punch is
blocked (25). A kick against a guard is a guard break. Holding guard until
the bar is empty only drops the guard, with no stun. A guard that breaks,
from a kick or a blocked hit that empties the bar, plays the guard-break animation and stuns the
fighter for 1.2 seconds. The broken bar turns grey and the guard cannot be used
until the bar refills to 30. The guard refills at 12 per second, 0.6 seconds
after guarding stops. Each backstep costs 35 stamina and needs at least that
much. Stamina refills at 12 per second, 0.8 seconds after a backstep. The
backstep cooldown is 0.3 seconds.

Hits, blocks, and guard breaks show an impact burst: orange for a hit, blue for
a block, and a larger orange burst for a guard break. Stars circle a stunned
fighter's head. The title screen has its own music loop. Each round starts the next of three
fight tracks from its beginning. Hits, blocks,
guard breaks, and evaded attacks (a punch over a crouch or a kick under a jump)
each have a sound effect, and backsteps play the dodge whoosh. The music and
sounds are synthesized by `tools/make_audio.py` (requires numpy); run it from
the project root to regenerate `game/assets/audio/`. Jumping protects against kicks until the fighter lands.
### Uppercut

Press up and punch together (stick up + D, or W + E for Black, I + U for Red).
You stay on the ground. The upward punch does 16 damage, catches jumping opponents and drains 35 guard
when blocked. A miss leaves you open for 0.4 s.
Jumps start 0.08 s after pressing up, to leave room for the punch.

### Air attacks

Press kick (A) while airborne for a dive kick, once per jump,
at least 0.2 s after leaving the ground. It drives
diagonally down to the left or right, whichever way the stick is held, or at the
opponent with the stick centered. It deals 12 damage. A missed landing leaves
you open for 0.4 s, a connected one for 0.08 s. A standing or air guard blocks
it and loses 35 guard; crouching, even while guarding, does not stop it. Punch
does nothing in the air.

### Hit recovery

A punch stuns for 0.27 s and a kick or dive kick for 0.33 s, after any hit
freeze. Hits and blocks push the defender back (the attacker, if the defender is
against a wall). Hits that follow within 0.45 s of recovering form a combo and
do 100%, 80% and 60% damage. The third hit, or any uppercut, knocks down. A
knocked-down fighter blinks and cannot be hit until shortly after standing.
There is also 0.1 s of protection after normal hitstun. A button pressed up to
0.15 s early still comes out.

A finishing hit plays the knockdown animation.
Both fighters play a short landing animation when they touch down after a jump.
If one fighter lands on the other, the lower fighter can walk out and the
upper fighter drops to the arena floor.
A backstep quickly moves the fighter away from their opponent. The one-second
cooldown starts when the backstep finishes or a hit interrupts it.
Countdown and the round timer are still planned. A Python packet reader and
serial monitor are available for the Arduino controls. The monitor can
forward controller input to Godot over the local connection.
Raspberry Pi and physical controller behavior remain unverified.

## Check the Arduino controller stream

Run these commands from the project root with Python 3.9 or later.

```sh
python3 -B -m unittest discover -s controller/tests -v
python3 -B -m controller.read_serial --port /dev/ttyACM0
```

The packet tests use sample bytes and run with Python alone. The serial
monitor requires `pyserial` in your Python environment and an Arduino Uno
running the controller firmware. On the Pi, use the device path assigned to
the Uno. Move one stick or press one button at a time and check that only the
corresponding player changes on screen. Press Ctrl+C to exit.

### Play with the Arduino controllers

Start the Godot game and run the monitor with `--godot` from the project root.
Use the Uno's serial device path in place of `/dev/ttyACM0` on your computer.

```sh
python3 -B -m controller.read_serial --port /dev/ttyACM0 --godot
```

Let the sticks return to center and release the buttons when connecting.
Move the stick left or right to walk, push up to jump, and hold down to
crouch. A kicks, B backsteps, hold C to guard, and D punches. The game over screen returns to the title by itself. The bridge treats high stick Y values as up by default. Add
`--invert-y` for sticks that report low Y values when pushed up.
The keyboard also works during controller play.

### Raspberry Pi launch script

From the project root, `./run_pi.sh` starts the controller bridge and the game
(`godot3`) fullscreen; closing the game stops the bridge. `./run_pi.sh check`
only shows controller input, and `./run_pi.sh rate`
measures how many packets per second arrive (the firmware aims for 100). Use `PORT=/dev/ttyUSB0 ./run_pi.sh` for another
serial device.

## Download and run

1. Use **Code -> Download ZIP** on GitHub and extract the download, or clone:

   ```sh
   git clone https://github.com/flet-pro/AoE_fighter_game.git
   ```

2. Install [Godot 3.6.3](https://godotengine.org/download/archive/3.6.3-stable/).
   Use **Godot 3**, not Godot 4.
3. In Godot's Project Manager, click **Import** and select `game/project.godot`.
4. Open the project and wait for its images to import.
5. Press **F5** to run the project. Alternatively, open
   `scenes/FighterTest.tscn` and press **F6** to run that scene.
   On a Mac, the **Fn** key may also be needed. Press **F8** to stop.

**TitleScreen is the project's main scene** and leads into FighterTest. Run
those rather than Fighter
alone: the test scene supplies each fighter's input actions and opponent
reference.

## Title screen

The game opens on a title screen. The match starts when both players push
their sticks down within 0.5 seconds of each other. Clicking the sticks in
(OK) works too. On the keyboard, use S and K. The game returns here after each game over.

## Hit feel

A clean hit shows a large spark with speed streaks and flying embers, flashes
the fighter who was hit, freezes both drawings for a few frames, and shakes the
arena. Blocks and guard breaks freeze and shake too.

## Game over

About a second after a knockout, a game over screen names the winner and plays
a victory fanfare. It counts down for 6 seconds and then returns to the title
screen on its own.

## Keyboard controls

| Player | Move left / right | Up (jump) | Down (crouch) | Punch | Kick | Guard (hold) | Backstep |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Black | A / D | W | S | E | R | Q | F |
| Red | J / L | I | K | U | P | O | H |

Hold Down and Guard together for a crouching block.

## Included files

- `game/project.godot`: Godot project settings and input actions.
- `game/scenes/`: fighter, test arena, and game script.
- `game/animations/`: black and red SpriteFrames resources.
- `game/assets/`: artwork used by the game, including its import settings.

Godot itself is not bundled. Godot regenerates its import cache when the
project is first opened. Factory skills, learning guides, original unused
artwork, test helpers, credentials, and local downloads are not part of the
current published files.

## Validation and artwork

Published project-resource references were checked. A preview-free copy
started through the default main scene in Godot 3.6.3's no-window mode and
initialized both fighters. This does not verify graphics or gameplay.

The macOS no-window editor import still logs an existing texture
resource-cache error for `black/dodge/00.png`, despite exiting with code 0.
The Apple M1 renderer also logs a texture warning. A GUI playthrough,
Raspberry Pi behavior, and physical controls have not been verified.

Check the artwork's original license before redistributing or reusing it;
this repository does not add a new artwork license.
