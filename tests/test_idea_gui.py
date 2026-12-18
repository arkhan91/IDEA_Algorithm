import unittest

from tools.idea_gui import (
    FRAME_SIZE,
    RESPONSE_SIZE,
    STANDARD_KEY,
    STANDARD_PLAINTEXT,
    encrypt_block,
    parse_hex,
    verify_exchange,
)


class IdeaGuiFrameTest(unittest.TestCase):
    def test_first_standard_frame_send_and_receive(self) -> None:
        plaintext = parse_hex(STANDARD_PLAINTEXT, 8, "Plaintext")
        key = parse_hex(STANDARD_KEY, 16, "Key")
        request = plaintext + key
        expected = encrypt_block(
            int.from_bytes(key, "big"),
            int.from_bytes(plaintext, "big"),
        ).to_bytes(RESPONSE_SIZE, "big")

        self.assertEqual(len(request), FRAME_SIZE)
        self.assertEqual(request[0], 0x00)
        self.assertEqual(request[8], 0x00)

        actual = bytes.fromhex("11FBED2B01986DE5")
        verified, log = verify_exchange(request, actual, expected)

        self.assertTrue(verified)
        self.assertIn("TX[0]=00", log)
        self.assertIn("RX[0]=11", log)
        self.assertEqual(actual[0], 0x11)

    def test_known_vector_mismatch_is_reported(self) -> None:
        request = bytes(FRAME_SIZE)
        actual = bytes(RESPONSE_SIZE)
        expected = bytes.fromhex("11FBED2B01986DE5")

        verified, log = verify_exchange(request, actual, expected)

        self.assertFalse(verified)
        self.assertIn("FAIL:", log)
        self.assertIn("RX[0]=00", log)


if __name__ == "__main__":
    unittest.main()
