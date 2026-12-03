"""Measure how many controller packets per second arrive from the Uno."""

import argparse
import sys
import time

from controller.packets import PacketReader


def measure(port, seconds: float) -> float:
    reader = PacketReader()
    count = 0
    start = time.monotonic()
    while time.monotonic() - start < seconds:
        count += len(reader.feed(port.read(64)))
    return count / (time.monotonic() - start)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", default="/dev/ttyACM0", help="Arduino serial device")
    parser.add_argument("--seconds", type=float, default=5.0, help="How long to measure")
    args = parser.parse_args()

    try:
        import serial
    except ImportError:
        print("This command requires pyserial in the active Python environment.", file=sys.stderr)
        return 1

    try:
        with serial.Serial(args.port, 115200, timeout=0.01) as port:
            print("Waiting for the Uno to restart...", flush=True)
            time.sleep(3)  # opening the port resets the Uno
            port.reset_input_buffer()
            print(f"Measuring for {args.seconds:g} seconds...", flush=True)
            rate = measure(port, args.seconds)
    except KeyboardInterrupt:
        return 0
    except serial.SerialException as error:
        print(f"Serial error on {args.port}: {error}", file=sys.stderr)
        return 1

    if rate == 0:
        print("No packets received. Check the sketch and the port.")
        return 1
    print(f"{rate:.1f} Hz ({1000 / rate:.1f} ms between packets; the sketch aims for 100 Hz)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
