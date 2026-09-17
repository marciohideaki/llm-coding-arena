"""Tests for util.py — helpers shared across benchmark and auditor."""
from __future__ import annotations

import shutil
import tempfile
import unittest
from pathlib import Path

from benchmark.util import count_files, format_duration, load_json, save_json, text_sha256


class TestTextSha256(unittest.TestCase):
    def test_deterministic(self) -> None:
        self.assertEqual(text_sha256("hello"), text_sha256("hello"))

    def test_different_inputs(self) -> None:
        self.assertNotEqual(text_sha256("a"), text_sha256("b"))

    def test_returns_hex_string(self) -> None:
        result = text_sha256("test")
        self.assertEqual(len(result), 64)
        self.assertTrue(all(c in "0123456789abcdef" for c in result))


class TestFormatDuration(unittest.TestCase):
    def test_none_returns_dash(self) -> None:
        self.assertEqual(format_duration(None), "\u2014")

    def test_under_60_seconds(self) -> None:
        self.assertEqual(format_duration(30.5), "30.5s")

    def test_exactly_60_seconds(self) -> None:
        self.assertEqual(format_duration(60), "1m00s")

    def test_over_60_seconds(self) -> None:
        self.assertEqual(format_duration(125), "2m05s")

    def test_zero(self) -> None:
        self.assertEqual(format_duration(0), "0.0s")


class TestCountFiles(unittest.TestCase):
    def setUp(self) -> None:
        self.tmpdir = tempfile.mkdtemp()
        self.root = Path(self.tmpdir)

    def tearDown(self) -> None:
        shutil.rmtree(self.tmpdir, ignore_errors=True)

    def test_counts_files(self) -> None:
        (self.root / "a.txt").write_text("x")
        (self.root / "sub").mkdir()
        (self.root / "sub" / "b.txt").write_text("y")
        self.assertEqual(count_files(self.root), 2)

    def test_ignores_git_dir(self) -> None:
        (self.root / ".git").mkdir()
        (self.root / ".git" / "config").write_text("x")
        (self.root / "real.txt").write_text("y")
        self.assertEqual(count_files(self.root), 1)

    def test_ignores_build_dir(self) -> None:
        (self.root / "_build").mkdir()
        (self.root / "_build" / "out.beam").write_text("x")
        (self.root / "src.ex").write_text("y")
        self.assertEqual(count_files(self.root), 1)

    def test_ignores_deps_dir(self) -> None:
        (self.root / "deps").mkdir()
        (self.root / "deps" / "phoenix").mkdir()
        (self.root / "deps" / "phoenix" / "mix.exs").write_text("x")
        (self.root / "real.ex").write_text("y")
        self.assertEqual(count_files(self.root), 1)

    def test_empty_dir(self) -> None:
        self.assertEqual(count_files(self.root), 0)


class TestJsonRoundtrip(unittest.TestCase):
    def setUp(self) -> None:
        self.tmpdir = tempfile.mkdtemp()
        self.root = Path(self.tmpdir)

    def tearDown(self) -> None:
        shutil.rmtree(self.tmpdir, ignore_errors=True)

    def test_save_and_load(self) -> None:
        p = self.root / "test.json"
        save_json(p, {"key": "value", "num": 42})
        result = load_json(p)
        self.assertEqual(result, {"key": "value", "num": 42})

    def test_save_creates_parent_dirs(self) -> None:
        p = self.root / "sub" / "deep" / "test.json"
        save_json(p, {"ok": True})
        self.assertTrue(p.exists())
        self.assertEqual(load_json(p), {"ok": True})

    def test_unicode_preserved(self) -> None:
        p = self.root / "unicode.json"
        save_json(p, {"text": "cafe\u0301 \u2014 \u00e9l\u00e8ve"})
        result = load_json(p)
        self.assertEqual(result["text"], "cafe\u0301 \u2014 \u00e9l\u00e8ve")


if __name__ == "__main__":
    unittest.main()
