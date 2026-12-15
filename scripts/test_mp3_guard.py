import json
from pathlib import Path
import tempfile
import unittest
from mp3_guard import check, text_hash


class GuardTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root / '.zynk').mkdir()
        (self.root / 'engine.txt').write_bytes(b'working\n')
        (self.root / 'menu.txt').write_text('download_mp3 other feature', encoding='utf-8')
        self.manifest = {'version': 1, 'files': {
            'engine.txt': {'sha256': text_hash(b'working\n')},
            'menu.txt': {'contains': ['download_mp3']}}}
        self.save_manifest()

    def save_manifest(self):
        (self.root / '.zynk/mp3-protected.json').write_text(json.dumps(self.manifest), encoding='utf-8')

    def test_accepts_baseline_and_windows_line_endings(self):
        self.assertEqual([], check(self.root))
        (self.root / 'engine.txt').write_bytes(b'working\r\n')
        self.assertEqual([], check(self.root))

    def test_detects_removed_engine(self):
        (self.root / 'engine.txt').unlink()
        self.assertTrue(any('MISSING: engine.txt' in e for e in check(self.root)))

    def test_detects_replaced_engine(self):
        (self.root / 'engine.txt').write_text('disabled', encoding='utf-8')
        self.assertTrue(any('CHANGED: engine.txt' in e for e in check(self.root)))

    def test_allows_unrelated_menu_changes_but_detects_removed_integration(self):
        (self.root / 'menu.txt').write_text('download_mp3 new unrelated UI', encoding='utf-8')
        self.assertEqual([], check(self.root))
        (self.root / 'menu.txt').write_text('new unrelated UI', encoding='utf-8')
        self.assertTrue(any('MISSING INTEGRATION:' in e for e in check(self.root)))

    def test_rejects_path_escape(self):
        self.manifest['files']['../outside'] = {'contains': ['anything']}
        self.save_manifest()
        with self.assertRaises(ValueError):
            check(self.root)


if __name__ == '__main__':
    unittest.main()
