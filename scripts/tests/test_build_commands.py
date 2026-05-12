"""Tests for command builder functions in runner.py."""
from __future__ import annotations

import unittest
from pathlib import Path
from unittest.mock import patch

from benchmark.runner import build_claude_command, build_codex_command, build_opencode_command


class TestBuildOpencodeCommand(unittest.TestCase):
    @patch("shutil.which", return_value="/usr/bin/opencode")
    def test_returns_list_with_opencode(self, _: unittest.mock.MagicMock) -> None:
        cmd = build_opencode_command(Path("/p.txt"), Path("/proj"), Path("/cfg.json"))
        self.assertIsInstance(cmd, list)
        self.assertEqual(cmd[0], "opencode")
        self.assertIn("run", cmd)

    @patch("shutil.which", return_value=None)
    def test_missing_opencode_raises(self, _: unittest.mock.MagicMock) -> None:
        with self.assertRaises(RuntimeError):
            build_opencode_command(Path("/p.txt"), Path("/proj"), Path("/cfg.json"))

    @patch("shutil.which", return_value="/usr/bin/opencode")
    def test_contains_prompt_and_cwd(self, _: unittest.mock.MagicMock) -> None:
        cmd = build_opencode_command(Path("/prompt.txt"), Path("/project"), Path("/cfg.json"))
        cmd_str = " ".join(cmd)
        self.assertIn("--prompt-file=", cmd_str)
        self.assertIn("--cwd=", cmd_str)


class TestBuildCodexCommand(unittest.TestCase):
    @patch("shutil.which", return_value="/usr/bin/codex")
    @patch("benchmark.runner.sys")
    def test_unix_wraps_in_bash(self, mock_sys: unittest.mock.MagicMock, _: unittest.mock.MagicMock) -> None:
        mock_sys.platform = "linux"
        cmd = build_codex_command(Path("/tmp/prompt.txt"), Path("/tmp/project"))
        self.assertEqual(cmd[0], "bash")
        self.assertEqual(cmd[1], "-lc")

    @patch("shutil.which", return_value="C:\\bin\\codex.exe")
    @patch("benchmark.runner.sys")
    def test_windows_calls_codex_directly(self, mock_sys: unittest.mock.MagicMock, _: unittest.mock.MagicMock) -> None:
        mock_sys.platform = "win32"
        cmd = build_codex_command(Path("C:/tmp/prompt.txt"), Path("C:/tmp/project"))
        self.assertEqual(cmd[0], "codex")
        self.assertNotIn("bash", cmd)

    @patch("shutil.which", return_value=None)
    def test_missing_codex_raises(self, _: unittest.mock.MagicMock) -> None:
        with self.assertRaises(RuntimeError):
            build_codex_command(Path("/tmp/p.txt"), Path("/tmp/proj"))

    @patch("shutil.which", return_value="codex")
    @patch("benchmark.runner.sys")
    def test_reasoning_effort_passed(self, mock_sys: unittest.mock.MagicMock, _: unittest.mock.MagicMock) -> None:
        mock_sys.platform = "win32"
        cmd = build_codex_command(Path("/p.txt"), Path("/proj"), reasoning="low")
        cmd_str = " ".join(cmd)
        self.assertIn("model_reasoning_effort=low", cmd_str)


class TestBuildClaudeCommand(unittest.TestCase):
    @patch("shutil.which", return_value="/usr/bin/claude")
    def test_returns_list_with_claude(self, _: unittest.mock.MagicMock) -> None:
        cmd = build_claude_command("prompt text", "claude-opus-4-7")
        self.assertEqual(cmd[0], "claude")
        self.assertIn("--model", cmd)
        self.assertIn("claude-opus-4-7", cmd)

    @patch("shutil.which", return_value=None)
    def test_missing_claude_raises(self, _: unittest.mock.MagicMock) -> None:
        with self.assertRaises(RuntimeError):
            build_claude_command("prompt", "model")

    @patch("shutil.which", return_value="/usr/bin/claude")
    def test_prompt_text_in_command(self, _: unittest.mock.MagicMock) -> None:
        cmd = build_claude_command("my special prompt", "model-id")
        self.assertIn("my special prompt", cmd)

    @patch("shutil.which", return_value="/usr/bin/claude")
    def test_dangerously_skip_permissions(self, _: unittest.mock.MagicMock) -> None:
        cmd = build_claude_command("p", "m")
        self.assertIn("--dangerously-skip-permissions", cmd)


if __name__ == "__main__":
    unittest.main()
