#!/usr/bin/env python3
"""run_benchmark.py — drive the harness over selected models.

Usage:
    python scripts/run_benchmark.py --model deepseek_v4_flash
    python scripts/run_benchmark.py --model claude_opus_4_7 --model kimi_k2_6
    python scripts/run_benchmark.py --report-only
"""

from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "scripts"))

from benchmark.config import BenchmarkConfig  # noqa: E402
from benchmark.report import build_report, load_results  # noqa: E402
from benchmark.runner import run_model  # noqa: E402


def parse_args(argv: list[str]) -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Run the LLM coding arena benchmark")
    p.add_argument("--model", action="append", default=[], help="model slug (repeatable)")
    p.add_argument("--max-runs", type=int, default=None, help="cap selected models")
    p.add_argument("--force", action="store_true", help="re-run even if result.json exists")
    p.add_argument("--include-skipped", action="store_true", help="include models marked skip_by_default")
    p.add_argument("--timeout-minutes", type=int, default=90, help="per-phase timeout in minutes")
    p.add_argument("--results-dir", default="results", help="results directory")
    p.add_argument("--models-config", default="config/models.json", help="path to models.json")
    p.add_argument("--prompt", default="prompts/benchmark_prompt.txt", help="phase 1 prompt")
    p.add_argument("--followup-prompt", default="prompts/benchmark_followup_prompt.txt", help="phase 2 prompt")
    p.add_argument("--opencode-config", default=None, help="absolute path to opencode config (required for opencode runner)")
    p.add_argument("--report-only", action="store_true", help="rebuild docs/report.md without running models")
    p.add_argument("--report-out", default="docs/report.md")
    return p.parse_args(argv)


def _find_opencode_config() -> str | None:
    """Auto-detect opencode config in standard locations."""
    candidates = []
    home = Path.home()
    candidates.append(home / ".config" / "opencode" / "opencode.json")
    # XDG_CONFIG_HOME override
    xdg = os.environ.get("XDG_CONFIG_HOME")
    if xdg:
        candidates.append(Path(xdg) / "opencode" / "opencode.json")
    # APPDATA on Windows
    appdata = os.environ.get("APPDATA")
    if appdata:
        candidates.append(Path(appdata) / "opencode" / "opencode.json")
    for p in candidates:
        if p.exists():
            return str(p.resolve())
    return None


def main(argv: list[str]) -> int:
    args = parse_args(argv)
    repo_root = Path(__file__).resolve().parent.parent
    results_dir = repo_root / args.results_dir
    results_dir.mkdir(parents=True, exist_ok=True)

    if args.report_only:
        results = load_results(results_dir)
        out = repo_root / args.report_out
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(build_report(results), encoding="utf-8")
        print(f"[report] wrote {out}")
        return 0

    cfg_path = repo_root / args.models_config
    if not cfg_path.exists():
        print(f"models config not found at {cfg_path}", file=sys.stderr)
        return 2
    cfg = BenchmarkConfig.load(cfg_path)
    selected = cfg.select(args.model or None, include_skipped=args.include_skipped)
    if args.max_runs:
        selected = selected[: args.max_runs]
    if not selected:
        print("no models selected", file=sys.stderr)
        return 2

    prompt_path = repo_root / args.prompt
    followup_path = repo_root / args.followup_prompt if args.followup_prompt else None

    for entry in selected:
        slug_dir = results_dir / entry.slug
        project_dir = slug_dir / "project"
        rj = slug_dir / "result.json"
        if rj.exists() and not args.force:
            print(f"[skip] {entry.slug}: result.json exists (use --force to re-run)")
            continue

        print(f"[run] {entry.slug} ({entry.runner_type}, {entry.id})")
        slug_dir.mkdir(parents=True, exist_ok=True)
        env = dict(os.environ)
        for k, v in entry.env_overrides.items():
            if k.startswith("UNSET:"):
                env.pop(k.removeprefix("UNSET:"), None)
            elif v.startswith("$"):
                resolved = os.environ.get(v[1:], "")
                env[k] = resolved
            else:
                env[k] = v

        runner_kwargs = {}
        if entry.runner_type == "opencode":
            oc_config = args.opencode_config or _find_opencode_config()
            if not oc_config:
                print(
                    f"[error] {entry.slug}: opencode config not found. "
                    f"Pass --opencode-config or create ~/.config/opencode/opencode.json",
                    file=sys.stderr,
                )
                continue
            runner_kwargs["opencode_config"] = oc_config
            runner_kwargs["model_id"] = entry.id
        elif entry.runner_type == "codex":
            runner_kwargs["reasoning"] = entry.codex_reasoning_effort or "high"
        elif entry.runner_type == "claude":
            runner_kwargs["model"] = entry.id

        followup = followup_path if entry.enable_followup and followup_path and followup_path.exists() else None
        try:
            result = run_model(
                slug=entry.slug,
                label=entry.label,
                runner_type=entry.runner_type,
                project_dir=project_dir,
                prompt_path=prompt_path,
                followup_prompt_path=followup,
                timeout_seconds=args.timeout_minutes * 60,
                env=env,
                runner_kwargs=runner_kwargs,
            )
            print(
                f"  status={result.status} elapsed={result.elapsed_seconds:.1f}s "
                f"cost=${result.total_cost_usd:.4f} files={sum(p.file_count_after for p in result.phases[-1:])}"
            )
        except Exception as e:
            print(f"  failed: {e}", file=sys.stderr)

    # Always rebuild report at the end
    results = load_results(results_dir)
    out = repo_root / args.report_out
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(build_report(results), encoding="utf-8")
    print(f"[report] wrote {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
