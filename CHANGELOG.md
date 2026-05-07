# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- (nothing yet)

## [0.1.0] — 2026-05-07

### Added
- Initial scaffold with two-half architecture (benchmark + audit) decoupled via filesystem contract `results/<slug>/`.
- `scripts/run_benchmark.py` — multi-runner CLI driving `opencode run`, `codex exec`, and `claude -p`.
- `scripts/run_audit.py` — LLM-as-judge auditor with deterministic grep verifier against vendored library source.
- `scripts/benchmark/auditor.py` — judge dispatcher, JSON parser, grep-based API claim verifier, deterministic checks, score capping on verifier discrepancy.
- `scripts/analyze_results_runtime.py` — boots each generated Phoenix project, runs `docker build`, `docker compose up`, headless browser probe.
- `scripts/browser_probe.mjs` — Puppeteer probe of Phoenix LiveView WebSocket (composer submit + screenshots).
- `scripts/fetch_lib_source.sh` — vendors the LangChain.ex hex package source pinned by `lib_source/VERSION`.
- `prompts/benchmark_prompt.txt` — Phoenix LiveView + LangChain.ex 0.3 brief with 15 deliverables and explicit anti-hallucination rules.
- `prompts/benchmark_followup_prompt.txt` — phase 2 validation prompt (boot + Docker + browser).
- `prompts/audit_prompt.txt` — judge system prompt with strict JSON output schema.
- `config/models.json` — 11 cloud models pre-configured with `selection_reason` per entry.
- `config/claude_code_models.json` — 3 Claude Code variants including deepclaude `env_overrides` pattern.
- `config/auditor.json` — rubric weights, canonical/hallucination symbol lists, judge model registry.
- `config/pricing.json` — fallback per-MTok pricing for cost calculation.
- `docs/audit_prompt_template.md` — methodology documentation for the rubric and anti-hallucination rules.
- `docs/en/` and `docs/pt-br/` — full bilingual documentation set: getting-started, architecture, faq, troubleshooting, api-reference.
- MIT License.
- GitHub issue templates (bug report + feature request) and pull request template.

### Decisions documented
- Independent runner package with normalized `result.json` artifacts for benchmark, audit, validation, and reporting.
- Brief design: Elixir + Phoenix + LangChain.ex chosen to exercise framework reasoning and niche-library API recall.
- Vendored library source is gitignored and fetched on demand; ground truth pin in `lib_source/VERSION`.

[Unreleased]: https://github.com/marciohideaki/llm-coding-arena/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/marciohideaki/llm-coding-arena/releases/tag/v0.1.0
