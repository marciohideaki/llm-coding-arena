# Getting Started

This guide walks you from "fresh clone" to "your first audited benchmark run" in about 15 minutes.

## Operating modes

The repo has two halves you can drive independently:

```mermaid
flowchart LR
    A[Fresh clone] --> B{What do you<br/>want to do?}
    B -->|Run benchmarks| C[scripts/run_benchmark.py]
    B -->|Re-audit existing runs| D[scripts/run_audit.py]
    B -->|Validate generated apps boot| E[scripts/analyze_results_runtime.py]
    C --> F[results/&lt;slug&gt;/result.json]
    F --> D
    D --> G[results/&lt;slug&gt;/audit.json]
    G --> H[docs/quality_report.md]
    F --> E
```

| Mode | When to use it |
|---|---|
| Benchmark + audit | First run; you want a fresh end-to-end pass |
| Audit only | You changed the rubric or judge model and want to re-score completed runs |
| Validate runtime | You want to know which models' generated apps actually boot in Docker |

## Glossary

| Term | Definition |
|---|---|
| **slug** | The short identifier of a model (e.g. `claude_opus_4_7`). Used as a directory name under `results/` and as `--model` argument. |
| **brief** | The prompt that defines what we ask each model to build. Lives at `prompts/benchmark_prompt.txt`. |
| **runner** | The CLI that executes a model's coding session: `opencode run`, `codex exec`, or `claude -p`. |
| **phase 1** | Initial implementation — the model builds the Phoenix app from scratch. |
| **phase 2** | Validation continuation — same session, asks the model to boot the app and fix any breaks. |
| **judge** | The LLM (default: Claude Opus 4.7) that scores each candidate's generated project against the rubric. |
| **verifier** | The deterministic grep checker that validates the judge's API claims against vendored library source. |
| **lib_source** | Vendored snapshot of LangChain.ex used as ground truth (gitignored; populated by `scripts/fetch_lib_source.sh`). |
| **tier** | A/B/C/D bucket derived mechanically from total score (≥80=A, ≥60=B, ≥40=C, else D). |
| **deepclaude** | Pattern of routing Claude Code's tool loop through OpenRouter's Anthropic-compatible endpoint to non-Anthropic models. |

## Prerequisites in detail

```bash
# Verify Python
python3 --version    # 3.10 or higher

# Verify runners (only what you'll actually use)
opencode --version
codex --version       # only if you'll run GPT 5.x
claude --version      # only if you'll run Claude Code variants

# Verify Elixir runtime (for analyze_results_runtime.py)
elixir --version      # 1.17+
docker --version      # 24+

# Verify Node + puppeteer (for browser_probe.mjs)
node --version        # 20+
node -e "require('puppeteer')" && echo OK
```

If any of these fail, fix them before proceeding. The harness does not have graceful fallback — it will fail loudly, which is what you want.

## Installation

```bash
# 1. Clone
git clone https://github.com/marciohideaki/llm-coding-arena.git
cd llm-coding-arena

# 2. Vendor the LangChain.ex source (cross-platform)
python scripts/fetch_lib_source.py
# or on Unix: ./scripts/fetch_lib_source.sh
# expected: lib_source/langchain-0.3.3/lib/ populated

# 3. Install the only Python dep (only the auditor uses it)
pip install --user anthropic

# 4. (Optional) Install puppeteer if you'll run the browser probe
npm install -g puppeteer

# 5. Export keys
export OPENROUTER_API_KEY="sk-or-..."     # most models route through here
export ANTHROPIC_API_KEY="sk-ant-..."     # default audit judge
```

**Verify the install:**

```bash
python3 -c "
import sys; sys.path.insert(0, 'scripts')
from benchmark.config import BenchmarkConfig
from benchmark.auditor import AuditConfig
from pathlib import Path
print('models:', len(BenchmarkConfig.load(Path('config/models.json')).models))
print('rubric_total:', sum(AuditConfig.load(Path('config/auditor.json')).rubric_weights.values()))
"
# expected:
# models: 11
# rubric_total: 100
```

## First Session — your first 10 minutes

### Step 1: Run a cheap model end-to-end

```bash
python3 scripts/run_benchmark.py --model deepseek_v4_flash \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"
```

Expected:
- Console: `[run] deepseek_v4_flash (opencode, openrouter/deepseek/deepseek-v4-flash)`
- ~3–5 minutes wall time
- ~$0.01 in OpenRouter cost
- File `results/deepseek_v4_flash/result.json` written
- File `results/deepseek_v4_flash/project/` populated with a Phoenix app

If you see `[error] deepseek_v4_flash: opencode runner requires --opencode-config`, you forgot `--opencode-config`. Provide an absolute path; relative paths cause silent fallback to the home config.

### Step 2: Audit the result

```bash
python3 scripts/run_audit.py --model deepseek_v4_flash
```

Expected:
- Console: `[audit] deepseek_v4_flash (judge=claude_opus_4_7)`
- ~30s wall time, ~$0.20 in Anthropic cost
- File `results/deepseek_v4_flash/audit.json` written
- File `docs/quality_report.md` updated with a row for this model

### Step 3: Look at the audit

```bash
jq '{tier, total, scores: .scores | map_values(.value), halls: (.api_claims | map(select(.claim == "hallucinated_used")) | map(.symbol)), discrepancies: .verifier_discrepancies | length}' \
    results/deepseek_v4_flash/audit.json
```

Sample output (your numbers will differ):
```json
{
  "tier": "C",
  "total": 52,
  "scores": {
    "deliverable_completeness": 18,
    "library_api_correctness": 8,
    "test_quality": 7,
    "error_handling": 4,
    "persistence": 5,
    "frontend_realtime": 6,
    "architecture": 2,
    "production_readiness": 2
  },
  "halls": ["LangChain.Client.new", "response.text"],
  "discrepancies": 0
}
```

### Step 4 (optional): Validate it boots

```bash
python3 scripts/analyze_results_runtime.py --model deepseek_v4_flash
```

This runs `mix compile`, `mix phx.server`, `docker build`, `docker compose up`, and the browser probe. Each step writes its own log to `results/deepseek_v4_flash/runtime/`. Total time: ~5–10 minutes.

## Common Workflows

| When | What to run |
|---|---|
| Adding a new model to evaluate | Edit `config/models.json`, append entry with `selection_reason`, then `run_benchmark.py --model <new_slug>` |
| Re-scoring all runs with a different judge | `run_audit.py --all --re-audit --judge claude_haiku_4_5` |
| Sweep cloud-only suite | `run_benchmark.py --include-skipped` (warning: ~$60–$100) |
| Cost-cap a sweep | `run_audit.py --all --audit-judge-budget-usd 5` |
| Rebuild reports without re-running | `run_benchmark.py --report-only && run_audit.py --all` (the second uses cache when `audit.json` exists unless `--re-audit`) |
| Bumping the LangChain.ex pin | Update `lib_source/VERSION`, run `fetch_lib_source.sh`, bump `auditor.SCHEMA_VERSION`, `--re-audit` everything |

## What's Next

- [Architecture deep-dive](architecture.md) — how the two halves connect
- [FAQ](faq.md) — most-asked questions
- [Troubleshooting](troubleshooting.md) — when things go sideways
- [API reference](api-reference.md) — all CLI flags + config schemas
