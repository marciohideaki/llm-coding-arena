<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/banner-dark.png">
    <img src="docs/assets/banner.png" alt="llm-coding-arena banner" width="100%" />
  </picture>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-yellow.svg" alt="License: MIT"></a>
  <img src="https://img.shields.io/badge/python-3.10%2B-blue.svg" alt="Python 3.10+">
  <img src="https://img.shields.io/badge/elixir-1.17%2B-purple.svg" alt="Elixir 1.17+">
  <img src="https://img.shields.io/badge/phoenix-1.7%2B-orange.svg" alt="Phoenix 1.7+">
  <img src="https://img.shields.io/badge/status-bootstrapping-lightgrey.svg" alt="Status">
</p>

<p align="center">
  <strong>Automated assertiveness benchmark for LLM coding agents — without hand-written code reviews.</strong>
</p>

---

## Table of Contents

- [What is llm-coding-arena?](#what-is-llm-coding-arena)
- [What this does, in plain English](#what-this-does-in-plain-english)
- [How it works](#how-it-works)
- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Quick Start](#quick-start)
- [Features](#features)
- [Architecture](#architecture)
- [Why this stack causes hallucination](#why-this-stack-causes-hallucination)
- [Evaluation Focus](#evaluation-focus)
- [Repository layout](#repository-layout)
- [Roadmap](#roadmap)
- [Getting Help](#getting-help)
- [Security](#security)
- [Contributing](#contributing)
- [License](#license)
- [Português (BR)](#português-br)

---

## What is llm-coding-arena?

`llm-coding-arena` is a benchmark harness that asks competing LLM coding agents (Claude Opus, GPT 5.x, Kimi, DeepSeek, Gemini, Grok, etc.) to build the **same** Elixir + Phoenix LiveView chat application from scratch and measures four things automatically:

1. **Wall-clock time** — how long the model needed to finish.
2. **Token consumption** — input, output, cache reads, cache creation.
3. **USD cost** — captured from the runner when available, with a `config/pricing.json` fallback.
4. **Code assertiveness** — a 0–100 score across an 8-dimension rubric, produced by an LLM-as-judge whose claims about the candidate's API usage are then **verified deterministically** by grepping the vendored target library source.

The fourth axis is the key differentiator: quality is not written by hand after the run. The judge emits structured claims, and the verifier checks factual API usage against pinned source code before the final report is generated.

The benchmark brief was deliberately chosen to **trigger hallucination**: Elixir + Phoenix LiveView 1.7+ + the `langchain` hex package compete with three other "LangChain" namespaces (Python, JS) for symbol names that LLMs routinely misremember. The vendored snapshot at `lib_source/langchain-x.y.z/` is the ground truth the verifier uses.

## What this does, in plain English

You can use this repo for at least three concrete things:

1. **Pick the right model for your coding budget.** Run the suite, look at `docs/quality_report.md`, sort by tier, then by cost. Cheapest Tier-A model wins for one-shot greenfield work.

2. **Stress-test a model on a niche library.** The brief targets LangChain.ex 0.3.x — a small, recently-updated Elixir hex package. Models that produce Tier-A code here will likely handle other niche libraries you give them. Models that hallucinate here will hallucinate elsewhere.

3. **Replace hand-written code reviews in any benchmark.** The auditor in `scripts/benchmark/auditor.py` is a pattern: judge produces structured JSON, deterministic checker grep-verifies the judge's factual claims against vendored ground truth. Swap the brief and the `lib_source/` to test any library/framework — the architecture is reusable.

<p align="center">
  <img src="docs/assets/demo.png" alt="Demo: run, audit, verify, and report workflow" width="70%" />
</p>

## How it works

<p align="center">
  <img src="docs/assets/flow-overview.png" alt="Flow overview: benchmark + audit pipeline" width="90%" />
</p>

<details>
<summary>Diagram in text (Mermaid)</summary>

```mermaid
flowchart TD
    A[config/models.json] --> B[scripts/run_benchmark.py]
    B -->|spawn opencode/codex/claude| C[per-model run<br/>results/&lt;slug&gt;/project/]
    C --> D[result.json<br/>status·elapsed·tokens·cost]
    C --> E[scripts/run_audit.py]
    F[lib_source/langchain-0.3.x/] --> E
    E -->|LLM judge| G[audit.json draft<br/>scores · api_claims · tier]
    G -->|deterministic grep verifier| H[audit.json final<br/>+ verifier_discrepancies]
    H --> I[docs/quality_report.md<br/>tier · score · cost · time per model]
```

</details>

The audit step is the load-bearing piece. The judge LLM is configurable (`config/auditor.json`) but never trusted blindly: every API symbol the judge claims exists or doesn't exist gets checked by `grep` against `lib_source/langchain-x.y.z/`. Disagreements cap the API-correctness score and are logged in `audit.json["verifier_discrepancies"]`.

## Prerequisites

| Tool | Version | Required for | Notes |
|---|---:|---|---|
| Python | 3.10+ | Harness + auditor | stdlib only for the runner |
| `opencode` | latest | Default runner | https://github.com/opencode-ai/opencode |
| `codex` (CLI) | latest | GPT 5.x runs | OpenAI Codex CLI |
| `claude` (CLI) | latest | Claude Code runs | claude.ai/code |
| Elixir | 1.17+ | Runtime validation | Validates models' generated apps actually boot |
| Erlang/OTP | 27+ | Runtime validation | Same |
| Docker | 24+ | Runtime validation | `docker build` + `docker compose up` per project |
| Node 20+ + `puppeteer` | latest | Browser probe | `npm i puppeteer` once globally |
| `OPENROUTER_API_KEY` | — | Cloud models | Most models route through OpenRouter |
| `ANTHROPIC_API_KEY` | — | Default judge | Claude Opus 4.7 is the recommended judge |

The harness itself is **stdlib-only Python** — only the auditor's judge dispatcher imports `anthropic` lazily.

## Installation

```bash
# 1. Clone
git clone https://github.com/marciohideaki/llm-coding-arena.git
cd llm-coding-arena

# 2. Vendor the LangChain.ex source (one-time; pinned in lib_source/VERSION)
python scripts/fetch_lib_source.py    # cross-platform
# or on Unix: ./scripts/fetch_lib_source.sh

# 3. Install the only non-stdlib Python dep (judge dispatcher)
pip install --user anthropic

# 4. (Optional) Install puppeteer for the browser probe
npm install -g puppeteer

# 5. Export your API keys
export OPENROUTER_API_KEY="sk-or-..."
export ANTHROPIC_API_KEY="sk-ant-..."
```

## Quick Start

### Windows (run.bat)

A convenience `run.bat` script is provided for Windows. It vendors `lib_source`, runs the benchmark, and audits the result in one step:

```bat
REM Claude Code models (runner: claude -p)
run.bat YOUR_ANTHROPIC_API_KEY claude_code_opus_4_7 config/claude_code_models.json
run.bat YOUR_ANTHROPIC_API_KEY claude_code_opus_sonnet config/claude_code_models.json

REM Claude Code via OpenRouter -> DeepSeek (deepclaude pattern)
set OPENROUTER_API_KEY=sk-or-...
run.bat YOUR_ANTHROPIC_API_KEY claude_code_deepseek_v4_pro_or config/claude_code_models.json
```

### Linux / macOS

```bash
export OPENROUTER_API_KEY="sk-or-..."
export ANTHROPIC_API_KEY="sk-ant-..."
```

#### Runner: opencode (most models)

```bash
# DeepSeek V4 Flash — cheapest smoke test (~$0.01)
python3 scripts/run_benchmark.py --model deepseek_v4_flash \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"

# Claude Opus 4.7 via OpenRouter (~$8-15)
python3 scripts/run_benchmark.py --model claude_opus_4_7 \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"

# Claude Sonnet 4.6 via OpenRouter (~$3-5)
python3 scripts/run_benchmark.py --model claude_sonnet_4_6 \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"

# Kimi K2.6 (~$1-3)
python3 scripts/run_benchmark.py --model kimi_k2_6 \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"

# DeepSeek V4 Pro (~$0.50-2)
python3 scripts/run_benchmark.py --model deepseek_v4_pro \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"

# Gemini 3.1 Pro (~$1-4)
python3 scripts/run_benchmark.py --model gemini_3_1_pro \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"

# Grok 4.3 (~$2-5)
python3 scripts/run_benchmark.py --model grok_4_3 \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"

# Qwen 3.6 Plus (~$0.05)
python3 scripts/run_benchmark.py --model qwen3_6_plus \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"

# MiniMax M2.7 (~$0.50-2)
python3 scripts/run_benchmark.py --model minimax_m2_7 \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"

# GLM 5.1 (Z.ai) (~$0.50-2)
python3 scripts/run_benchmark.py --model glm_5_1 \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"
```

#### Runner: codex (GPT 5.x)

```bash
# GPT 5.5 via Codex CLI (~$10-16, xhigh reasoning)
python3 scripts/run_benchmark.py --model gpt_5_5_codex
```

#### Runner: claude (Claude Code CLI)

```bash
# Claude Code Opus 4.7 — native harness (~$8-15)
python3 scripts/run_benchmark.py --model claude_code_opus_4_7 \
    --models-config config/claude_code_models.json

# Claude Code Opus + Sonnet subagent
python3 scripts/run_benchmark.py --model claude_code_opus_sonnet \
    --models-config config/claude_code_models.json

# Claude Code -> OpenRouter -> DeepSeek V4 Pro (deepclaude)
python3 scripts/run_benchmark.py --model claude_code_deepseek_v4_pro_or \
    --models-config config/claude_code_models.json
```

### Audit and inspect results

```bash
# Audit a single model (judge = Claude Opus 4.7 by default)
python3 scripts/run_audit.py --model deepseek_v4_flash

# Audit all completed runs
python3 scripts/run_audit.py --all

# Audit with a cheaper judge
python3 scripts/run_audit.py --all --judge claude_haiku_4_5

# Re-audit with budget cap
python3 scripts/run_audit.py --all --re-audit --audit-judge-budget-usd 5

# Inspect a single audit
cat results/deepseek_v4_flash/audit.json | jq '{tier, total, halls: (.api_claims | map(select(.claim == "hallucinated_used")) | map(.symbol))}'

# Read the consolidated report
cat docs/quality_report.md
```

### Runtime validation (optional)

```bash
# Boot the generated app, run docker build/compose, browser probe
python3 scripts/analyze_results_runtime.py --model deepseek_v4_flash
python3 scripts/analyze_results_runtime.py --all
```

### Model reference

| Slug | Runner | Provider | Approx. cost | Config file |
|---|---|---|---|---|
| `deepseek_v4_flash` | opencode | OpenRouter | ~$0.01 | models.json |
| `qwen3_6_plus` | opencode | OpenRouter | ~$0.05 | models.json |
| `deepseek_v4_pro` | opencode | OpenRouter | ~$0.50-2 | models.json |
| `minimax_m2_7` | opencode | OpenRouter | ~$0.50-2 | models.json |
| `glm_5_1` | opencode | Z.ai | ~$0.50-2 | models.json |
| `kimi_k2_6` | opencode | OpenRouter | ~$1-3 | models.json |
| `gemini_3_1_pro` | opencode | OpenRouter | ~$1-4 | models.json |
| `grok_4_3` | opencode | OpenRouter | ~$2-5 | models.json |
| `claude_sonnet_4_6` | opencode | OpenRouter | ~$3-5 | models.json |
| `claude_opus_4_7` | opencode | OpenRouter | ~$8-15 | models.json |
| `gpt_5_5_codex` | codex | OpenAI | ~$10-16 | models.json |
| `claude_code_opus_4_7` | claude | Anthropic | ~$8-15 | claude_code_models.json |
| `claude_code_opus_sonnet` | claude | Anthropic | ~$8-15 | claude_code_models.json |
| `claude_code_deepseek_v4_pro_or` | claude | OpenRouter | ~$0.50-2 | claude_code_models.json |

A full cloud sweep (11+ models) runs ~$60–$100 + ~$3–$9 in audit fees. The full plan is in [`docs/en/getting-started.md`](docs/en/getting-started.md).

<p align="center">
  <img src="docs/assets/screenshots/feature-main.png" alt="Sample quality report" width="80%" />
</p>

## Features

| Feature | What it does | Where to look |
|---|---|---|
| Multi-runner harness | Drives `opencode run`, `codex exec`, and `claude -p` from one config | `scripts/benchmark/runner.py` |
| Two-phase prompts | Phase 1 builds the app, Phase 2 boots it (continuation in same session) | `prompts/benchmark_*.txt` |
| Per-model isolation | Each run gets its own workspace + log files | `results/<slug>/project/` |
| LLM-as-judge auditor | Structured JSON output with 8-dimension rubric | `scripts/benchmark/auditor.py` + `prompts/audit_prompt.txt` |
| Deterministic verifier | Greps every API claim against vendored library source | `auditor.verify_api_claims()` |
| Cost capping | `--audit-judge-budget-usd N` aborts before overspending | `scripts/run_audit.py` |
| Runtime validation | Boots Phoenix, runs `docker build` + `docker compose`, browser probe | `scripts/analyze_results_runtime.py` |
| Browser probe | Headless Chromium against the LiveView WebSocket | `scripts/browser_probe.mjs` |
| `env_overrides` (deepclaude) | Routes Claude Code through OpenRouter to non-Anthropic models | `config/claude_code_models.json` |

## Architecture

<p align="center">
  <img src="docs/assets/architecture.png" alt="System architecture" width="90%" />
</p>

<details>
<summary>Diagram in text (Mermaid)</summary>

```mermaid
graph LR
    subgraph "Inputs"
        M[config/models.json]
        P[prompts/benchmark_*.txt]
        L[lib_source/langchain-x.y.z/]
        A[config/auditor.json]
    end
    subgraph "Benchmark half"
        RB[run_benchmark.py]
        RN[benchmark/runner.py]
        BK[benchmark/backends.py]
    end
    subgraph "Audit half"
        RA[run_audit.py]
        AU[benchmark/auditor.py]
    end
    subgraph "Outputs"
        RJ[results/&lt;slug&gt;/result.json]
        AJ[results/&lt;slug&gt;/audit.json]
        QR[docs/quality_report.md]
    end
    M --> RB --> RN --> BK
    P --> RN
    RN --> RJ
    RJ --> RA --> AU
    A --> AU
    L --> AU
    AU --> AJ
    AJ --> QR
    RJ --> QR
```

</details>

The two halves are intentionally decoupled:

- **Benchmark half** runs and produces `result.json`. Doesn't know anything about scoring.
- **Audit half** reads `result.json` + the generated `project/` and produces `audit.json`. Doesn't know how the project was built.

You can re-audit a completed run with a different judge (`--judge claude_haiku_4_5`) or a tightened rubric without re-running the benchmark itself.

## Why this stack causes hallucination

The brief was chosen because each piece **provokes** specific hallucination patterns. The full reasoning lives in the [Plan](#) but the short version:

| Component | Why models err |
|---|---|
| `langchain` hex (LangChain.ex 0.3) | 3 namespaces named "LangChain" (Python, JS, Elixir) — models leak idioms across them |
| Phoenix LiveView 1.7+ | Major API breaks since 0.20 (`~H` vs `~L`, `attr/slot` mandatory, `mount/3` return shape) — older training cutoffs write deprecated code |
| `Req` HTTP client | Replaced HTTPoison/Tesla as idiomatic in 2022 — older muscle memory defaults to the wrong client |
| Elixir + OTP | Smaller training corpus than Ruby/Python/Go — `handle_call/3` ↔ `handle_cast/2` confusion is common |
| `mix release` Dockerfile | Canonical template moves between versions — `MIX_ENV=prod` + `RELEASE_COOKIE` are easy to break |

The vendored `lib_source/langchain-0.3.x/` is what makes detection automatic. When the judge says `LangChain.Client.new` was used, the verifier greps both the candidate's project (confirms the symbol appears) and `lib_source/` (confirms it does NOT exist) — a hallucination is a verified fact, not the judge's opinion.

## Evaluation Focus

| Capability | Why it matters |
|---|---|
| Multi-runner execution | Compares `opencode`, `codex`, and `claude` runs through one normalized artifact schema. |
| Two-phase validation | Separates implementation from boot-and-fix continuation so failures surface in generated code, Docker, and browser behavior. |
| Token / cost / time capture | Makes model quality comparable against real spend and wall-clock latency. |
| **Automated assertiveness scoring** | Replaces manual review with a structured judge rubric and reproducible score output. |
| **Deterministic verifier vs vendored ground truth** | Turns API hallucination detection into a fact check against pinned LangChain.ex source. |
| Real-world greenfield app brief | Forces models to compose Phoenix LiveView, Docker, persistence, tests, and LangChain.ex integration. |
| Niche-library hallucination target | Exercises library recall where namespace collisions are common and costly. |
| Bilingual docs (EN + PT-BR) | Keeps setup, architecture, troubleshooting, and API reference accessible to both audiences. |

## Repository layout

```
config/                     # Model registry, auditor weights, pricing
├── models.json             # 11 cloud models with selection_reason per entry
├── claude_code_models.json # 3 Claude Code variants incl. deepclaude (env_overrides)
├── auditor.json            # Rubric weights + canonical/hallucination symbol lists
└── pricing.json            # Per-MTok rates fallback (when runner doesn't emit cost)

prompts/                    # The brief and the audit rubric
├── benchmark_prompt.txt              # 15 deliverables, explicit anti-hallucination rules
├── benchmark_followup_prompt.txt     # phase 2: boot + docker + compose validation
├── benchmark_prompt_forced_delegation.txt  # planner-must-delegate variant
└── audit_prompt.txt                  # JSON-output rubric for the judge LLM

lib_source/                 # Vendored read-only LangChain.ex source (gitignored)
├── README.md               # how to update the snapshot
├── VERSION                 # the pin (e.g. 0.3.3)
└── langchain-x.y.z/        # extracted by scripts/fetch_lib_source.sh

scripts/
├── run_benchmark.py        # CLI: drive the harness over selected models
├── run_audit.py            # CLI: judge + verifier + quality_report.md aggregator
├── analyze_results_runtime.py  # Boot Phoenix + Docker + browser per project
├── browser_probe.mjs       # Headless Chromium probe of the LiveView WebSocket
├── fetch_lib_source.py     # Cross-platform vendoring of LangChain.ex (Python)
├── fetch_lib_source.sh     # Unix-only vendoring (bash)
├── tests/                  # Unit tests (98 tests, unittest)
└── benchmark/              # Python package
    ├── util.py             # JSON I/O, hashing, formatting
    ├── backends.py         # OllamaBackend, LlamaSwapBackend (preflight: unload/preload/health)
    ├── config.py           # BenchmarkConfig, ModelEntry dataclasses
    ├── runner.py           # Phase exec, stream parsing, RunResult schema
    ├── report.py           # Aggregate result.json + audit.json -> docs/report.md
    └── auditor.py          # Judge dispatcher + grep verifier + deterministic checks

docs/
├── audit_prompt_template.md  # Rubric + anti-hallucination methodology
├── en/                       # English documentation
│   ├── getting-started.md
│   ├── architecture.md
│   ├── faq.md
│   ├── troubleshooting.md
│   └── api-reference.md
├── pt-br/                    # Mirror in Brazilian Portuguese
└── assets/                   # Banners, diagrams, screenshots

results/                    # Per-model run artifacts (gitignored except .gitkeep)
└── <slug>/
    ├── project/            # The generated Phoenix app
    ├── result.json         # Normalized run metadata
    ├── audit.json          # Auditor output (after run_audit.py)
    └── runtime_validation.json  # Boot/Docker/browser results
```

## Roadmap

| Feature | Status | Milestone |
|---|---|---|
| Cloud models scaffold + auditor | ✅ Done | 0.1.0 |
| Phoenix LiveView brief | ✅ Done | 0.1.0 |
| Deterministic grep verifier | ✅ Done | 0.1.0 |
| `--audit-judge-budget-usd` budget cap | ✅ Done | 0.1.0 |
| Local model warmup (Ollama / llama-swap) | 🚧 Stubbed | 0.2.0 |
| Multi-judge cross-validation | 📋 Planned | 0.3.0 |
| Calibration suite vs known local reference runs | 📋 Planned | 0.3.0 |
| HTML report viewer (replace `quality_report.md`) | 📋 Planned | 0.4.0 |
| Custom briefs (swap LangChain.ex → other niche libs) | 📋 Planned | 0.5.0 |
| GitHub Action for nightly runs | 💭 Idea | — |

Legend: ✅ Done · 🚧 In progress · 📋 Planned · 💭 Idea

## Getting Help

- 📖 **Documentation**: [`docs/en/`](docs/en/) (English) · [`docs/pt-br/`](docs/pt-br/) (Português BR)
- 🐛 **Bug reports**: [GitHub Issues](https://github.com/marciohideaki/llm-coding-arena/issues/new?template=bug_report.md)
- 💡 **Feature requests**: [GitHub Issues](https://github.com/marciohideaki/llm-coding-arena/issues/new?template=feature_request.md)
- 💬 **Discussions**: [GitHub Discussions](https://github.com/marciohideaki/llm-coding-arena/discussions)
- 🔐 **Security**: see [SECURITY.md](SECURITY.md)

## Security

If you discover a vulnerability — especially one that could lead to credential leakage through audit prompts or generated projects — please follow the responsible disclosure process in [SECURITY.md](SECURITY.md). Do **not** open a public issue.

## Contributing

Contributions are welcome. Before submitting a PR:

1. Read [CONTRIBUTING.md](CONTRIBUTING.md).
2. Update both `docs/en/` and `docs/pt-br/` if you change documentation.
3. Bump `auditor.SCHEMA_VERSION` if you change the rubric or `lib_source/` pin.
4. Add a CHANGELOG entry.

## License

MIT — see [LICENSE](LICENSE).

---

## Português (BR)

`llm-coding-arena` é um harness de benchmark que pede para diferentes agentes de código LLM (Claude Opus, GPT 5.x, Kimi, DeepSeek, Gemini, Grok, etc.) construírem o **mesmo** aplicativo Elixir + Phoenix LiveView do zero, e mede automaticamente quatro coisas: tempo, tokens, custo em USD e **assertividade do código gerado**, via um auditor LLM cujas afirmações sobre uso de API são verificadas deterministicamente por `grep` contra a fonte vendored da biblioteca alvo.

### O que existe de novo aqui

O eixo de assertividade é o diferencial do projeto: a nota de qualidade não é escrita à mão depois da execução. O juiz emite claims estruturadas, e o verificador checa fatos de API contra a fonte pinada antes de gerar o relatório final.

### Por que esta stack causa hallucination

O brief foi escolhido para **provocar** hallucination de propósito:

- `langchain` hex (LangChain.ex 0.3) — três projetos disputam o nome "LangChain" (Python, JS, Elixir). Modelos misturam idiomas.
- Phoenix LiveView 1.7+ — quebrou forte com 0.20 (`~H` vs `~L`, `attr/slot`, retorno de `mount/3`).
- Elixir + OTP têm muito menos cobertura em training data que Ruby/Python/Go.

O `lib_source/langchain-0.3.x/` é o que torna a detecção automática: quando o juiz diz que `LangChain.Client.new` foi usado, o verificador faz `grep` no projeto candidato (confirma que o símbolo aparece) e em `lib_source/` (confirma que não existe na biblioteca real). Hallucination vira fato verificado, não opinião do juiz.

### Início rápido

```bash
git clone https://github.com/marciohideaki/llm-coding-arena.git
cd llm-coding-arena
python scripts/fetch_lib_source.py   # cross-platform (ou ./scripts/fetch_lib_source.sh no Unix)
pip install --user anthropic
export OPENROUTER_API_KEY="sk-or-..."
export ANTHROPIC_API_KEY="sk-ant-..."

# Runner opencode (maioria dos modelos, precisa de OPENROUTER_API_KEY)
python3 scripts/run_benchmark.py --model deepseek_v4_flash \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"

# Runner claude (Claude Code CLI, precisa de ANTHROPIC_API_KEY)
python3 scripts/run_benchmark.py --model claude_code_opus_4_7 \
    --models-config config/claude_code_models.json

# Auditar resultado
python3 scripts/run_audit.py --model deepseek_v4_flash
cat docs/quality_report.md
```

No **Windows**, use o script `run.bat`:
```bat
run.bat SUA_ANTHROPIC_API_KEY claude_code_opus_4_7 config/claude_code_models.json
```

### Documentação completa em PT-BR

- 🚀 [Começando](docs/pt-br/getting-started.md)
- 🏗️ [Arquitetura](docs/pt-br/architecture.md)
- ❓ [FAQ](docs/pt-br/faq.md)
- 🔧 [Solução de problemas](docs/pt-br/troubleshooting.md)
- 📖 [Referência de API](docs/pt-br/api-reference.md)

### Licença

Licença **MIT** — veja [LICENSE](LICENSE).
