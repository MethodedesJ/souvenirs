import tempfile
import unittest
from pathlib import Path

from source import source


class TestSource(unittest.TestCase):
    def fabrique(self, version="0.1.0"):
        with tempfile.TemporaryDirectory() as d:
            ipa = Path(d, "Souvenirs.ipa")
            ipa.write_bytes(b"abc")
            return source(ipa, version, "12", "moi/depot", "Premier essai", "2026-12-28T10:00:00Z")

    def test_ce_que_lit_baristore(self):
        s = self.fabrique()
        app = s["apps"][0]
        v = app["versions"][0]
        self.assertEqual(s["identifier"], "re.souvenirs.source")
        self.assertEqual(app["bundleIdentifier"], "re.souvenirs.quotidien")
        self.assertEqual(len(app["versions"]), 1)
        self.assertEqual(v["downloadURL"], "https://github.com/moi/depot/releases/download/v0.1.0/Souvenirs.ipa")
        self.assertEqual((v["version"], v["buildVersion"], v["size"], v["minOSVersion"]), ("0.1.0", "12", 3, "17.4"))
        self.assertEqual(v["sha256"], "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        self.assertEqual((v["date"], v["localizedDescription"]), ("2026-12-28T10:00:00Z", "Premier essai"))

    def test_version_mal_formee(self):
        for mauvaise in ("1.0", "v1.0.0", "1.0.0 ", "01.0.0"):
            with self.subTest(mauvaise), self.assertRaises(ValueError):
                self.fabrique(mauvaise)


if __name__ == "__main__":
    unittest.main()
