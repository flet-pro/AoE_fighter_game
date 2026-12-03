#!/usr/bin/env bash
# Raspberry Pi: forward the Arduino controllers and start the game fullscreen.
#   ./run_pi.sh           play
#   ./run_pi.sh check     only show controller input (Ctrl+C to quit)
#   ./run_pi.sh rate      measure the controller packet rate for 5 seconds
# Another serial device: PORT=/dev/ttyUSB0 ./run_pi.sh
set -u
cd "$(dirname "$0")" || exit 1
PORT="${PORT:-/dev/ttyACM0}"

if [ "${1:-}" = "check" ]; then
	exec python3 -B -m controller.read_serial --port "$PORT"
fi

if [ "${1:-}" = "rate" ]; then
	exec python3 -B -m controller.measure_rate --port "$PORT"
fi

python3 -B -m controller.read_serial --port "$PORT" --godot &
bridge=$!
# Stop the bridge when the game closes, so the serial port is freed.
trap 'kill "$bridge" 2>/dev/null' EXIT
trap 'exit 130' INT TERM

sleep 1
if ! kill -0 "$bridge" 2>/dev/null; then
	echo "Controller bridge did not start; the game will run with the keyboard only." >&2
fi

cd game && godot3 -f project.godot
