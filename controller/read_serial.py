"""Show controller changes from one serial port for hardware bring-up."""

import argparse
from contextlib import nullcontext
import socket
import sys

from controller.packets import PacketReader, PlayerState


def describe_player(state: PlayerState) -> str:
    if not state.connected:
        return "disconnected"
    buttons = [
        name for bit, name in enumerate(("A", "B", "C", "D", "OK"))
        if state.buttons & (1 << bit)
    ]
    return f"X={state.x:3} Y={state.y:3} buttons={'+'.join(buttons) or '-'}"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", default="/dev/ttyACM0", help="Arduino serial device")
    parser.add_argument("--godot", action="store_true", help="Forward controller input to the local game")
    parser.add_argument("--invert-y", action="store_true", help="Use when pushing up produces a low Y value")
    args = parser.parse_args()

    try:
        import serial
    except ImportError:
        print("This command requires pyserial in the active Python environment.", file=sys.stderr)
        return 1

    reader = PacketReader()
    last_state = None
    try:
        output = socket.socket(socket.AF_INET, socket.SOCK_DGRAM) if args.godot else nullcontext()
        with output as udp, serial.Serial(args.port, 115200, timeout=0.01) as port:
            print(f"Listening on {args.port} at 115200 baud. Press Ctrl+C to stop.", flush=True)
            if udp:
                print("Forwarding to Godot on 127.0.0.1:42424.", flush=True)
            while True:
                for packet in reader.feed(port.read(64)):
                    if udp:
                        p1, p2 = packet.p1, packet.p2
                        status = int(p1.connected) | (int(p2.connected) << 1)
                        # Godot expects up at the low end. Our sticks report up high.
                        y1 = p1.y if args.invert_y else 255 - p1.y
                        y2 = p2.y if args.invert_y else 255 - p2.y
                        snapshot = bytes((1, packet.sequence,
                                          p1.x, y1, p1.buttons & 15,
                                          p2.x, y2, p2.buttons & 15, status))
                        udp.sendto(snapshot, ("127.0.0.1", 42424))
                        continue
                    state = describe_player(packet.p1), describe_player(packet.p2)
                    if state != last_state:
                        print(f"{packet.sequence:3}  P1 {state[0]}  |  P2 {state[1]}", flush=True)
                        last_state = state
    except KeyboardInterrupt:
        return 0
    except serial.SerialException as error:
        print(f"Serial error on {args.port}: {error}", file=sys.stderr)
        return 1
    except OSError as error:
        print(f"Controller input error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
