# CLAUDE.md — llm-coding-arena

Guidance for Claude Code (claude.ai/code) when working in this repository.

## What this project is

Automated harness that runs autonomous LLM coding sessions against a fixed Elixir + Phoenix LiveView + LangChain.ex brief, captures wall-clock / tokens / cost, then runs a structured LLM-as-judge auditor whose claims are verified by deterministic grep against the vendored library source. Output: a single `docs/quality_report.md` table — no hand-written reviews.

## Architecture

```
scripts/
├── run_benchmark.py             # CLI: run one or more models against the brief
├── run_audit.py                 # CLI: judge + verifier for already-completed runs
├── analyze_results_runtime.py   # Boot generated app (mix phx.server + docker)
├── browser_probe.mjs            # Headless Chromium probe of LiveView
└── benchmark/
    ├── util.py        # JSON I/O, hashing, HTTP, formatting
    ├── backends.py    # OllamaBackend, LlamaSwapBackend (preflight: unload/preload/health)
    ├── config.py      # BenchmarkConfig dataclass, opencode config gen, model selection
    ├── runner.py      # opencode/codex/claude-p phase execution, stream parsing
    ├── report.py      # Aggregate result.json + audit.json -> docs/{report,quality_report}.md
    └── auditor.py     # Run judge + grep verifier + deterministic cross-checks
```

## The two halves

1. **Benchmark half** (runner): spawn an LLM coding session, capture metrics, and write normalized artifacts under `results/<slug>/`.
2. **Audit half** (auditor): the gap-fill. Reads each generated `results/<slug>/project/`, runs a JSON-output judge, then greps every `api_claim` against `lib_source/langchain-0.3.x/`. Discrepancies cap the `library_api_correctness` score and are flagged in `verifier_discrepancies`.

## Critical invariants

### Auditor invariants

- **Never trust the judge unverified for API correctness.** Every `api_claims[].symbol` MUST be checked by `auditor.py` via grep against both the generated project (claim site) and `lib_source/langchain-0.3.x/` (existence). A judge claiming `LangChain.Client.new` exists must be contradicted if the vendored source has no such symbol.
- **Auditor output schema is stable.** `audit.json` is consumed by `report.py` and external tooling. Schema changes need a migration in `report.py` and a bump in `auditor.SCHEMA_VERSION`.
- **Determinism on the verifier side.** The grep cross-check is deterministic — running the auditor 3× on the same `results/<slug>/` must produce identical `verifier_discrepancies`, `mix_deps_check`, `dockerfile_check`, `compose_check`. Only `scores[]` from the LLM judge may vary run-to-run.

### Result invariants

- `result.json` schema stability matters (status, elapsed_seconds, model_usage, total_cost_usd, phases[], prompt_sha256). Tools downstream depend on these fields.
- `prompt_sha256` is computed over the EXACT bytes of `prompts/benchmark_prompt.txt` at run time. Changing the prompt = changing the sha = old runs are not comparable to new runs. Document changes in `docs/prompt_history.md`.

### Brief invariants

- **The brief targets LangChain.ex 0.3.x** (Elixir hex package) — NOT langchain-py, NOT @langchain/* on npm. Don't confuse them in prompt edits.
- **The brief pins LiveView 1.7+** — older patterns (`~L` sigil, mount/3 with opts tuple) must be flagged by the auditor as outdated, not as hallucination.
- **Phase 1 + Phase 2 are intentional.** Phase 2 is run as a session continuation — same opencode session ID. Don't refactor into one phase.

## Coding conventions

- **Python 3.10+** stdlib-only for `scripts/benchmark/`. Allowed deps for the audit driver only (e.g. `anthropic` for Claude judge): isolate via `if TYPE_CHECKING` and lazy import inside `auditor.py`.
- **No async, no asyncio** in the runner — single-process, blocking subprocess streams keep the harness easy to debug.
- **Subprocess discipline**: kill stale `opencode`/`codex`/`claude` processes before each model run. opencode has SQLite locking that will hang a new run if a stale instance holds the DB.
- **Path handling**: `OPENCODE_CONFIG` MUST be an absolute path. Relative paths cause silent fallback to `~/.config/opencode/opencode.json`.

## Secrets handling

**NEVER print, echo, or otherwise expose API keys, tokens, passwords, or secrets in tool output.** This conversation transcript is preserved and any leaked secret needs to be rotated.

- Check env vars via `python -c "import os; print('set' if os.environ.get('FOO') else 'unset')"`, never `echo $FOO`.
- When a curl test fails, redact: pipe through `python -c` to print only the response status.
- If a secret leaks accidentally, tell the user immediately and recommend rotation.

## When making changes

- **Editing a prompt** (`prompts/*.txt`) changes the benchmark identity. Re-run all models or document why a partial re-run is acceptable. The `prompt_sha256` invariant catches accidental drift.
- **Adding a model**: append to `config/models.json` with a `selection_reason` paragraph. Cloud models default `enable_followup: true`, local default `false`. Skip local models with `skip_by_default: true` until warmup verifies them.
- **Changing rubric weights** (`config/auditor.json`): bump `auditor.SCHEMA_VERSION` and re-run audits. Old `audit.json` files become invalid for direct comparison.
- **Updating LangChain.ex source**: `python scripts/fetch_lib_source.py` re-fetches the pinned hex version (cross-platform). The Unix-only `./scripts/fetch_lib_source.sh` also remains available. The pinned version is in `lib_source/VERSION`. Bumping it changes the auditor's ground truth — re-run audits and bump `auditor.SCHEMA_VERSION` if API surface changed.

## Cost discipline

- Default judge: Claude Opus 4.7 (~$0.10–$0.30 per audit).
- A full cloud benchmark suite (~30 models) costs ~$60–$100 to run + ~$3–$9 to audit.
- `run_audit.py --audit-judge-budget-usd 10` aborts if the running audit cost crosses the budget.
- Use a cheaper judge (`claude_haiku_4_5` or `gpt_5_5_codex` at low effort) for development iteration.

## Project identity

Keep the public positioning self-contained. Do not describe this repository as derived from, parallel to, or a comparison against another benchmark project. Explain the design in terms of its own artifacts: model runner, filesystem contract, audit judge, deterministic verifier, runtime validation, and generated reports.
