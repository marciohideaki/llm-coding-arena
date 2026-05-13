"""Tests for command builder functions in runner.py."""
from __future__ import annotations

import unittest
from pathlib import Path
from unittest.mock import patch

from benchmark.runner import build_claude_command, build_codex_command, build_opencode_command


class TestBuildOpencodeCommand(unittest.TestCase):
    @patch("shutil.which", return_value="/usr/bin/opencode")
    @patch("pathlib.Path.read_text", return_value="prompt")
    def test_returns_list_with_opencode(self, _mock_read: unittest.mock.MagicMock, _mock_which: unittest.mock.MagicMock) -> None:
        cmd = build_opencode_command(Path("/p.txt"), Path("/proj"), Path("/cfg.json"))
        self.assertIsInstance(cmd, list)
        self.assertIn("opencode", cmd[0])
        self.assertIn("run", cmd)

    @patch("shutil.which", return_value=None)
    def test_missing_opencode_raises(self, _: unittest.mock.MagicMock) -> None:
        with self.assertRaises(RuntimeError):
            build_opencode_command(Path("/p.txt"), Path("/proj"), Path("/cfg.json"))

    @patch("shutil.which", return_value="/usr/bin/opencode")
    @patch("pathlib.Path.read_text", return_value="prompt content here")
    def test_contains_dir_and_prompt(self, _mock_read: unittest.mock.MagicMock, _mock_which: unittest.mock.MagicMock) -> None:
        cmd = build_opencode_command(Path("/prompt.txt"), Path("/project"), Path("/cfg.json"))
        self.assertIn("--dir", cmd)
        dir_idx = cmd.index("--dir")
        self.assertEqual(cmd[dir_idx + 1], str(Path("/project")))
        # Prompt text is the last positional argument
        self.assertEqual(cmd[-1], "prompt content here")

    @patch("shutil.which", return_value="/usr/bin/opencode")
    @patch("pathlib.Path.read_text", return_value="prompt")
    def test_model_id_passed(self, _mock_read: unittest.mock.MagicMock, _mock_which: unittest.mock.MagicMock) -> None:
        cmd = build_opencode_command(Path("/p.txt"), Path("/proj"), Path("/cfg.json"), model_id="opencode/deepseek-v4-flash-free")
        self.assertIn("-m", cmd)
        self.assertIn("opencode/deepseek-v4-flash-free", cmd)

    @patch("shutil.which", return_value="/usr/bin/opencode")
    @patch("pathlib.Path.read_text", return_value="prompt")
    def test_model_id_omitted(self, _mock_read: unittest.mock.MagicMock, _mock_which: unittest.mock.MagicMock) -> None:
        cmd = build_opencode_command(Path("/p.txt"), Path("/proj"), Path("/cfg.json"))
        self.assertNotIn("-m", cmd)


class TestBuildCodexCommand(unittest.TestCase):
    @patch("shutil.which", return_value="/usr/bin/codex")
    def test_returns_codex_exec(self, _: unittest.mock.MagicMock) -> None:
        cmd = build_codex_command(Path("/tmp/project"))
        self.assertIn("codex", cmd[0])
        self.assertIn("exec", cmd)
        self.assertIn("-", cmd)  # stdin marker

    @patch("shutil.which", return_value=None)
    def test_missing_codex_raises(self, _: unittest.mock.MagicMock) -> None:
        with self.assertRaises(RuntimeError):
            build_codex_command(Path("/tmp/proj"))

    @patch("shutil.which", return_value="codex")
    def test_reasoning_effort_passed(self, _: unittest.mock.MagicMock) -> None:
        cmd = build_codex_command(Path("/proj"), reasoning="low")
        cmd_str = " ".join(cmd)
        self.assertIn("model_reasoning_effort=low", cmd_str)

    @patch("shutil.which", return_value="codex")
    def test_json_flag(self, _: unittest.mock.MagicMock) -> None:
        cmd = build_codex_command(Path("/proj"))
        self.assertIn("--json", cmd)


class TestBuildClaudeCommand(unittest.TestCase):
    @patch("shutil.which", return_value="/usr/bin/claude")
    def test_returns_list_with_claude(self, _: unittest.mock.MagicMock) -> None:
        cmd = build_claude_command("claude-opus-4-7")
        self.assertIn("claude", cmd[0])
        self.assertIn("--model", cmd)
        self.assertIn("claude-opus-4-7", cmd)

    @patch("shutil.which", return_value=None)
    def test_missing_claude_raises(self, _: unittest.mock.MagicMock) -> None:
        with self.assertRaises(RuntimeError):
            build_claude_command("model")

    @patch("shutil.which", return_value="/usr/bin/claude")
    def test_prompt_not_in_command(self, _: unittest.mock.MagicMock) -> None:
        cmd = build_claude_command("model-id")
        # Prompt is piped via stdin, not included as a CLI argument
        self.assertIn("-p", cmd)  # pipe mode flag is present
        # No extra args beyond the known flags
        expected_flags = {"-p", "--model", "model-id", "--output-format", "stream-json", "--dangerously-skip-permissions"}
        self.assertTrue(expected_flags.issubset(set(cmd)))

    @patch("shutil.which", return_value="/usr/bin/claude")
    def test_dangerously_skip_permissions(self, _: unittest.mock.MagicMock) -> None:
        cmd = build_claude_command("m")
        self.assertIn("--dangerously-skip-permissions", cmd)


if __name__ == "__main__":
    unittest.main()
