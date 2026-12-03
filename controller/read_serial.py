"""Show controller changes from one serial port for hardware bring-up."""

import argparse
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
    args = parser.parse_args()

    try:
        import serial
    except ImportError:
        print("This command requires pyserial in the active Python environment.", file=sys.stderr)
        return 1

    reader = PacketReader()
    last_state = None
    try:
        with serial.Serial(args.port, 115200, timeout=0.01) as port:
            print(f"Listening on {args.port} at 115200 baud. Press Ctrl+C to stop.", flush=True)
            while True:
                for packet in reader.feed(port.read(64)):
                    state = describe_player(packet.p1), describe_player(packet.p2)
                    if state != last_state:
                        print(f"{packet.sequence:3}  P1 {state[0]}  |  P2 {state[1]}", flush=True)
                        last_state = state
    except KeyboardInterrupt:
        return 0
    except serial.SerialException as error:
        print(f"Serial error on {args.port}: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
