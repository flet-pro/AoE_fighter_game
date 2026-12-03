"""Decode the Arduino Uno's version 1 controller stream."""

from dataclasses import dataclass


SYNC = b"\xa5\x5a"
VERSION = 1
PACKET_SIZE = 12


@dataclass(frozen=True)
class PlayerState:
    x: int
    y: int
    buttons: int
    connected: bool


@dataclass(frozen=True)
class ControllerPacket:
    sequence: int
    p1: PlayerState
    p2: PlayerState


class PacketReader:
    def __init__(self):
        self._buffer = bytearray()

    def feed(self, data: bytes) -> list[ControllerPacket]:
        """Return complete, valid packets in wire order."""
        self._buffer.extend(data)
        packets = []
        while True:
            start = self._buffer.find(SYNC)
            if start == -1:
                # Keep a trailing first sync byte in case the next read completes it.
                self._buffer[:] = SYNC[:1] if self._buffer.endswith(SYNC[:1]) else b""
                break
            del self._buffer[:start]
            if len(self._buffer) < PACKET_SIZE:
                break

            packet = self._buffer[:PACKET_SIZE]
            checksum = 0
            for value in packet[2:-1]:
                checksum ^= value
            if packet[2] != VERSION or checksum != packet[-1]:
                del self._buffer[0]
                continue

            sequence, x1, y1, buttons1, x2, y2, buttons2, status = packet[3:-1]
            packets.append(
                ControllerPacket(
                    sequence,
                    PlayerState(x1, y1, buttons1, bool(status & 0x01)),
                    PlayerState(x2, y2, buttons2, bool(status & 0x02)),
                )
            )
            del self._buffer[:PACKET_SIZE]
        return packets
