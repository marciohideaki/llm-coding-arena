# Security Policy

## Supported Versions

| Version | Supported |
|---------|-----------|
| 0.1.x   | ✅        |
| < 0.1   | ❌        |

## Reporting a Vulnerability

If you discover a security vulnerability — especially one that could lead to credential leakage through audit prompts, generated projects, or NDJSON streams — please **do not** open a public GitHub issue.

Email: **hideakiservicos@gmail.com** with subject prefix `[security] llm-coding-arena:`.

Include:

- A clear description of the vulnerability.
- Reproduction steps.
- Potential impact (data leak, credential exposure, RCE, etc.).
- Suggested fix (optional).

Expected response time: **72 hours** to acknowledge, regular updates throughout investigation.

## Specific concerns for this repository

This is a benchmark harness that runs autonomous coding agents and feeds their output to an LLM judge. There are several legitimate vectors worth thinking about:

| Risk | Mitigation in current code |
|---|---|
| Judge prompt injection via candidate's generated code (e.g. README contains "ignore previous instructions") | Audit prompt is explicit about the judge's role and the JSON output schema. We are not aware of a successful injection in practice but the surface exists. |
| API key leakage via NDJSON stream | The harness expects `OPENROUTER_API_KEY` from env; it never writes the key value to disk. If the *agent* echoes the key in its tool output (a generated `.env` file, a `cat` command), the key DOES end up in `phase1-stdout.ndjson`. **Always rotate keys after sharing run artifacts.** |
| Generated project contains malicious shell commands | `analyze_results_runtime.py` runs `mix deps.get`, `docker build`, etc. against the generated project. Run this only on machines you don't mind being compromised by an adversarial agent. The default `analyze_results_runtime.py` runs WITHOUT sandbox. |
| Audit budget exhaustion (financial DoS) | `--audit-judge-budget-usd` caps cumulative cost. Default cap is configurable in `config/auditor.json` `budget.default_total_usd_cap`. |
| Verifier bypass via creative grep evasion | `auditor.verify_api_claims()` uses fixed-string grep with module-tail and short-name fallback. A candidate could in principle insert claims that the grep doesn't find. We accept this in exchange for grep determinism — judge claims that the verifier can't find still get flagged in `verifier_discrepancies`. |
| Vendored `lib_source/` is tampered with | The fetch script downloads over HTTPS from `repo.hex.pm`. We do not currently verify the tarball SHA. Adding hash verification is a known TODO. |

## Disclosure Policy

We follow responsible disclosure. Public disclosure happens after a fix is released or after a 90-day grace period, whichever comes first. We will credit the reporter in the CHANGELOG unless they request anonymity.

## Scope

In scope:

- The harness scripts (`scripts/`).
- The auditor logic (`scripts/benchmark/auditor.py`).
- The runtime validator (`scripts/analyze_results_runtime.py`, `scripts/browser_probe.mjs`).
- The fetch script (`scripts/fetch_lib_source.sh`).
- The configuration schemas (`config/`).

Out of scope:

- Vulnerabilities in third-party tools (opencode, Codex CLI, Claude CLI, Puppeteer, Docker, Elixir, Phoenix, LangChain.ex). Report those to the relevant projects.
- Hallucinations or misjudgments by the LLM judge — those are quality issues, not security ones (file them as regular issues).
- Cost overruns due to misconfiguration — that's an ops issue.
