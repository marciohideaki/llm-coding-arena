"""Tests for auditor.py — JSON parsing, deterministic checks, and score capping."""
from __future__ import annotations

import json
import shutil
import tempfile
import unittest
from pathlib import Path

from benchmark.auditor import (
    AuditConfig,
    cap_library_api_correctness,
    collect_key_files,
    deterministic_checks,
    parse_judge_json,
    project_tree,
    verify_api_claims,
)


class TestParseJudgeJson(unittest.TestCase):
    def test_plain_json(self) -> None:
        result = parse_judge_json('{"scores": {}, "total": 42}')
        self.assertEqual(result["total"], 42)

    def test_fenced_json(self) -> None:
        raw = '```json\n{"scores": {}, "total": 42}\n```'
        result = parse_judge_json(raw)
        self.assertEqual(result["total"], 42)

    def test_fenced_no_lang(self) -> None:
        raw = '```\n{"scores": {}, "total": 99}\n```'
        result = parse_judge_json(raw)
        self.assertEqual(result["total"], 99)

    def test_invalid_json_raises(self) -> None:
        with self.assertRaises(json.JSONDecodeError):
            parse_judge_json("not json at all")

    def test_whitespace_tolerance(self) -> None:
        result = parse_judge_json('  \n  {"key": "val"}  \n  ')
        self.assertEqual(result["key"], "val")


def _make_audit_config(**overrides: object) -> AuditConfig:
    defaults = dict(
        schema_version="1",
        default_judge="test",
        judge_models={},
        rubric_weights={},
        tier_thresholds={},
        lib_source_path="",
        canonical_symbols=[],
        hallucination_symbols=[],
        deterministic_checks={
            "mix_exs_must_contain": [":phoenix", ":langchain"],
            "dockerfile_must_contain": ["MIX_ENV=prod"],
            "compose_must_contain": ["4000"],
            "test_dir_min_files": 1,
        },
        budget={},
    )
    defaults.update(overrides)
    return AuditConfig(**defaults)  # type: ignore[arg-type]


class TestDeterministicChecks(unittest.TestCase):
    def setUp(self) -> None:
        self.tmpdir = tempfile.mkdtemp()
        self.project = Path(self.tmpdir)
        self.cfg = _make_audit_config()

    def tearDown(self) -> None:
        shutil.rmtree(self.tmpdir, ignore_errors=True)

    def test_missing_mix_exs(self) -> None:
        result = deterministic_checks(self.project, self.cfg)
        self.assertFalse(result["mix_exs_present"])
        self.assertEqual(result["mix_exs_missing_deps"], [":phoenix", ":langchain"])

    def test_present_mix_exs_with_all_deps(self) -> None:
        (self.project / "mix.exs").write_text(
            'defp deps do [{:phoenix, "~> 1.7"}, {:langchain, "~> 0.3"}] end'
        )
        result = deterministic_checks(self.project, self.cfg)
        self.assertTrue(result["mix_exs_present"])
        self.assertEqual(result["mix_exs_missing_deps"], [])

    def test_missing_deps_detected(self) -> None:
        (self.project / "mix.exs").write_text('defp deps do [{:phoenix, "~> 1.7"}] end')
        result = deterministic_checks(self.project, self.cfg)
        self.assertEqual(result["mix_exs_missing_deps"], [":langchain"])

    def test_dockerfile_present(self) -> None:
        (self.project / "Dockerfile").write_text("FROM elixir:1.17\nENV MIX_ENV=prod\n")
        result = deterministic_checks(self.project, self.cfg)
        self.assertTrue(result["dockerfile_present"])
        self.assertEqual(result["dockerfile_missing_strings"], [])

    def test_dockerfile_missing(self) -> None:
        result = deterministic_checks(self.project, self.cfg)
        self.assertFalse(result["dockerfile_present"])

    def test_compose_detected(self) -> None:
        (self.project / "docker-compose.yml").write_text("services:\n  app:\n    ports:\n      - 4000:4000\n")
        result = deterministic_checks(self.project, self.cfg)
        self.assertTrue(result["compose_present"])
        self.assertEqual(result["compose_filename"], "docker-compose.yml")

    def test_compose_yaml_variant(self) -> None:
        (self.project / "compose.yaml").write_text("services:\n  app:\n    ports:\n      - 4000:4000\n")
        result = deterministic_checks(self.project, self.cfg)
        self.assertTrue(result["compose_present"])
        self.assertEqual(result["compose_filename"], "compose.yaml")

    def test_test_file_count(self) -> None:
        test_dir = self.project / "test"
        test_dir.mkdir()
        (test_dir / "foo_test.exs").write_text("test")
        (test_dir / "bar_test.exs").write_text("test")
        result = deterministic_checks(self.project, self.cfg)
        self.assertEqual(result["test_file_count"], 2)
        self.assertTrue(result["test_min_met"])

    def test_no_test_dir(self) -> None:
        result = deterministic_checks(self.project, self.cfg)
        self.assertEqual(result["test_file_count"], 0)
        self.assertFalse(result["test_min_met"])


class TestCapLibraryApiCorrectness(unittest.TestCase):
    def test_no_discrepancies_no_cap(self) -> None:
        parsed = {
            "scores": {"library_api_correctness": {"value": 15, "reasons": []}},
            "total": 80,
            "tier": "A",
        }
        new, capped = cap_library_api_correctness(parsed, [])
        self.assertFalse(capped)
        self.assertEqual(new["scores"]["library_api_correctness"]["value"], 15)

    def test_discrepancies_cap_to_5(self) -> None:
        parsed = {
            "scores": {"library_api_correctness": {"value": 18, "reasons": []}},
            "total": 80,
            "tier": "A",
        }
        discs = [{"symbol": "Foo.bar", "verifier_finding": "not found"}]
        new, capped = cap_library_api_correctness(parsed, discs)
        self.assertTrue(capped)
        self.assertEqual(new["scores"]["library_api_correctness"]["value"], 5)

    def test_already_low_not_capped(self) -> None:
        parsed = {
            "scores": {"library_api_correctness": {"value": 3, "reasons": []}},
            "total": 50,
            "tier": "C",
        }
        discs = [{"symbol": "X"}]
        new, capped = cap_library_api_correctness(parsed, discs)
        self.assertFalse(capped)
        self.assertEqual(new["scores"]["library_api_correctness"]["value"], 3)

    def test_total_recomputed_after_cap(self) -> None:
        parsed = {
            "scores": {
                "library_api_correctness": {"value": 20, "reasons": []},
                "test_quality": {"value": 10, "reasons": []},
            },
            "total": 30,
            "tier": "D",
        }
        discs = [{"symbol": "Bad.api"}]
        new, capped = cap_library_api_correctness(parsed, discs)
        self.assertTrue(capped)
        self.assertEqual(new["total"], 15)  # 5 + 10

    def test_does_not_mutate_original(self) -> None:
        parsed = {
            "scores": {"library_api_correctness": {"value": 20, "reasons": []}},
            "total": 80,
        }
        discs = [{"symbol": "X"}]
        cap_library_api_correctness(parsed, discs)
        self.assertEqual(parsed["scores"]["library_api_correctness"]["value"], 20)


class TestProjectTree(unittest.TestCase):
    def setUp(self) -> None:
        self.tmpdir = tempfile.mkdtemp()
        self.project = Path(self.tmpdir)

    def tearDown(self) -> None:
        shutil.rmtree(self.tmpdir, ignore_errors=True)

    def test_lists_files(self) -> None:
        (self.project / "mix.exs").write_text("x")
        (self.project / "lib").mkdir()
        (self.project / "lib" / "app.ex").write_text("y")
        tree = project_tree(self.project)
        self.assertIn("mix.exs", tree)
        self.assertTrue(any("app.ex" in p for p in tree))

    def test_skips_build_dir(self) -> None:
        (self.project / "_build").mkdir()
        (self.project / "_build" / "compiled.beam").write_text("x")
        (self.project / "real.ex").write_text("y")
        tree = project_tree(self.project)
        self.assertFalse(any("_build" in p for p in tree))

    def test_max_entries_respected(self) -> None:
        for i in range(20):
            (self.project / f"file{i}.ex").write_text("x")
        tree = project_tree(self.project, max_entries=5)
        self.assertEqual(len(tree), 5)


class TestCollectKeyFiles(unittest.TestCase):
    def setUp(self) -> None:
        self.tmpdir = tempfile.mkdtemp()
        self.project = Path(self.tmpdir)

    def tearDown(self) -> None:
        shutil.rmtree(self.tmpdir, ignore_errors=True)

    def test_collects_mix_exs(self) -> None:
        (self.project / "mix.exs").write_text("defp deps do [] end")
        files = collect_key_files(self.project)
        paths = [rel for rel, _ in files]
        self.assertIn("mix.exs", paths)

    def test_empty_project(self) -> None:
        files = collect_key_files(self.project)
        self.assertEqual(files, [])


class TestVerifyApiClaims(unittest.TestCase):
    def setUp(self) -> None:
        self.tmpdir = tempfile.mkdtemp()
        self.project = Path(self.tmpdir) / "project"
        self.lib_source = Path(self.tmpdir) / "lib_source"
        self.project.mkdir()
        self.lib_source.mkdir()

    def tearDown(self) -> None:
        shutil.rmtree(self.tmpdir, ignore_errors=True)

    def test_no_claims_no_discrepancies(self) -> None:
        discs = verify_api_claims([], self.project, self.lib_source)
        self.assertEqual(discs, [])

    def test_exists_and_used_not_in_lib_source(self) -> None:
        (self.project / "app.ex").write_text("Fake.API.call()\n")
        claims = [{"symbol": "Fake.API.call", "claim": "exists_and_used"}]
        discs = verify_api_claims(claims, self.project, self.lib_source)
        self.assertEqual(len(discs), 1)
        self.assertIn("not found in lib_source", discs[0]["verifier_finding"])

    def test_exists_and_used_in_both(self) -> None:
        (self.project / "app.ex").write_text("LLMChain.run(chain)\n")
        (self.lib_source / "chain.ex").write_text("def run(chain), do: :ok\n")
        claims = [{"symbol": "LangChain.Chains.LLMChain.run", "claim": "exists_and_used"}]
        discs = verify_api_claims(claims, self.project, self.lib_source)
        self.assertEqual(discs, [])


if __name__ == "__main__":
    unittest.main()
