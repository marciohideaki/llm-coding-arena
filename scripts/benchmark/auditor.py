"""LLM-as-judge auditor with deterministic grep verifier.

Pipeline per project:
    1. Build the audit input (project tree + key files + lib_source symbol summary).
    2. Call the configured judge model with prompts/audit_prompt.txt.
    3. Parse the judge's JSON output.
    4. Run a deterministic grep verifier against every api_claims entry.
    5. Run deterministic cross-checks (mix.exs deps, Dockerfile, compose, test count).
    6. Cap library_api_correctness if the verifier disagrees with the judge.
    7. Write results/<slug>/audit.json.
"""

from __future__ import annotations

import json
import os
import re
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

SCHEMA_VERSION = "1"

# Files the judge always sees (when present). Order matters for deterministic prompts.
KEY_FILE_GLOBS = [
    "mix.exs",
    ".tool-versions",
    "mise.toml",
    "config/config.exs",
    "config/runtime.exs",
    "config/prod.exs",
    "lib/**/application.ex",
    "lib/**/router.ex",
    "lib/**/endpoint.ex",
    "lib/**/live/*.ex",
    "lib/**/live/*.html.heex",
    "lib/**/llm*.ex",
    "lib/**/chat*.ex",
    "lib/**/openrouter*.ex",
    "test/**/*_test.exs",
    "Dockerfile",
    "docker-compose.yml",
    "compose.yaml",
    "README.md",
]

MAX_FILE_BYTES = 24_000  # cap each file in the prompt to keep judge cost bounded
MAX_TOTAL_PROMPT_BYTES = 320_000


@dataclass
class AuditConfig:
    schema_version: str
    default_judge: str
    judge_models: dict[str, dict[str, Any]]
    rubric_weights: dict[str, int]
    tier_thresholds: dict[str, int]
    lib_source_path: str
    canonical_symbols: list[str]
    hallucination_symbols: list[str]
    deterministic_checks: dict[str, Any]
    budget: dict[str, float]

    @classmethod
    def load(cls, path: Path) -> "AuditConfig":
        data = json.loads(path.read_text(encoding="utf-8"))
        return cls(**data)


@dataclass
class AuditResult:
    slug: str
    schema_version: str = SCHEMA_VERSION
    judge_model: str = ""
    judge_raw_response: str = ""
    judge_cost_usd: float = 0.0
    judge_elapsed_seconds: float = 0.0
    scores: dict[str, dict[str, Any]] = field(default_factory=dict)
    total: int = 0
    tier: str = "D"
    api_claims: list[dict[str, Any]] = field(default_factory=list)
    fatal_runtime_risk: list[str] = field(default_factory=list)
    summary_one_line: str = ""
    verifier_discrepancies: list[dict[str, Any]] = field(default_factory=list)
    deterministic_checks: dict[str, Any] = field(default_factory=dict)
    capped_library_api_correctness: bool = False
    error: str | None = None

    def to_dict(self) -> dict[str, Any]:
        d = self.__dict__.copy()
        # judge_raw_response is bulky; keep it under a separate key for postmortem
        return d


def collect_key_files(project_dir: Path) -> list[tuple[str, str]]:
    """Return [(rel_path, content_truncated)] for files matching KEY_FILE_GLOBS."""
    out: list[tuple[str, str]] = []
    seen: set[str] = set()
    total = 0
    for pattern in KEY_FILE_GLOBS:
        for p in sorted(project_dir.glob(pattern)):
            if not p.is_file():
                continue
            rel = str(p.relative_to(project_dir))
            if rel in seen:
                continue
            seen.add(rel)
            try:
                raw = p.read_bytes()
            except OSError:
                continue
            content = raw[:MAX_FILE_BYTES].decode("utf-8", errors="replace")
            if len(raw) > MAX_FILE_BYTES:
                content += f"\n\n... [truncated, file is {len(raw)} bytes total]\n"
            entry_size = len(rel) + len(content) + 16
            if total + entry_size > MAX_TOTAL_PROMPT_BYTES:
                break
            total += entry_size
            out.append((rel, content))
        if total > MAX_TOTAL_PROMPT_BYTES:
            break
    return out


def project_tree(project_dir: Path, max_entries: int = 400) -> list[str]:
    """Return up to N relative paths in the project, depth-first sorted."""
    paths: list[str] = []
    for root, dirs, files in os.walk(project_dir):
        dirs.sort()
        files.sort()
        # skip noise
        dirs[:] = [d for d in dirs if d not in {"_build", "deps", "node_modules", ".git", ".elixir_ls"}]
        for f in files:
            full = Path(root) / f
            paths.append(str(full.relative_to(project_dir)))
            if len(paths) >= max_entries:
                return paths
    return paths


def lib_source_symbol_summary(lib_source_dir: Path, max_lines: int = 200) -> str:
    """Extract def/defmodule/defmacro lines from lib_source for the judge's reference."""
    if not lib_source_dir.exists():
        return "(lib_source not vendored — verifier will only check candidate project)"
    lines: list[str] = []
    pattern = re.compile(r"^\s*(defmodule\s+[\w.]+|def\s+\w+!?(?:/\d+)?|defmacro\s+\w+)")
    for ex_file in sorted(lib_source_dir.rglob("*.ex")):
        try:
            for raw in ex_file.read_text(encoding="utf-8", errors="replace").splitlines():
                if pattern.match(raw):
                    lines.append(f"{ex_file.relative_to(lib_source_dir)}: {raw.strip()}")
                    if len(lines) >= max_lines:
                        return "\n".join(lines)
        except OSError:
            continue
    return "\n".join(lines)


def build_user_message(
    slug: str,
    project_dir: Path,
    lib_source_dir: Path,
) -> str:
    tree = project_tree(project_dir)
    files = collect_key_files(project_dir)
    lib_summary = lib_source_symbol_summary(lib_source_dir)
    parts = [
        f"slug: {slug}",
        "",
        "## project_tree",
        "```",
        "\n".join(tree),
        "```",
        "",
        "## lib_source_summary",
        "```",
        lib_summary,
        "```",
        "",
        "## key_files",
    ]
    for rel, content in files:
        parts.append(f"\n### {rel}\n```\n{content}\n```")
    return "\n".join(parts)


def call_judge_anthropic(
    system_prompt: str,
    user_message: str,
    judge_cfg: dict[str, Any],
) -> tuple[str, float, float]:
    """Returns (raw_response, cost_usd, elapsed_seconds). Lazy import — keeps stdlib-only contract for the rest of the pipeline."""
    try:
        from anthropic import Anthropic  # type: ignore
    except ImportError as e:
        raise RuntimeError(
            "anthropic SDK required for judge_models[].provider=anthropic. "
            "Install with: pip install anthropic"
        ) from e

    api_key = os.environ.get("ANTHROPIC_API_KEY")
    if not api_key:
        raise RuntimeError("ANTHROPIC_API_KEY not set in environment")

    client = Anthropic(api_key=api_key)
    t0 = time.monotonic()
    kwargs: dict[str, Any] = {
        "model": judge_cfg["model"],
        "max_tokens": judge_cfg.get("max_tokens", 8000),
        "system": system_prompt,
        "messages": [{"role": "user", "content": user_message}],
    }
    if "temperature" in judge_cfg:
        kwargs["temperature"] = judge_cfg["temperature"]
    try:
        resp = client.messages.create(**kwargs)
    except Exception as e:
        if "temperature" in str(e):
            kwargs.pop("temperature", None)
            resp = client.messages.create(**kwargs)
        else:
            raise
    elapsed = time.monotonic() - t0
    text = "".join(block.text for block in resp.content if getattr(block, "text", None))
    # Anthropic API doesn't return cost directly; estimate from token counts using local table
    usage = resp.usage
    cost = _estimate_anthropic_cost(judge_cfg["model"], usage.input_tokens, usage.output_tokens)
    return text, cost, elapsed


_ANTHROPIC_PRICING_PER_MTOK = {
    # Approximate. Update when prices change. Used only as fallback signal.
    "claude-opus-4-7": (5.0, 25.0),
    "claude-sonnet-4-6": (3.0, 15.0),
    "claude-haiku-4-5-20251001": (0.80, 4.0),
}


def _estimate_anthropic_cost(model: str, input_tokens: int, output_tokens: int) -> float:
    in_per_m, out_per_m = _ANTHROPIC_PRICING_PER_MTOK.get(model, (0.0, 0.0))
    return (input_tokens / 1_000_000) * in_per_m + (output_tokens / 1_000_000) * out_per_m


def parse_judge_json(raw: str) -> dict[str, Any]:
    """Extract the JSON document from the judge's response.

    Tolerates a single ```json ...``` fence even though the prompt forbids it,
    because models still leak fences. Anything more is an error.
    """
    s = raw.strip()
    if s.startswith("```"):
        # strip first fence line and trailing fence
        first_newline = s.find("\n")
        if first_newline != -1:
            s = s[first_newline + 1 :]
        if s.endswith("```"):
            s = s[: -3]
        s = s.strip()
    return json.loads(s)


_GREP_EXTENSIONS = (".ex", ".exs", ".heex")


def _grep(pattern: str, path: Path) -> list[str]:
    """Return file:line entries where pattern appears. Empty list if no match or path missing.

    Pure-Python replacement for ``grep -rn --include=*.ex --include=*.exs --include=*.heex``.
    Produces output in the same ``filepath:lineno:line_content`` format.
    """
    if not path.exists():
        return []
    try:
        regex = re.compile(pattern)
    except re.error:
        return []
    results: list[str] = []
    for ext in _GREP_EXTENSIONS:
        for file_path in sorted(path.rglob(f"*{ext}")):
            if not file_path.is_file():
                continue
            try:
                text = file_path.read_text(encoding="utf-8", errors="replace")
            except OSError:
                continue
            for lineno, line in enumerate(text.splitlines(), start=1):
                if regex.search(line):
                    results.append(f"{file_path}:{lineno}:{line.strip()}")
    return results


def verify_api_claims(
    api_claims: list[dict[str, Any]],
    project_dir: Path,
    lib_source_dir: Path,
) -> list[dict[str, Any]]:
    """Cross-check each claim. Return list of discrepancies (empty if all consistent)."""
    discrepancies: list[dict[str, Any]] = []
    for claim in api_claims:
        symbol = claim.get("symbol", "")
        claim_type = claim.get("claim", "")
        if not symbol:
            continue

        # The judge may use module.function notation; for grep we relax to the function name + module last segment.
        # E.g. "LangChain.Chains.LLMChain.add_message" -> grep for "LLMChain.add_message" OR "add_message"
        short = symbol.rsplit(".", 1)[-1]
        module_tail = ".".join(symbol.split(".")[-2:])

        in_project = bool(_grep(module_tail, project_dir) or _grep(short, project_dir))
        in_lib_source = bool(_grep(module_tail, lib_source_dir) or _grep(short, lib_source_dir))

        if claim_type == "exists_and_used" and not in_lib_source:
            discrepancies.append({
                "symbol": symbol,
                "judge_claim": claim_type,
                "verifier_finding": "symbol not found in lib_source",
                "in_project": in_project,
                "in_lib_source": False,
            })
        elif claim_type == "hallucinated_used" and in_lib_source:
            discrepancies.append({
                "symbol": symbol,
                "judge_claim": claim_type,
                "verifier_finding": "symbol IS present in lib_source — judge wrongly flagged hallucination",
                "in_project": in_project,
                "in_lib_source": True,
            })
        elif claim_type == "hallucinated_used" and not in_project:
            discrepancies.append({
                "symbol": symbol,
                "judge_claim": claim_type,
                "verifier_finding": "judge claims hallucination is used, but symbol not present in project either",
                "in_project": False,
                "in_lib_source": in_lib_source,
            })
    return discrepancies


def deterministic_checks(project_dir: Path, cfg: AuditConfig) -> dict[str, Any]:
    """Run the static checks defined in config/auditor.json."""
    checks = cfg.deterministic_checks
    out: dict[str, Any] = {}

    mix_exs = project_dir / "mix.exs"
    if mix_exs.exists():
        text = mix_exs.read_text(encoding="utf-8", errors="replace")
        out["mix_exs_present"] = True
        out["mix_exs_missing_deps"] = [
            dep for dep in checks.get("mix_exs_must_contain", []) if dep not in text
        ]
    else:
        out["mix_exs_present"] = False
        out["mix_exs_missing_deps"] = checks.get("mix_exs_must_contain", [])

    dockerfile = project_dir / "Dockerfile"
    if dockerfile.exists():
        text = dockerfile.read_text(encoding="utf-8", errors="replace")
        out["dockerfile_present"] = True
        out["dockerfile_missing_strings"] = [
            s for s in checks.get("dockerfile_must_contain", []) if s not in text
        ]
    else:
        out["dockerfile_present"] = False
        out["dockerfile_missing_strings"] = checks.get("dockerfile_must_contain", [])

    compose = None
    for name in ("docker-compose.yml", "docker-compose.yaml", "compose.yaml", "compose.yml"):
        candidate = project_dir / name
        if candidate.exists():
            compose = candidate
            break
    if compose:
        text = compose.read_text(encoding="utf-8", errors="replace")
        out["compose_present"] = True
        out["compose_filename"] = compose.name
        out["compose_missing_strings"] = [
            s for s in checks.get("compose_must_contain", []) if s not in text
        ]
    else:
        out["compose_present"] = False
        out["compose_missing_strings"] = checks.get("compose_must_contain", [])

    test_dir = project_dir / "test"
    test_files = list(test_dir.rglob("*_test.exs")) if test_dir.exists() else []
    out["test_file_count"] = len(test_files)
    out["test_min_met"] = len(test_files) >= int(checks.get("test_dir_min_files", 0))

    return out


def cap_library_api_correctness(
    parsed: dict[str, Any],
    discrepancies: list[dict[str, Any]],
) -> tuple[dict[str, Any], bool]:
    """If the verifier found discrepancies, cap library_api_correctness at 5.

    Mutates a copy of parsed and returns (new_parsed, was_capped).
    """
    if not discrepancies:
        return parsed, False
    new = json.loads(json.dumps(parsed))  # deep copy
    scores = new.setdefault("scores", {})
    lib = scores.setdefault("library_api_correctness", {"value": 0, "reasons": []})
    if lib.get("value", 0) > 5:
        lib["value"] = 5
        lib.setdefault("reasons", []).append(
            f"capped to 5 by verifier ({len(discrepancies)} discrepancy/ies between judge claims and lib_source grep)"
        )
        # Recompute total
        new["total"] = sum(d.get("value", 0) for d in scores.values() if isinstance(d, dict))
        # Recompute tier
        total = new["total"]
        if total >= 80:
            new["tier"] = "A"
        elif total >= 60:
            new["tier"] = "B"
        elif total >= 40:
            new["tier"] = "C"
        else:
            new["tier"] = "D"
        return new, True
    return new, False


def audit_one(
    slug: str,
    results_dir: Path,
    cfg: AuditConfig,
    audit_prompt: str,
    judge_name: str | None = None,
) -> AuditResult:
    """Audit a single completed run. Writes results/<slug>/audit.json."""
    slug_dir = results_dir / slug
    project_dir = slug_dir / "project"
    if not project_dir.exists():
        return AuditResult(slug=slug, error=f"project dir not found at {project_dir}")

    lib_source_dir = Path(cfg.lib_source_path)
    judge_name = judge_name or cfg.default_judge
    judge_cfg = cfg.judge_models.get(judge_name)
    if not judge_cfg:
        return AuditResult(slug=slug, error=f"unknown judge {judge_name}")

    user_message = build_user_message(slug, project_dir, lib_source_dir)

    if judge_cfg["provider"] == "anthropic":
        try:
            raw, cost, elapsed = call_judge_anthropic(audit_prompt, user_message, judge_cfg)
        except Exception as e:
            return AuditResult(slug=slug, judge_model=judge_name, error=f"judge call failed: {e}")
    else:
        return AuditResult(
            slug=slug,
            judge_model=judge_name,
            error=f"provider {judge_cfg['provider']} not yet implemented in auditor.py",
        )

    try:
        parsed = parse_judge_json(raw)
    except json.JSONDecodeError as e:
        return AuditResult(
            slug=slug,
            judge_model=judge_name,
            judge_raw_response=raw,
            judge_cost_usd=cost,
            judge_elapsed_seconds=elapsed,
            error=f"judge returned invalid JSON: {e}",
        )

    discrepancies = verify_api_claims(
        parsed.get("api_claims", []), project_dir, lib_source_dir
    )
    parsed, capped = cap_library_api_correctness(parsed, discrepancies)
    det_checks = deterministic_checks(project_dir, cfg)

    result = AuditResult(
        slug=slug,
        judge_model=judge_name,
        judge_raw_response=raw,
        judge_cost_usd=cost,
        judge_elapsed_seconds=elapsed,
        scores=parsed.get("scores", {}),
        total=parsed.get("total", 0),
        tier=parsed.get("tier", "D"),
        api_claims=parsed.get("api_claims", []),
        fatal_runtime_risk=parsed.get("fatal_runtime_risk", []),
        summary_one_line=parsed.get("summary_one_line", ""),
        verifier_discrepancies=discrepancies,
        deterministic_checks=det_checks,
        capped_library_api_correctness=capped,
    )

    out_path = slug_dir / "audit.json"
    out_path.write_text(json.dumps(result.to_dict(), indent=2, ensure_ascii=False), encoding="utf-8")
    return result
