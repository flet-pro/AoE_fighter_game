import unittest

from controller.packets import PacketReader


# P1 holds A and C, P2 holds OK, and both controllers are connected.
PACKET = bytes.fromhex("A5 5A 01 FF 00 80 05 FF 80 10 03 17")
WRAPPED_PACKET = bytes.fromhex("A5 5A 01 00 00 80 05 FF 80 10 03 E8")


class PacketReaderTests(unittest.TestCase):
    def test_split_at_every_byte(self):
        for index in range(1, len(PACKET)):
            with self.subTest(index=index):
                reader = PacketReader()
                self.assertEqual(reader.feed(PACKET[:index]), [])
                self.assertEqual(len(reader.feed(PACKET[index:])), 1)

    def test_multiple_packets_and_sequence_wrap(self):
        first, second = PacketReader().feed(PACKET + WRAPPED_PACKET)
        self.assertEqual((first.sequence, second.sequence), (255, 0))
        self.assertEqual((first.p1.x, first.p1.y, first.p1.buttons), (0, 128, 5))
        self.assertEqual((first.p2.x, first.p2.y, first.p2.buttons), (255, 128, 16))
        self.assertTrue(first.p1.connected and first.p2.connected)

    def test_recovers_after_garbage_bad_checksum_and_unknown_version(self):
        bad_checksum = PACKET[:-1] + b"\x00"
        unknown_version = PACKET[:2] + b"\x02" + PACKET[3:-1] + b"\x14"
        reader = PacketReader()
        self.assertEqual(reader.feed(b"garbage" + bad_checksum + unknown_version), [])
        self.assertEqual(len(reader.feed(PACKET)), 1)

    def test_recovers_when_bad_candidate_contains_next_sync(self):
        self.assertEqual(len(PacketReader().feed(PACKET[:5] + PACKET)), 1)

    def test_connection_flags_are_independent(self):
        p1_only = PACKET[:-2] + b"\x01\x15"
        packet, = PacketReader().feed(p1_only)
        self.assertTrue(packet.p1.connected)
        self.assertFalse(packet.p2.connected)
