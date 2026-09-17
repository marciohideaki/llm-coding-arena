"""Tests for cross-platform _kill_stale() in runner.py."""
from __future__ import annotations

import subprocess
import sys
import unittest
from unittest.mock import patch

from benchmark.runner import _kill_stale


class TestKillStale(unittest.TestCase):
    @patch("benchmark.runner.subprocess.run")
    @patch("benchmark.runner.sys")
    def test_unix_uses_pkill(self, mock_sys: unittest.mock.MagicMock, mock_run: unittest.mock.MagicMock) -> None:
        mock_sys.platform = "linux"
        _kill_stale(("opencode",))
        mock_run.assert_called_once()
        cmd = mock_run.call_args[0][0]
        self.assertEqual(cmd[0], "pkill")
        self.assertIn("opencode", cmd)

    @patch("benchmark.runner.subprocess.run")
    @patch("benchmark.runner.sys")
    def test_windows_uses_taskkill(self, mock_sys: unittest.mock.MagicMock, mock_run: unittest.mock.MagicMock) -> None:
        mock_sys.platform = "win32"
        _kill_stale(("opencode",))
        mock_run.assert_called_once()
        cmd = mock_run.call_args[0][0]
        self.assertEqual(cmd[0], "taskkill")
        self.assertIn("opencode.exe", cmd)

    @patch("benchmark.runner.subprocess.run")
    @patch("benchmark.runner.sys")
    def test_windows_deduplicates_images(self, mock_sys: unittest.mock.MagicMock, mock_run: unittest.mock.MagicMock) -> None:
        """Multiple proc_names mapping to the same image should only call taskkill once."""
        mock_sys.platform = "win32"
        _kill_stale(("opencode", "opencode"))
        self.assertEqual(mock_run.call_count, 1)

    @patch("benchmark.runner.subprocess.run")
    @patch("benchmark.runner.sys")
    def test_windows_unknown_name_skipped(self, mock_sys: unittest.mock.MagicMock, mock_run: unittest.mock.MagicMock) -> None:
        mock_sys.platform = "win32"
        _kill_stale(("unknown_process",))
        mock_run.assert_not_called()

    @patch("benchmark.runner.subprocess.run", side_effect=FileNotFoundError)
    @patch("benchmark.runner.sys")
    def test_file_not_found_silenced_unix(self, mock_sys: unittest.mock.MagicMock, mock_run: unittest.mock.MagicMock) -> None:
        mock_sys.platform = "linux"
        _kill_stale(("opencode",))  # Should not raise

    @patch("benchmark.runner.subprocess.run", side_effect=FileNotFoundError)
    @patch("benchmark.runner.sys")
    def test_file_not_found_silenced_windows(self, mock_sys: unittest.mock.MagicMock, mock_run: unittest.mock.MagicMock) -> None:
        mock_sys.platform = "win32"
        _kill_stale(("opencode",))  # Should not raise

    @patch("benchmark.runner.subprocess.run", side_effect=subprocess.TimeoutExpired(cmd="x", timeout=5))
    @patch("benchmark.runner.sys")
    def test_timeout_silenced(self, mock_sys: unittest.mock.MagicMock, mock_run: unittest.mock.MagicMock) -> None:
        mock_sys.platform = "linux"
        _kill_stale(("opencode",))  # Should not raise


if __name__ == "__main__":
    unittest.main()
