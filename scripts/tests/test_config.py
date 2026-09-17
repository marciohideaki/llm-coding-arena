"""Tests for config.py — model registry and selection."""
from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

from benchmark.config import BenchmarkConfig, ModelEntry


class TestModelEntry(unittest.TestCase):
    def test_from_dict_minimal(self) -> None:
        m = ModelEntry.from_dict({"slug": "test", "id": "test/model", "provider": "openrouter"})
        self.assertEqual(m.slug, "test")
        self.assertEqual(m.label, "test")  # defaults to slug
        self.assertEqual(m.runner_type, "opencode")
        self.assertFalse(m.skip_by_default)
        self.assertTrue(m.enable_followup)
        self.assertEqual(m.env_overrides, {})

    def test_from_dict_full(self) -> None:
        m = ModelEntry.from_dict({
            "slug": "gpt5",
            "id": "gpt-5",
            "label": "GPT 5",
            "provider": "openai",
            "runner_type": "codex",
            "skip_by_default": True,
            "enable_followup": False,
            "codex_reasoning_effort": "high",
            "env_overrides": {"KEY": "val"},
            "selection_reason": "test",
        })
        self.assertEqual(m.slug, "gpt5")
        self.assertEqual(m.label, "GPT 5")
        self.assertEqual(m.runner_type, "codex")
        self.assertTrue(m.skip_by_default)
        self.assertFalse(m.enable_followup)
        self.assertEqual(m.codex_reasoning_effort, "high")
        self.assertEqual(m.env_overrides, {"KEY": "val"})

    def test_ollama_default_no_followup(self) -> None:
        m = ModelEntry.from_dict({"slug": "local", "id": "llama3", "provider": "ollama"})
        self.assertFalse(m.enable_followup)


class TestBenchmarkConfig(unittest.TestCase):
    def _write_config(self, data: dict) -> Path:
        f = tempfile.NamedTemporaryFile(mode="w", suffix=".json", delete=False)
        json.dump(data, f)
        f.close()
        return Path(f.name)

    def test_load(self) -> None:
        path = self._write_config({
            "runner": {"command": "opencode", "args": ["run"]},
            "models": [
                {"slug": "m1", "id": "id1", "provider": "or"},
            ],
        })
        cfg = BenchmarkConfig.load(path)
        self.assertEqual(len(cfg.models), 1)
        self.assertEqual(cfg.models[0].slug, "m1")
        path.unlink()

    def test_select_all(self) -> None:
        path = self._write_config({
            "runner": {"command": "opencode"},
            "models": [
                {"slug": "a", "id": "a", "provider": "or"},
                {"slug": "b", "id": "b", "provider": "or", "skip_by_default": True},
            ],
        })
        cfg = BenchmarkConfig.load(path)
        self.assertEqual(len(cfg.select()), 1)  # b is skipped
        self.assertEqual(cfg.select()[0].slug, "a")
        path.unlink()

    def test_select_include_skipped(self) -> None:
        path = self._write_config({
            "runner": {"command": "opencode"},
            "models": [
                {"slug": "a", "id": "a", "provider": "or"},
                {"slug": "b", "id": "b", "provider": "or", "skip_by_default": True},
            ],
        })
        cfg = BenchmarkConfig.load(path)
        self.assertEqual(len(cfg.select(include_skipped=True)), 2)
        path.unlink()

    def test_select_by_slug(self) -> None:
        path = self._write_config({
            "runner": {"command": "opencode"},
            "models": [
                {"slug": "a", "id": "a", "provider": "or"},
                {"slug": "b", "id": "b", "provider": "or"},
                {"slug": "c", "id": "c", "provider": "or"},
            ],
        })
        cfg = BenchmarkConfig.load(path)
        selected = cfg.select(["b", "c"])
        self.assertEqual(len(selected), 2)
        self.assertEqual({m.slug for m in selected}, {"b", "c"})
        path.unlink()

    def test_runner_command_default(self) -> None:
        path = self._write_config({
            "runner": {"command": "opencode", "args": ["run", "--format", "json"]},
            "models": [],
        })
        cfg = BenchmarkConfig.load(path)
        self.assertEqual(cfg.runner_command_default, ["opencode", "run", "--format", "json"])
        path.unlink()


if __name__ == "__main__":
    unittest.main()
