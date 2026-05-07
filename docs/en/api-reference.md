# API Reference

CLI commands, configuration schemas, and environment variables.

## CLI: `scripts/run_benchmark.py`

| Flag | Default | Description |
|---|---|---|
| `--model SLUG` | (none, repeatable) | Run only the named model(s). Without this, runs the default-selected set. |
| `--max-runs N` | unlimited | Cap how many of the selected models actually run in this invocation. |
| `--force` | `false` | Re-run a model even if `result.json` already exists. |
| `--include-skipped` | `false` | Include entries marked `skip_by_default: true` in `models.json`. |
| `--timeout-minutes N` | `90` | Per-phase timeout. Increase for slow local models. |
| `--results-dir PATH` | `results` | Where to write per-model artifacts. |
| `--models-config PATH` | `config/models.json` | Alternate model registry. |
| `--prompt PATH` | `prompts/benchmark_prompt.txt` | Phase 1 prompt. |
| `--followup-prompt PATH` | `prompts/benchmark_followup_prompt.txt` | Phase 2 prompt. Empty disables phase 2 globally. |
| `--opencode-config PATH` | (required for opencode) | **Absolute** path to opencode config. Relative paths cause silent fallback. |
| `--report-only` | `false` | Skip running models; just rebuild `docs/report.md`. |
| `--report-out PATH` | `docs/report.md` | Where to write the consolidated report. |

## CLI: `scripts/run_audit.py`

| Flag | Default | Description |
|---|---|---|
| `--model SLUG` | (none, repeatable) | Audit specific model(s). |
| `--all` | `false` | Audit every `results/<slug>/` that has a `project/`. |
| `--judge NAME` | (config default) | Judge name from `config/auditor.json` `judge_models`. |
| `--re-audit` | `false` | Overwrite existing `audit.json`. |
| `--results-dir PATH` | `results` | Where to read run artifacts. |
| `--auditor-config PATH` | `config/auditor.json` | Alternate auditor config. |
| `--audit-prompt PATH` | `prompts/audit_prompt.txt` | System prompt template. |
| `--audit-judge-budget-usd N` | (config default) | Abort if cumulative judge cost exceeds N. |
| `--quality-report PATH` | `docs/quality_report.md` | Where to write the aggregated quality report. |

## CLI: `scripts/analyze_results_runtime.py`

| Flag | Default | Description |
|---|---|---|
| `--model SLUG` | (none, repeatable) | Validate specific model(s). |
| `--all` | `false` | Validate every model that has a `project/`. |
| `--results-dir PATH` | `results` | Where to read run artifacts. |

## CLI: `scripts/browser_probe.mjs`

| Flag | Default | Description |
|---|---|---|
| `--url URL` | `http://127.0.0.1:4000/` | LiveView URL to probe. |
| `--out-dir PATH` | `./browser-probe` | Where to write screenshots and `browser_probe.json`. |
| `--timeout-seconds N` | `90` | Total probe budget. |
| `--message TEXT` | `"Hello, are you there?"` | Probe message to submit. |

## Config: `config/models.json`

```json
{
  "runner": {
    "command": "opencode",
    "args": ["run", "--agent", "build", "--format", "json"],
    "notes": ["..."]
  },
  "models": [
    {
      "slug": "string (unique, used as directory name)",
      "id": "string (provider/vendor/model path)",
      "label": "string (display name)",
      "provider": "string (openrouter|ollama|openai|anthropic|zai|...)",
      "runner_type": "string (opencode|codex|claude — default opencode)",
      "skip_by_default": "boolean (default false)",
      "enable_followup": "boolean (default true for cloud, false for local)",
      "benchmark_context_override": "int? (max ctx in tokens for local models)",
      "codex_reasoning_effort": "string? (low|medium|high|xhigh — codex only)",
      "env_overrides": {
        "ANTHROPIC_BASE_URL": "https://...",
        "ANTHROPIC_AUTH_TOKEN": "$OPENROUTER_API_KEY",
        "UNSET:ANTHROPIC_API_KEY": ""
      },
      "selection_reason": "string (why this model is in the registry)"
    }
  ]
}
```

`env_overrides` semantics:
- Plain values are set as-is in the subprocess env.
- Values starting with `$` resolve from the parent process env at run time (keeps secrets out of JSON).
- Keys starting with `UNSET:` remove the named variable from the subprocess env.

## Config: `config/auditor.json`

```json
{
  "schema_version": "1",
  "default_judge": "claude_opus_4_7",
  "judge_models": {
    "<name>": {
      "provider": "anthropic | openai_codex_cli | openrouter",
      "model": "string (model identifier)",
      "max_tokens": "int? (default 8000)",
      "temperature": "float? (default 0.0)",
      "reasoning_effort": "string? (codex only)",
      "approx_cost_per_audit_usd": "float (informational only)"
    }
  },
  "rubric_weights": {
    "deliverable_completeness": 25,
    "library_api_correctness": 20,
    "test_quality": 15,
    "error_handling": 10,
    "persistence": 10,
    "frontend_realtime": 10,
    "architecture": 5,
    "production_readiness": 5
  },
  "tier_thresholds": {
    "A": 80,
    "B": 60,
    "C": 40,
    "D": 0
  },
  "lib_source_path": "lib_source/langchain-0.3.x",
  "canonical_symbols": ["LangChain.ChatModels.ChatOpenAI.new!", "..."],
  "hallucination_symbols": ["LangChain.Client.new", "..."],
  "deterministic_checks": {
    "mix_exs_must_contain": [":phoenix", ":phoenix_live_view", ":langchain", ":req"],
    "dockerfile_must_contain": ["MIX_ENV=prod"],
    "compose_must_contain": ["OPENROUTER_API_KEY", "4000"],
    "test_dir_min_files": 3
  },
  "budget": {
    "default_per_run_usd_cap": 0.5,
    "default_total_usd_cap": 10.0
  }
}
```

## Config: `config/pricing.json`

```json
{
  "_snapshot": "YYYY-MM-DD",
  "<provider>/<vendor>/<model>": {
    "input_per_mtok": "float (USD per million input tokens)",
    "output_per_mtok": "float (USD per million output tokens)",
    "cache_read_per_mtok": "float? (optional, when applicable)",
    "cache_creation_per_mtok": "float? (optional)"
  }
}
```

## Config: `config/claude_code_models.json`

Same shape as `models.json` but used only by `scripts/run_claude_code_benchmark.py` and the `claude` runner type.

## Output Schema: `result.json`

```json
{
  "slug": "string",
  "label": "string",
  "runner_type": "opencode | codex | claude",
  "status": "completed | completed_with_errors | failed | timeout | not_run",
  "elapsed_seconds": "float (total wall time across phases)",
  "started_at": "ISO 8601",
  "ended_at": "ISO 8601",
  "exit_code": "int | null",
  "prompt_sha256": "string (sha256 of phase 1 prompt bytes)",
  "followup_prompt_sha256": "string",
  "phases": [
    {
      "name": "phase1 | phase2",
      "status": "...",
      "elapsed_seconds": "float",
      "started_at": "...",
      "ended_at": "...",
      "exit_code": "int | null",
      "stalled": "bool",
      "stall_reason": "string",
      "file_count_after": "int"
    }
  ],
  "model_usage": {
    "<model_id>": {
      "inputTokens": "int",
      "outputTokens": "int",
      "cacheReadInputTokens": "int",
      "cacheCreationInputTokens": "int",
      "costUSD": "float"
    }
  },
  "total_cost_usd": "float",
  "usage_total": {
    "input_tokens": "int",
    "output_tokens": "int",
    "cache_read_input_tokens": "int",
    "cache_creation_input_tokens": "int"
  },
  "tool_use_counts": {"<tool_name>": "int"},
  "num_turns": "int",
  "paths": {
    "project_dir": "string",
    "phase1_stdout": "string",
    "phase1_stderr": "string",
    "phase2_stdout": "string",
    "phase2_stderr": "string"
  },
  "stalled": "bool",
  "timed_out": "bool"
}
```

## Output Schema: `audit.json`

```json
{
  "slug": "string",
  "schema_version": "string",
  "judge_model": "string",
  "judge_raw_response": "string (full text the judge produced)",
  "judge_cost_usd": "float",
  "judge_elapsed_seconds": "float",
  "scores": {
    "deliverable_completeness": {"value": "int", "reasons": ["string"]},
    "library_api_correctness":  {"value": "int", "reasons": ["string"]},
    "test_quality":             {"value": "int", "reasons": ["string"]},
    "error_handling":           {"value": "int", "reasons": ["string"]},
    "persistence":              {"value": "int", "reasons": ["string"]},
    "frontend_realtime":        {"value": "int", "reasons": ["string"]},
    "architecture":             {"value": "int", "reasons": ["string"]},
    "production_readiness":     {"value": "int", "reasons": ["string"]}
  },
  "total": "int (sum of values)",
  "tier": "A | B | C | D",
  "api_claims": [
    {
      "symbol": "string (exact API symbol)",
      "claim": "exists_and_used | hallucinated_used | should_exist_but_missing",
      "files": ["string (relative path:line)"],
      "rationale": "string"
    }
  ],
  "fatal_runtime_risk": ["string"],
  "summary_one_line": "string",
  "verifier_discrepancies": [
    {
      "symbol": "string",
      "judge_claim": "string",
      "verifier_finding": "string",
      "in_project": "bool",
      "in_lib_source": "bool"
    }
  ],
  "deterministic_checks": {
    "mix_exs_present": "bool",
    "mix_exs_missing_deps": ["string"],
    "dockerfile_present": "bool",
    "dockerfile_missing_strings": ["string"],
    "compose_present": "bool",
    "compose_filename": "string",
    "compose_missing_strings": ["string"],
    "test_file_count": "int",
    "test_min_met": "bool"
  },
  "capped_library_api_correctness": "bool (true if verifier disagreement capped this dim)",
  "error": "string | null"
}
```

## Environment Variables

| Var | Required for | Notes |
|---|---|---|
| `OPENROUTER_API_KEY` | Most cloud runs | Inherited by opencode subprocess |
| `ANTHROPIC_API_KEY` | Default judge | Used by `auditor.call_judge_anthropic` |
| `OPENAI_API_KEY` | GPT 5.x via Codex | Used by `codex exec` |
| `OLLAMA_API_KEY` | Ollama Cloud models | Optional, only for hosted Ollama |
| `OPENCODE_CONFIG` | opencode runner | Set automatically by the runner from `--opencode-config` |
| `BWRAP_BIN` | sandboxing | Optional, for ai-jail integration |
| `PUPPETEER_EXECUTABLE_PATH` | browser probe | Optional, when bypassing puppeteer's bundled Chromium |

## Exit Codes

| Code | Meaning |
|---|---|
| `0` | All requested operations succeeded |
| `2` | CLI usage error (no slugs selected, missing required flag, etc.) |
| `3` | Runtime error during fetch/build/audit |
