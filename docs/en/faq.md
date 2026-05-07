# FAQ

## Getting Started

### Why Elixir + Phoenix LiveView?

Two reasons. First, the stack forces real framework reasoning: models must combine Elixir, OTP conventions, Phoenix LiveView 1.7+, Docker, tests, and a small target library. Second, LangChain.ex 0.3 is a strong hallucination target because the LangChain namespace is contested by three ecosystems (Python, JS, Elixir).

### Do I need Elixir installed if I only want to read the auditor's output?

No. You only need Elixir + Docker + Node for `scripts/analyze_results_runtime.py` (which boots each generated app). The benchmark runner and the auditor work fine with just Python 3.10+ and the Anthropic SDK.

### Do I need Anthropic API access?

Only for the default judge (Claude Opus 4.7). You can switch to a different judge in `config/auditor.json`. The current alternative entries are Claude Haiku 4.5 (~$0.02 per audit) and GPT 5.5 via Codex CLI. Adding new judges is straightforward — see the OpenAI/Gemini-shaped adapters in `auditor.py`.

## Usage

### How do I add a new model to the benchmark?

Append an entry to `config/models.json`:

```json
{
  "slug": "my_new_model",
  "id": "openrouter/vendor/model-name",
  "label": "Vendor Model X",
  "provider": "openrouter",
  "runner_type": "opencode",
  "enable_followup": true,
  "selection_reason": "Why this model is worth a slot."
}
```

Then run `python3 scripts/run_benchmark.py --model my_new_model --opencode-config <abs path>`.

### How do I change the judge after a benchmark sweep?

```bash
python3 scripts/run_audit.py --all --re-audit --judge claude_haiku_4_5
```

This re-audits everything in `results/` with the new judge. The benchmark runs themselves are not re-executed.

### How do I cap the audit cost?

```bash
python3 scripts/run_audit.py --all --audit-judge-budget-usd 5
```

The auditor tracks cumulative cost and aborts before crossing the cap. The default cap lives in `config/auditor.json` → `budget.default_total_usd_cap`.

### Can I audit a single model with a different judge for comparison?

Yes, but the audit results overwrite the previous `audit.json`. To preserve both, audit first, copy `audit.json` to `audit.opus.json`, then re-audit with `--re-audit --judge claude_haiku_4_5` and copy the result to `audit.haiku.json`. There's no built-in multi-judge mode (yet — it's on the roadmap for 0.3.0).

### Does the order of `api_claims` in the judge's output matter?

No. The verifier processes the array independently and the auditor doesn't compute totals from claims — only the rubric scores feed `total`. `api_claims` is informational + verifiable, not scored directly.

### Can I run only Phase 1 (skip the validation continuation)?

Yes — `enable_followup: false` in `config/models.json` for that model. Some local models default to false because long phase 2 sessions stretch their context windows past their useful limits.

### Can I use this benchmark for something other than Elixir + Phoenix?

Not without rewriting `prompts/benchmark_prompt.txt`, `prompts/benchmark_followup_prompt.txt`, `prompts/audit_prompt.txt`, the canonical/hallucination symbol lists in `config/auditor.json`, and the runtime validator in `scripts/analyze_results_runtime.py`. The architecture supports it (the rubric weights and the verifier mechanism are domain-agnostic), but the brief is specifically Elixir-shaped right now. Custom briefs are roadmap item 0.5.0.

## Configuration

### Where do I configure the OpenRouter base URL or API key?

The harness reads `OPENROUTER_API_KEY` from environment. opencode itself handles the base URL via `~/.config/opencode/opencode.json` (which the harness inherits). For the deepclaude pattern, see `config/claude_code_models.json` `env_overrides`.

### Why does opencode need an absolute path for the config?

opencode-the-CLI silently falls back to `~/.config/opencode/opencode.json` when handed a relative path. We pass an absolute path so benchmark runs are isolated from your home config. The runner also kills stale `opencode` processes before each run because they hold a SQLite lock.

### What's `prompt_sha256` and why does it matter?

The hash of the exact prompt bytes used at run time. If you tweak the prompt and re-run a model, the hash changes — old `result.json` files have a different hash. Comparing across hashes is comparing different benchmarks.

### What's `lib_source/VERSION` and why does it matter?

The pin for which LangChain.ex version the verifier treats as ground truth. When you bump it: re-fetch the snapshot, bump `auditor.SCHEMA_VERSION`, and re-audit. Audits scored against different `VERSION` values are not directly comparable because the API surface may have changed.

## Troubleshooting

### The auditor errored with "ANTHROPIC_API_KEY not set"

Export it before running: `export ANTHROPIC_API_KEY="sk-ant-..."`. To debug whether it's set without leaking it:

```bash
python3 -c "import os; print('set' if os.environ.get('ANTHROPIC_API_KEY') else 'unset')"
```

### The auditor errored with "judge returned invalid JSON"

The judge model wrapped its output in a markdown fence or added preamble. The parser tolerates one ` ```json ` fence; anything more is a hard error. Look at `audit.json["judge_raw_response"]` — that's the literal output the judge produced. Common causes:

- Judge model is too small (Haiku occasionally fails the schema; Opus rarely does).
- Audit prompt was edited but the schema example at the top wasn't updated.
- Project is so large the judge truncated mid-JSON. Lower `MAX_TOTAL_PROMPT_BYTES` in `auditor.py`.

### `result.json` exists but `total_cost_usd` is 0

The runner couldn't extract cost from the NDJSON stream. Cost extraction is best-effort and depends on the runner emitting cost events. As a fallback, you can post-process using `config/pricing.json` rates × `usage_total` token counts.

### `mix phx.server` fails to boot

`scripts/analyze_results_runtime.py` tries first. If that fails, look at `results/<slug>/runtime/phx_server.log`. Common causes:

- Generated app has a `mix.exs` that doesn't compile (Tier C/D output).
- Required env var missing — by default `OPENROUTER_API_KEY=dummy-for-boot` is set so the boot doesn't fail on env preflight, but if the model added other required vars, set them explicitly.
- Port collision on 4000 — the validator picks a free port in 4000–4099, but compose hardcodes 4000.

## Contributing

### How do I propose a new judge model?

Open a PR adding an entry to `config/auditor.json` `judge_models[]` and (if needed) an adapter in `auditor.py` modeled after `call_judge_anthropic()`. Include a short benchmark of the judge's reliability on 3 known local reference runs (one Tier A, one Tier B, one Tier C) so we can calibrate.

### How do I propose a new brief domain?

Open a discussion first — changing the brief touches the auditor's symbol lists, the runtime validator, and the prompt set. We're more likely to merge a "second brief alongside the existing one" than a "replace the existing one".

## Still Stuck?

- 🐛 [Open an issue](https://github.com/marciohideaki/llm-coding-arena/issues/new)
- 💬 [Start a discussion](https://github.com/marciohideaki/llm-coding-arena/discussions)
- 📖 [Read the architecture doc](architecture.md)
