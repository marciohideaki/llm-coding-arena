"""Tests for runner.py — data structures and usage parsing."""
from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path

from benchmark.runner import PhaseResult, RunResult, _accumulate_usage_from_ndjson


class TestPhaseResult(unittest.TestCase):
    def test_defaults(self) -> None:
        p = PhaseResult(name="phase1")
        self.assertEqual(p.status, "not_run")
        self.assertEqual(p.elapsed_seconds, 0.0)
        self.assertIsNone(p.exit_code)
        self.assertFalse(p.stalled)

    def test_custom_values(self) -> None:
        p = PhaseResult(name="phase2", status="completed", elapsed_seconds=42.5, exit_code=0)
        self.assertEqual(p.status, "completed")
        self.assertEqual(p.elapsed_seconds, 42.5)


class TestRunResult(unittest.TestCase):
    def test_defaults(self) -> None:
        r = RunResult(slug="test", label="Test", runner_type="opencode")
        self.assertEqual(r.status, "not_run")
        self.assertEqual(r.total_cost_usd, 0.0)
        self.assertEqual(r.phases, [])

    def test_to_dict_serializes_phases(self) -> None:
        r = RunResult(slug="test", label="Test", runner_type="opencode")
        r.phases.append(PhaseResult(name="p1", status="completed"))
        r.phases.append(PhaseResult(name="p2", status="failed"))
        d = r.to_dict()
        self.assertIsInstance(d["phases"], list)
        self.assertEqual(len(d["phases"]), 2)
        self.assertIsInstance(d["phases"][0], dict)
        self.assertEqual(d["phases"][0]["name"], "p1")
        self.assertEqual(d["phases"][1]["status"], "failed")

    def test_to_dict_is_json_serializable(self) -> None:
        r = RunResult(slug="s", label="L", runner_type="claude")
        r.phases.append(PhaseResult(name="p1"))
        serialized = json.dumps(r.to_dict())
        self.assertIn('"slug": "s"', serialized)


class TestAccumulateUsageFromNdjson(unittest.TestCase):
    def _write_ndjson(self, events: list[dict]) -> Path:
        f = tempfile.NamedTemporaryFile(mode="w", suffix=".ndjson", delete=False)
        for ev in events:
            f.write(json.dumps(ev) + "\n")
        f.close()
        return Path(f.name)

    def test_empty_file(self) -> None:
        path = self._write_ndjson([])
        mu, cost, usage, turns, tools = _accumulate_usage_from_ndjson(path)
        self.assertEqual(cost, 0.0)
        self.assertEqual(turns, 0)
        path.unlink()

    def test_missing_file(self) -> None:
        mu, cost, usage, turns, tools = _accumulate_usage_from_ndjson(Path("/nonexistent.ndjson"))
        self.assertEqual(cost, 0.0)

    def test_claude_result_event(self) -> None:
        events = [
            {
                "type": "result",
                "total_cost_usd": 0.15,
                "usage": {"input_tokens": 1000, "output_tokens": 500},
                "num_turns": 3,
            }
        ]
        path = self._write_ndjson(events)
        mu, cost, usage, turns, tools = _accumulate_usage_from_ndjson(path)
        self.assertAlmostEqual(cost, 0.15)
        self.assertEqual(turns, 3)
        self.assertEqual(usage["input_tokens"], 1000)
        self.assertEqual(usage["output_tokens"], 500)
        path.unlink()

    def test_opencode_assistant_events(self) -> None:
        events = [
            {
                "type": "assistant",
                "model": "test-model",
                "usage": {"input_tokens": 100, "output_tokens": 50},
                "cost": 0.01,
            },
            {
                "type": "assistant",
                "model": "test-model",
                "usage": {"input_tokens": 200, "output_tokens": 100},
                "cost": 0.02,
            },
        ]
        path = self._write_ndjson(events)
        mu, cost, usage, turns, tools = _accumulate_usage_from_ndjson(path)
        self.assertAlmostEqual(cost, 0.03)
        self.assertEqual(turns, 2)
        self.assertEqual(mu["test-model"]["inputTokens"], 300)
        self.assertEqual(mu["test-model"]["outputTokens"], 150)
        path.unlink()

    def test_tool_use_events(self) -> None:
        events = [
            {"type": "tool_use", "name": "write_file"},
            {"type": "tool_use", "name": "write_file"},
            {"type": "tool_use", "name": "read_file"},
        ]
        path = self._write_ndjson(events)
        mu, cost, usage, turns, tools = _accumulate_usage_from_ndjson(path)
        self.assertEqual(tools["write_file"], 2)
        self.assertEqual(tools["read_file"], 1)
        path.unlink()

    def test_non_json_lines_skipped(self) -> None:
        f = tempfile.NamedTemporaryFile(mode="w", suffix=".ndjson", delete=False)
        f.write("not json\n")
        f.write("  \n")
        f.write(json.dumps({"type": "result", "total_cost_usd": 0.05, "usage": {}}) + "\n")
        f.close()
        path = Path(f.name)
        mu, cost, usage, turns, tools = _accumulate_usage_from_ndjson(path)
        self.assertAlmostEqual(cost, 0.05)
        path.unlink()


if __name__ == "__main__":
    unittest.main()
