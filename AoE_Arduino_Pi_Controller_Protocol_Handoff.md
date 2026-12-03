# AoE Fighter Game — Arduino → Raspberry Pi Controller Packet Handoff

Use this document as the implementation contract for integrating the Arduino controller input into the Raspberry Pi / Godot 3.6.3 game.

## System Architecture

Player 1 controller ─┐
                     ├── Arduino Uno ── USB serial ── Raspberry Pi 4 ── Godot 3.6.3
Player 2 controller ─┘

The Arduino reads both controller modules and sends one fixed-size binary packet over USB serial every 10 ms.

The Pi should have **one serial input manager** that owns the serial port, parses packets, and exposes the current normalized state for both players to the rest of the game.

Do **not** have Player 1 and Player 2 scripts independently open the serial port.

## Serial Settings

- Port: normally `/dev/ttyACM0`
- Baud rate: `115200`
- Packet rate: `100 Hz`
- Packet interval: `10 ms`
- Packet size: `12 bytes`

Example Python serial initialization:

```python
import serial

ser = serial.Serial(
    "/dev/ttyACM0",
    115200,
    timeout=0.01
)
```

## Packet Format

Each packet is exactly 12 bytes:

| Byte | Meaning |
|---|---|
| 0 | `0xA5` sync byte 1 |
| 1 | `0x5A` sync byte 2 |
| 2 | `0x01` protocol version |
| 3 | sequence number, increments 0–255 and wraps |
| 4 | Player 1 joystick X, 0–255 |
| 5 | Player 1 joystick Y, 0–255 |
| 6 | Player 1 button bitfield |
| 7 | Player 2 joystick X, 0–255 |
| 8 | Player 2 joystick Y, 0–255 |
| 9 | Player 2 button bitfield |
| 10 | controller connection-status bitfield |
| 11 | XOR checksum of bytes 2–10 |

Binary layout:

```text
A5 5A 01 SS X1 Y1 B1 X2 Y2 B2 ST CC
```

## Joystick Values

Each joystick axis is an unsigned byte:

```text
0 -------- ~128 -------- 255
```

Neutral is usually near `128`, but may vary slightly.

For initial testing, use a deadzone roughly like:

```text
0–95      negative direction
96–160    neutral
161–255   positive direction
```

These thresholds should be tuned after testing the real controllers.

Suggested normalized state exposed to the game:

```text
left
right
up
down
```

## Button Bitfield

Bytes 6 and 9 encode the buttons:

```text
bit 0 = A
bit 1 = B
bit 2 = C
bit 3 = D
bit 4 = OK / joystick click
```

Examples:

```text
0x00 = no buttons
0x01 = A
0x02 = B
0x04 = C
0x08 = D
0x10 = OK
0x05 = A + C simultaneously
```

The Arduino already converts the controller hardware's event-style button output into continuous held/not-held states.

The Pi does **not** need to interpret click, release, double-click, or long-press events.

## Current Intended Game Mapping

```text
A = Punch
B = Kick
C = Dash
D = Special
OK = optional / Start / future function
```

Joystick:

```text
left/right = movement
up         = jump
down       = crouch
hold away  = block
```

The game should ideally expose controller state like:

```text
P1:
left
right
up
down
punch
kick
dash
special
ok

P2:
left
right
up
down
punch
kick
dash
special
ok
```

## Connection Status Byte

Byte 10:

```text
bit 0 = Player 1 controller connected
bit 1 = Player 2 controller connected
```

Examples:

```text
0x00 = neither connected
0x01 = only P1 connected
0x02 = only P2 connected
0x03 = both connected
```

## Checksum

Byte 11 is the XOR of bytes 2 through 10.

```python
checksum = 0

for value in packet[2:11]:
    checksum ^= value

valid = checksum == packet[11]
```

Discard packets with invalid checksums.

## Sync / Buffering Requirements

Do **not** assume one serial `read()` call returns exactly one packet.

Maintain a byte buffer.

Parser logic:

1. Read available serial bytes into a buffer.
2. Search for the two-byte sync sequence `A5 5A`.
3. Discard any garbage before sync.
4. Wait until at least 12 bytes are available.
5. Read 12 bytes as one candidate packet.
6. Validate the checksum.
7. If valid, parse it and update P1/P2 state.
8. If invalid, advance one byte and search for sync again.

## Sequence Number

Byte 3 increments:

```text
0, 1, 2, 3, ... 254, 255, 0, 1 ...
```

This can be used to detect dropped packets.

The game does not need to process all 100 packets individually. It should always keep the newest valid controller state and let the 60 Hz Godot loop read that state.

## Recommended Pi-Side Architecture

Create one input layer/service, for example:

```text
ControllerSerialManager
```

Responsibilities:

```text
open /dev/ttyACM0
read bytes
buffer data
find sync
validate checksum
parse packets
track connection status
apply joystick deadzones
expose P1/P2 states
```

The rest of the game should not know anything about:

```text
0xA5
0x5A
checksums
serial buffering
Arduino
I2C
```

It should only query normalized input state.

Conceptually:

```text
Arduino packet
      ↓
ControllerSerialManager
      ↓
normalized P1/P2 state
      ↓
existing player movement/combat code
```

## Example Python Packet Receiver

```python
import serial

PORT = "/dev/ttyACM0"
BAUD = 115200

PACKET_SIZE = 12
SYNC = b"\xA5\x5A"

ser = serial.Serial(
    PORT,
    BAUD,
    timeout=0.01
)

buffer = bytearray()

def checksum_valid(packet):
    checksum = 0
    for value in packet[2:11]:
        checksum ^= value
    return checksum == packet[11]

while True:
    data = ser.read(64)

    if data:
        buffer.extend(data)

    while len(buffer) >= PACKET_SIZE:
        sync_index = buffer.find(SYNC)

        if sync_index == -1:
            buffer = buffer[-1:]
            break

        if sync_index > 0:
            del buffer[:sync_index]

        if len(buffer) < PACKET_SIZE:
            break

        packet = buffer[:PACKET_SIZE]

        if not checksum_valid(packet):
            del buffer[0]
            continue

        del buffer[:PACKET_SIZE]

        version = packet[2]
        sequence = packet[3]

        p1_x = packet[4]
        p1_y = packet[5]
        p1_buttons = packet[6]

        p2_x = packet[7]
        p2_y = packet[8]
        p2_buttons = packet[9]

        status = packet[10]

        p1_connected = bool(status & 0x01)
        p2_connected = bool(status & 0x02)

        # Update the game's shared input state here.
```

## Raspberry Pi Permissions

The Pi user may need access to the serial device.

Run once:

```bash
sudo usermod -a -G dialout $USER
```

Then log out/reboot.

Check:

```bash
ls -l /dev/ttyACM0
```

The Arduino normally appears as:

```text
/dev/ttyACM0
```

## Important Integration Goal

The existing game already has movement/combat logic.

Do not rewrite that logic around serial communication.

Instead, make the Arduino input behave like another input source feeding the existing system.

Target separation:

```text
hardware protocol
      ↓
serial input manager
      ↓
normalized actions
      ↓
existing player/game code
```

This keeps the game testable with keyboard controls while also supporting the physical arcade controllers.
