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
signal. Fighters can dodge and play a knockdown animation at
zero health. The HUD announces which fighter was knocked out and both
players' controls lock. Once the result appears, press any keyboard key or
gamepad button to start a fresh round.
Punches deal 10 damage. Grounded side kicks deal 15 damage and have a
0.3-second cooldown after the animation ends. Simultaneous finishing
hits produce a draw. Dodge protects against punches for the entire dodge
animation and has a 0.4-second cooldown. Jumping protects against kicks until
the fighter lands.
Fighters briefly recoil after a punch or dip after a side kick. A finishing
hit plays the knockdown animation.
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
Move the stick left or right to walk and push up to jump. A kicks, B backsteps,
C dodges, and D punches. After a round, either player's A–D buttons can
restart. The bridge treats high stick Y values as up by default. Add
`--invert-y` for sticks that report low Y values when pushed up.
The keyboard also works during controller play.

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

**FighterTest is the project's main scene.** Run it rather than Fighter
alone: the test scene supplies each fighter's input actions and opponent
reference.

## Keyboard controls

| Player | Move left / right | Up (jump) | Down | Punch | Kick | Dodge | Backstep |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Black | A / D | W | — | E | R | Q | F |
| Red | J / L | I | K | U | P | O | H |

Down is mapped in the Input Map and awaits gameplay code.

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
