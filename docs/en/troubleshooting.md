# Troubleshooting

Organized by domain. If you don't find your problem here, check [`docs/en/faq.md`](faq.md) first, then [open an issue](https://github.com/marciohideaki/llm-coding-arena/issues/new?template=bug_report.md).

---

## Install Problems

### `./scripts/fetch_lib_source.sh` fails with "no such file or directory"

```bash
chmod +x scripts/fetch_lib_source.sh
./scripts/fetch_lib_source.sh
```

Or invoke directly: `bash scripts/fetch_lib_source.sh`. The script needs `curl` or `wget` and `tar` available.

### `pip install --user anthropic` reports a permission error

Use a venv:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install anthropic
```

The harness runs from the same `python3` you used to install — make sure they match.

### `puppeteer` install hangs on Chromium download

This typically means your network is blocking the Chromium binary download. Workarounds:

```bash
# Skip the download and use system Chromium
PUPPETEER_SKIP_CHROMIUM_DOWNLOAD=true npm install -g puppeteer
# Then point puppeteer at your Chromium
export PUPPETEER_EXECUTABLE_PATH="$(which chromium-browser || which chromium || which google-chrome)"
```

Verify: `node -e "const p = require('puppeteer'); p.launch().then(b => b.close()).then(() => console.log('OK'))"`.

---

## Runtime Problems

### `[error] <slug>: opencode runner requires --opencode-config`

You forgot `--opencode-config` or used a relative path. The runner enforces absolute paths because opencode silently falls back to `~/.config/opencode/opencode.json` for relative ones.

```bash
python3 scripts/run_benchmark.py --model <slug> \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"
```

### Benchmark hangs and never produces output

Most likely a stale `opencode` process holds the SQLite DB lock. The runner kills these proactively, but if you Ctrl-C mid-run you may have stragglers.

```bash
pkill -f opencode
pkill -f codex
ls -la ~/.local/share/opencode/opencode.db*  # check for stale .db-shm or .db-wal
```

Then retry the benchmark.

### Runner returns `status=timeout`

The model exceeded `--timeout-minutes` (default 90). Increase it for slow local models:

```bash
python3 scripts/run_benchmark.py --model <slug> --timeout-minutes 180 --opencode-config ...
```

### Phase 2 silently does nothing

Phase 2 only runs when `enable_followup: true` for the model AND phase 1 returned `completed` or `completed_with_errors`. Check `result.json["phases"]` — if there's only one entry, phase 2 was skipped.

### `mix phx.server` boots but `analyze_results_runtime.py` records `ok: false`

The HTTP poll uses port discovery in 4000–4099, but Phoenix may be configured to bind only to a specific port. Check `results/<slug>/runtime/phx_server.log`. Force a port:

```bash
cd results/<slug>/project && PORT=4042 mix phx.server
```

---

## Configuration Problems

### `ANTHROPIC_API_KEY not set` even after `export`

The export only applies to the current shell. Subprocesses inherit env, but if you ran `export` in a shell different from the one running `run_audit.py`, that's the issue. Verify:

```bash
python3 -c "import os; print('set' if os.environ.get('ANTHROPIC_API_KEY') else 'unset')"
```

If unset, add the export to `~/.bashrc` or `~/.zshrc` and reload.

### Auditor produces `tier=D` but the project looks fine

Check `audit.json["scores"]["library_api_correctness"]` — if it's capped (`capped_library_api_correctness: true`), the verifier disagreed with the judge. Look at `verifier_discrepancies` to see which symbol claim was wrong.

### `audit.json["judge_raw_response"]` shows the judge wrote markdown despite the prompt

Some judges (especially the smaller ones) leak fences. The parser tolerates one ` ```json ... ``` ` fence. If the response has more (preamble, multiple fences, trailing notes), the parser fails with "judge returned invalid JSON". Switch to a more reliable judge:

```bash
python3 scripts/run_audit.py --model <slug> --re-audit --judge claude_opus_4_7
```

### `lib_source/langchain-x.y.z/` is empty after fetch

The hex tarball uses a nested format (`langchain-x.y.z.tar` contains `contents.tar.gz`). If the fetch script broke mid-way:

```bash
rm -rf lib_source/langchain-*
./scripts/fetch_lib_source.sh
ls lib_source/langchain-*/lib/  # should list .ex files
```

### `config/models.json` parses but a slug isn't selected

Default selection skips `skip_by_default: true`. Use `--include-skipped` or pass the slug explicitly via `--model`.

---

## Audit Problems

### Verifier reports `"symbol IS present in lib_source — judge wrongly flagged hallucination"`

The judge said something is hallucinated, but the verifier found it in `lib_source/`. This is a judge error. The score gets capped. To investigate:

```bash
grep -rn "<symbol_in_question>" lib_source/langchain-*/lib/
grep -rn "<symbol_in_question>" results/<slug>/project/
```

If the symbol IS in `lib_source/`, update the rubric in `prompts/audit_prompt.txt` to call out the false-positive risk for that specific symbol, and re-audit.

### Verifier reports `"symbol not found in lib_source"`

The judge claimed the symbol exists and the candidate uses it correctly, but the verifier couldn't find it. Two possibilities:

1. **The symbol was removed in the pinned LangChain.ex version** but the judge thinks it's canonical. Check `mix.exs` in `lib_source/` for the version, then check the LangChain.ex changelog.
2. **The grep is too strict.** The verifier searches for `Module.function` and the function name alone. If the symbol is something like `Module.A.B.function`, you may need to update `verify_api_claims()` to widen the grep.

### `verifier_discrepancies` is empty but the score still feels wrong

The score is the judge's product. The verifier only caps when claims disagree with `lib_source/`. If you think the rubric weights are off, edit `config/auditor.json` `rubric_weights` and bump `auditor.SCHEMA_VERSION`.

---

## Cost Problems

### Audit suite blew through the budget unexpectedly

Check `config/auditor.json` `judge_models[<your_judge>].approx_cost_per_audit_usd`. The budget enforcement uses live token counts, not the approximation, so an audit of a very large project (lots of files) can cost more than expected. Pass `--audit-judge-budget-usd` explicitly to override the config default.

### Total cost in `result.json` is 0 but I clearly used tokens

The runner extracts cost best-effort from NDJSON events. opencode emits per-step usage; codex emits a final `result` event; claude -p emits both. If the runner can't find either, `total_cost_usd` is 0. Fall back to:

```bash
python3 -c "
import json
r = json.load(open('results/<slug>/result.json'))
u = r['usage_total']
p = json.load(open('config/pricing.json'))[r.get('model_id', '<id>')]
cost = u['input_tokens']/1e6 * p['input_per_mtok'] + u['output_tokens']/1e6 * p['output_per_mtok']
print(f'estimated: \${cost:.4f}')
"
```

---

## Getting Help

If your problem isn't listed:

1. Search [existing issues](https://github.com/marciohideaki/llm-coding-arena/issues?q=).
2. Check [discussions](https://github.com/marciohideaki/llm-coding-arena/discussions).
3. [File a bug](https://github.com/marciohideaki/llm-coding-arena/issues/new?template=bug_report.md) with:
   - The exact command you ran.
   - The full `result.json` or `audit.json` (redact API keys — you'll see `${OPENROUTER_API_KEY}` patterns; never paste actual keys).
   - The relevant log files from `results/<slug>/`.
   - Your Python version, opencode version, and OS.
