"""Tests for the pure-Python _grep() replacement in auditor.py."""
from __future__ import annotations

import shutil
import tempfile
import unittest
from pathlib import Path

from benchmark.auditor import _grep


class TestGrepBasic(unittest.TestCase):
    def setUp(self) -> None:
        self.tmpdir = tempfile.mkdtemp()
        self.root = Path(self.tmpdir)

    def tearDown(self) -> None:
        shutil.rmtree(self.tmpdir, ignore_errors=True)

    def test_finds_symbol_in_ex_file(self) -> None:
        (self.root / "example.ex").write_text(
            "defmodule Foo do\n  def bar, do: :ok\nend\n"
        )
        results = _grep("bar", self.root)
        self.assertEqual(len(results), 1)
        self.assertIn(":2:", results[0])

    def test_finds_symbol_in_exs_file(self) -> None:
        (self.root / "test_file.exs").write_text("assert bar() == :ok\n")
        results = _grep("bar", self.root)
        self.assertEqual(len(results), 1)

    def test_finds_symbol_in_heex_file(self) -> None:
        (self.root / "page.html.heex").write_text("<div><%= @bar %></div>\n")
        results = _grep("bar", self.root)
        self.assertEqual(len(results), 1)

    def test_ignores_non_elixir_files(self) -> None:
        (self.root / "readme.md").write_text("bar is mentioned here\n")
        results = _grep("bar", self.root)
        self.assertEqual(results, [])

    def test_missing_directory_returns_empty(self) -> None:
        results = _grep("anything", self.root / "nonexistent")
        self.assertEqual(results, [])

    def test_regex_pattern(self) -> None:
        (self.root / "mod.ex").write_text("defmodule LangChain.Foo do\nend\n")
        results = _grep(r"defmodule\s+LangChain", self.root)
        self.assertEqual(len(results), 1)

    def test_invalid_regex_returns_empty(self) -> None:
        (self.root / "mod.ex").write_text("hello\n")
        results = _grep("[invalid", self.root)
        self.assertEqual(results, [])

    def test_recursive_search(self) -> None:
        sub = self.root / "lib" / "deep"
        sub.mkdir(parents=True)
        (sub / "nested.ex").write_text("def target_fn, do: :ok\n")
        results = _grep("target_fn", self.root)
        self.assertEqual(len(results), 1)

    def test_multiple_matches_in_file(self) -> None:
        (self.root / "multi.ex").write_text("def foo, do: 1\ndef bar, do: 2\ndef foo, do: 3\n")
        results = _grep("foo", self.root)
        self.assertEqual(len(results), 2)

    def test_determinism(self) -> None:
        """Same inputs must produce identical results across calls."""
        (self.root / "a.ex").write_text("def foo, do: 1\n")
        (self.root / "b.ex").write_text("def foo, do: 2\n")
        r1 = _grep("foo", self.root)
        r2 = _grep("foo", self.root)
        self.assertEqual(r1, r2)

    def test_dot_in_module_name_matches(self) -> None:
        """Dots in patterns like 'LLMChain.add_message' work as expected."""
        (self.root / "chain.ex").write_text("LLMChain.add_message(chain, msg)\n")
        results = _grep("LLMChain.add_message", self.root)
        self.assertEqual(len(results), 1)

    def test_output_format_has_filepath_lineno_content(self) -> None:
        (self.root / "fmt.ex").write_text("line1\ntarget_line\nline3\n")
        results = _grep("target_line", self.root)
        self.assertEqual(len(results), 1)
        parts = results[0].split(":")
        # Should have at least filepath:lineno:content
        self.assertTrue(len(parts) >= 3)
        self.assertEqual(parts[-2], "2")  # line number
        self.assertIn("target_line", parts[-1])


if __name__ == "__main__":
    unittest.main()
