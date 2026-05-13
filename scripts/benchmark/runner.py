"""Runner — spawn an opencode / codex / claude session and capture metrics.

Supported runners:
    - opencode run --agent build --format json (default)
    - codex exec  (via `runner_type: "codex"` in models.json)
    - claude -p   (via claude_code_models.json)

The runner is intentionally minimal: it spawns the subprocess, streams its stdout
line-by-line, parses JSON events when present, and writes a normalized result.json.
The auditor (scripts/benchmark/auditor.py) is the sophisticated half of this repo;
the runner is just the harness that produces the artifacts the auditor reads.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from .util import (
    count_files,
    monotonic_seconds,
    save_json,
    text_sha256,
    utc_now_iso,
)


@dataclass
class PhaseResult:
    name: str
    status: str = "not_run"  # completed | completed_with_errors | failed | timeout
    elapsed_seconds: float = 0.0
    started_at: str = ""
    ended_at: str = ""
    exit_code: int | None = None
    stalled: bool = False
    stall_reason: str = ""
    file_count_after: int = 0


@dataclass
class RunResult:
    slug: str
    label: str
    runner_type: str
    status: str = "not_run"
    elapsed_seconds: float = 0.0
    started_at: str = ""
    ended_at: str = ""
    exit_code: int | None = None
    prompt_sha256: str = ""
    followup_prompt_sha256: str = ""
    phases: list[PhaseResult] = field(default_factory=list)
    model_usage: dict[str, dict[str, Any]] = field(default_factory=dict)
    total_cost_usd: float = 0.0
    usage_total: dict[str, Any] = field(default_factory=dict)
    tool_use_counts: dict[str, int] = field(default_factory=dict)
    num_turns: int = 0
    paths: dict[str, str] = field(default_factory=dict)
    stalled: bool = False
    timed_out: bool = False

    def to_dict(self) -> dict[str, Any]:
        d = self.__dict__.copy()
        d["phases"] = [p.__dict__ for p in self.phases]
        return d


def _kill_stale(proc_names: tuple[str, ...]) -> None:
    """Best-effort: kill stragglers from prior runs that may hold sqlite locks."""
    if sys.platform == "win32":
        _IMAGE_MAP = {
            "opencode": "opencode.exe",
            "codex exec": "codex.exe",
            "claude -p": "claude.exe",
        }
        killed: set[str] = set()
        for name in proc_names:
            image = _IMAGE_MAP.get(name)
            if not image or image in killed:
                continue
            killed.add(image)
            try:
                subprocess.run(
                    ["taskkill", "/F", "/IM", image],
                    capture_output=True,
                    check=False,
                    timeout=5,
                )
            except (FileNotFoundError, subprocess.TimeoutExpired):
                pass
    else:
        for name in proc_names:
            try:
                subprocess.run(
                    ["pkill", "-f", name],
                    capture_output=True,
                    check=False,
                    timeout=5,
                )
            except (FileNotFoundError, subprocess.TimeoutExpired):
                pass


def build_opencode_command(
    prompt_path: Path,
    project_dir: Path,
    opencode_config: Path,
    model_id: str | None = None,
) -> list[str]:
    exe = shutil.which("opencode")
    if not exe:
        raise RuntimeError("opencode not found on PATH")
    cmd = [
        exe,
        "run",
        "--agent", "build",
        "--format", "json",
        "--dangerously-skip-permissions",
        "--dir", str(project_dir),
    ]
    if model_id:
        cmd.extend(["-m", model_id])
    cmd.append(prompt_path.read_text(encoding="utf-8"))
    return cmd


def build_codex_command(project_dir: Path, reasoning: str = "high") -> list[str]:
    """Build codex exec args.  The prompt is piped via stdin (not as a CLI arg)."""
    exe = shutil.which("codex")
    if not exe:
        raise RuntimeError("codex not found on PATH")
    return [
        exe,
        "exec",
        "-C", str(project_dir.resolve()),
        "-c", f"model_reasoning_effort={reasoning}",
        "--full-auto",
        "--json",
        "-",   # read prompt from stdin
    ]


def build_claude_command(model: str) -> list[str]:
    """Build claude CLI args. The prompt is piped via stdin (not as a CLI arg)
    to avoid Windows cmd.exe mangling special characters in the prompt text."""
    exe = shutil.which("claude")
    if not exe:
        raise RuntimeError("claude (Claude Code CLI) not found on PATH")
    return [
        exe,
        "-p",
        "--model",
        model,
        "--output-format",
        "stream-json",
        "--dangerously-skip-permissions",
    ]


def _spawn_and_stream(
    cmd: list[str],
    cwd: Path,
    env: dict[str, str],
    timeout_seconds: int,
    stdout_path: Path,
    stderr_path: Path,
    stdin_data: bytes | None = None,
) -> tuple[int | None, bool]:
    """Run cmd, tee stdout to stdout_path and stderr to stderr_path. Returns (exit_code, timed_out).

    If stdin_data is provided, it is written to the process's stdin then the pipe is closed.
    """
    stdout_path.parent.mkdir(parents=True, exist_ok=True)
    timed_out = False
    with stdout_path.open("wb") as out_f, stderr_path.open("wb") as err_f:
        proc = subprocess.Popen(
            cmd,
            cwd=str(cwd),
            env=env,
            stdin=subprocess.PIPE if stdin_data else None,
            stdout=out_f,
            stderr=err_f,
        )
        if stdin_data:
            proc.stdin.write(stdin_data)
            proc.stdin.close()
        try:
            exit_code = proc.wait(timeout=timeout_seconds)
        except subprocess.TimeoutExpired:
            timed_out = True
            try:
                proc.terminate()
                exit_code = proc.wait(timeout=15)
            except subprocess.TimeoutExpired:
                proc.kill()
                exit_code = proc.wait()
    return exit_code, timed_out


def _accumulate_usage_from_ndjson(stream_path: Path) -> tuple[dict[str, dict[str, Any]], float, dict[str, Any], int, dict[str, int]]:
    """Best-effort parse of opencode/claude JSON event stream.

    Returns (model_usage, total_cost_usd, usage_total, num_turns, tool_use_counts).
    Unknown event shapes are ignored — we just sum what we recognize.
    """
    model_usage: dict[str, dict[str, Any]] = {}
    total_cost = 0.0
    usage_total = {"input_tokens": 0, "output_tokens": 0, "cache_read_input_tokens": 0, "cache_creation_input_tokens": 0}
    tool_counts: dict[str, int] = {}
    num_turns = 0

    if not stream_path.exists():
        return model_usage, total_cost, usage_total, num_turns, tool_counts

    for raw_line in stream_path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw_line.strip()
        if not line or line[0] != "{":
            continue
        try:
            ev = json.loads(line)
        except json.JSONDecodeError:
            continue

        # Pattern 1: anthropic / claude stream-json result event
        if ev.get("type") == "result":
            if "total_cost_usd" in ev:
                total_cost = float(ev["total_cost_usd"])
            usage = ev.get("usage", {})
            for k in usage_total:
                usage_total[k] = max(usage_total[k], int(usage.get(k, 0) or 0))
            num_turns = int(ev.get("num_turns", num_turns) or num_turns)

        # Pattern 2a: opencode-style per-step usage (flat fields)
        if ev.get("type") in {"assistant", "step", "message"}:
            num_turns += 1 if ev.get("type") == "assistant" else 0
            usage = ev.get("usage") or {}
            model = ev.get("model") or ev.get("provider_id") or "unknown"
            slot = model_usage.setdefault(model, {
                "inputTokens": 0,
                "outputTokens": 0,
                "cacheReadInputTokens": 0,
                "cacheCreationInputTokens": 0,
                "costUSD": 0.0,
            })
            slot["inputTokens"] += int(usage.get("input_tokens", 0) or 0)
            slot["outputTokens"] += int(usage.get("output_tokens", 0) or 0)
            slot["cacheReadInputTokens"] += int(usage.get("cache_read_input_tokens", 0) or 0)
            slot["cacheCreationInputTokens"] += int(usage.get("cache_creation_input_tokens", 0) or 0)
            cost = ev.get("cost") or ev.get("costUSD") or 0
            try:
                slot["costUSD"] += float(cost or 0)
                total_cost += float(cost or 0)
            except (TypeError, ValueError):
                pass

        # Pattern 2b: opencode step_finish with nested part.tokens / part.cost
        if ev.get("type") == "step_finish":
            part = ev.get("part") or {}
            tokens = part.get("tokens") or {}
            cost_val = part.get("cost") or 0
            if tokens or cost_val:
                num_turns += 1
                cache = tokens.get("cache") or {}
                model = "unknown"
                slot = model_usage.setdefault(model, {
                    "inputTokens": 0,
                    "outputTokens": 0,
                    "cacheReadInputTokens": 0,
                    "cacheCreationInputTokens": 0,
                    "costUSD": 0.0,
                })
                slot["inputTokens"] += int(tokens.get("input", 0) or 0)
                slot["outputTokens"] += int(tokens.get("output", 0) or 0)
                slot["cacheReadInputTokens"] += int(cache.get("read", 0) or 0)
                slot["cacheCreationInputTokens"] += int(cache.get("write", 0) or 0)
                # Accumulate into usage_total as well
                usage_total["input_tokens"] += int(tokens.get("input", 0) or 0)
                usage_total["output_tokens"] += int(tokens.get("output", 0) or 0)
                usage_total["cache_read_input_tokens"] += int(cache.get("read", 0) or 0)
                usage_total["cache_creation_input_tokens"] += int(cache.get("write", 0) or 0)
                try:
                    slot["costUSD"] += float(cost_val or 0)
                    total_cost += float(cost_val or 0)
                except (TypeError, ValueError):
                    pass

        # Pattern 3: tool_use events
        if ev.get("type") == "tool_use":
            tname = ev.get("name") or (ev.get("part") or {}).get("tool") or "unknown"
            tool_counts[tname] = tool_counts.get(tname, 0) + 1

    return model_usage, total_cost, usage_total, num_turns, tool_counts


def run_phase(
    name: str,
    cmd: list[str],
    cwd: Path,
    env: dict[str, str],
    timeout_seconds: int,
    stdout_path: Path,
    stderr_path: Path,
    stdin_data: bytes | None = None,
) -> PhaseResult:
    p = PhaseResult(name=name, started_at=utc_now_iso())
    t0 = monotonic_seconds()
    try:
        exit_code, timed_out = _spawn_and_stream(cmd, cwd, env, timeout_seconds, stdout_path, stderr_path, stdin_data=stdin_data)
    except Exception as e:
        p.status = "failed"
        p.stall_reason = f"spawn failed: {e}"
        p.elapsed_seconds = monotonic_seconds() - t0
        p.ended_at = utc_now_iso()
        return p

    p.elapsed_seconds = monotonic_seconds() - t0
    p.ended_at = utc_now_iso()
    p.exit_code = exit_code
    if timed_out:
        p.status = "timeout"
        p.stalled = True
        p.stall_reason = f"exceeded {timeout_seconds}s"
    elif exit_code == 0:
        p.status = "completed"
    elif exit_code is None:
        p.status = "failed"
    else:
        p.status = "completed_with_errors"
    return p


def run_model(
    slug: str,
    label: str,
    runner_type: str,
    project_dir: Path,
    prompt_path: Path,
    followup_prompt_path: Path | None,
    timeout_seconds: int,
    env: dict[str, str],
    runner_kwargs: dict[str, Any] | None = None,
) -> RunResult:
    """Run a single model end-to-end (phase 1, optionally phase 2). Writes result.json."""
    runner_kwargs = runner_kwargs or {}
    project_dir.mkdir(parents=True, exist_ok=True)
    slug_root = project_dir.parent
    stream_p1 = slug_root / "phase1-stdout.ndjson"
    stderr_p1 = slug_root / "phase1-stderr.log"
    stream_p2 = slug_root / "phase2-stdout.ndjson"
    stderr_p2 = slug_root / "phase2-stderr.log"

    _kill_stale(("opencode", "codex exec", "claude -p"))

    result = RunResult(
        slug=slug,
        label=label,
        runner_type=runner_type,
        prompt_sha256=text_sha256(prompt_path.read_text(encoding="utf-8")),
        started_at=utc_now_iso(),
        paths={
            "project_dir": str(project_dir),
            "phase1_stdout": str(stream_p1),
            "phase1_stderr": str(stderr_p1),
            "phase2_stdout": str(stream_p2),
            "phase2_stderr": str(stderr_p2),
        },
    )

    # Phase 1
    stdin_data: bytes | None = None
    if runner_type == "opencode":
        opencode_cfg = runner_kwargs.get("opencode_config")
        if not opencode_cfg:
            raise RuntimeError("opencode runner needs runner_kwargs['opencode_config']")
        cmd = build_opencode_command(prompt_path, project_dir, Path(opencode_cfg), model_id=runner_kwargs.get("model_id"))
    elif runner_type == "codex":
        cmd = build_codex_command(project_dir, runner_kwargs.get("reasoning", "high"))
        stdin_data = prompt_path.read_bytes()
    elif runner_type == "claude":
        cmd = build_claude_command(runner_kwargs.get("model", "claude-opus-4-7"))
        stdin_data = prompt_path.read_bytes()
    else:
        raise RuntimeError(f"unknown runner_type {runner_type!r}")

    t0 = monotonic_seconds()
    p1 = run_phase("phase1", cmd, project_dir, env, timeout_seconds, stream_p1, stderr_p1, stdin_data=stdin_data)
    p1.file_count_after = count_files(project_dir)
    result.phases.append(p1)

    # Phase 2 (optional, only if phase 1 completed and a followup is provided)
    if followup_prompt_path and p1.status in {"completed", "completed_with_errors"}:
        result.followup_prompt_sha256 = text_sha256(followup_prompt_path.read_text(encoding="utf-8"))
        stdin_data2: bytes | None = None
        if runner_type == "opencode":
            cmd2 = build_opencode_command(followup_prompt_path, project_dir, Path(runner_kwargs["opencode_config"]), model_id=runner_kwargs.get("model_id"))
        elif runner_type == "codex":
            cmd2 = build_codex_command(project_dir, runner_kwargs.get("reasoning", "high"))
            stdin_data2 = followup_prompt_path.read_bytes()
        elif runner_type == "claude":
            cmd2 = build_claude_command(runner_kwargs.get("model", "claude-opus-4-7"))
            stdin_data2 = followup_prompt_path.read_bytes()
        else:
            cmd2 = []
        if cmd2:
            p2 = run_phase("phase2", cmd2, project_dir, env, timeout_seconds, stream_p2, stderr_p2, stdin_data=stdin_data2)
            p2.file_count_after = count_files(project_dir)
            result.phases.append(p2)

    result.elapsed_seconds = monotonic_seconds() - t0
    result.ended_at = utc_now_iso()

    # Aggregate from streams
    mu, cost, usage_total, turns, tools = _accumulate_usage_from_ndjson(stream_p1)
    if (slug_root / "phase2-stdout.ndjson").exists():
        mu2, cost2, ut2, turns2, tools2 = _accumulate_usage_from_ndjson(stream_p2)
        for k, v in mu2.items():
            slot = mu.setdefault(k, {"inputTokens": 0, "outputTokens": 0, "cacheReadInputTokens": 0, "cacheCreationInputTokens": 0, "costUSD": 0.0})
            for kk, vv in v.items():
                slot[kk] += vv if isinstance(vv, (int, float)) else 0
        cost += cost2
        for kk, vv in ut2.items():
            usage_total[kk] = max(usage_total.get(kk, 0), vv)
        turns += turns2
        for tn, tc in tools2.items():
            tools[tn] = tools.get(tn, 0) + tc

    result.model_usage = mu
    result.total_cost_usd = round(cost, 6)
    result.usage_total = usage_total
    result.num_turns = turns
    result.tool_use_counts = tools

    # Aggregate phase status -> overall status
    statuses = {p.status for p in result.phases}
    if "failed" in statuses:
        result.status = "failed"
    elif "timeout" in statuses:
        result.status = "timeout"
        result.timed_out = True
    elif "completed_with_errors" in statuses:
        result.status = "completed_with_errors"
    elif statuses == {"completed"}:
        result.status = "completed"
    else:
        result.status = "completed_with_errors" if statuses else "not_run"

    save_json(slug_root / "result.json", result.to_dict())
    return result
