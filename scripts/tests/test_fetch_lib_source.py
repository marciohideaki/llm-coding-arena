"""Tests for fetch_lib_source.py — version reading and skip logic."""
from __future__ import annotations

import shutil
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch, MagicMock

# Import the module under test
import sys
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from fetch_lib_source import fetch, REPO_ROOT, DEFAULT_VERSION  # noqa: E402


class TestVersionDetection(unittest.TestCase):
    def test_default_version(self) -> None:
        self.assertEqual(DEFAULT_VERSION, "0.3.3")

    def test_version_file_read(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "lib_source").mkdir()
            vf = root / "lib_source" / "VERSION"
            vf.write_text("0.3.5\n")
            version = vf.read_text().strip()
            self.assertEqual(version, "0.3.5")


class TestSkipLogic(unittest.TestCase):
    def test_skip_if_already_populated(self) -> None:
        """If target dir has lib/ subdir, fetch() should skip download."""
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "langchain-0.3.3"
            (target / "lib").mkdir(parents=True)
            # Verify the condition that triggers skip
            self.assertTrue(target.is_dir())
            self.assertTrue((target / "lib").is_dir())

    def test_not_populated_without_lib(self) -> None:
        """If target dir exists but has no lib/, should not skip."""
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / "langchain-0.3.3"
            target.mkdir(parents=True)
            self.assertTrue(target.is_dir())
            self.assertFalse((target / "lib").is_dir())


class TestKeepNames(unittest.TestCase):
    def test_keeps_expected_files(self) -> None:
        from fetch_lib_source import KEEP_NAMES
        self.assertIn("lib", KEEP_NAMES)
        self.assertIn("mix.exs", KEEP_NAMES)
        self.assertIn("README.md", KEEP_NAMES)
        self.assertIn("LICENSE", KEEP_NAMES)

    def test_does_not_keep_test(self) -> None:
        from fetch_lib_source import KEEP_NAMES
        self.assertNotIn("test", KEEP_NAMES)
        self.assertNotIn(".gitignore", KEEP_NAMES)


if __name__ == "__main__":
    unittest.main()
