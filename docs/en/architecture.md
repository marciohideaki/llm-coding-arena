# Architecture

## Overview

`llm-coding-arena` has two halves that talk through one filesystem contract: `results/<slug>/`. Anything one half writes there, the other half can read.

```mermaid
graph LR
    subgraph Benchmark
        RB[run_benchmark.py] --> RN[runner.py]
        RN --> RF[result.json]
    end
    subgraph Audit
        RA[run_audit.py] --> AU[auditor.py]
        AU --> AF[audit.json]
    end
    subgraph Validate
        VV[analyze_results_runtime.py] --> VF[runtime_validation.json]
    end
    subgraph Reports
        RP[report.py]
        QR[quality_report.md]
    end
    RF --> RA
    RF --> VV
    RF --> RP
    AF --> RP
    AF --> QR
    VF --> RP
```

## Components

| Component | Responsibility | Tech |
|---|---|---|
| `run_benchmark.py` | CLI entrypoint for the benchmark half | Python stdlib |
| `benchmark/runner.py` | Phase execution, subprocess streaming, NDJSON parsing | Python stdlib + subprocess |
| `benchmark/backends.py` | Local model server preflight (Ollama / llama-swap) | Python stdlib + urllib |
| `benchmark/config.py` | Model registry loader, dataclasses | Python stdlib |
| `benchmark/util.py` | JSON I/O, hashing, formatting | Python stdlib |
| `benchmark/report.py` | Aggregate `result.json` → `report.md` | Python stdlib |
| `run_audit.py` | CLI entrypoint for the audit half | Python stdlib |
| `benchmark/auditor.py` | Judge dispatcher + grep verifier + deterministic checks | Python stdlib + lazy `anthropic` import |
| `analyze_results_runtime.py` | Boot generated apps in Docker + browser probe | Python stdlib + subprocess + Docker CLI |
| `browser_probe.mjs` | Headless Chromium probe of Phoenix LiveView | Node + Puppeteer |
| `prompts/benchmark_prompt.txt` | The brief — what we ask each model to build | Text |
| `prompts/audit_prompt.txt` | The rubric — JSON schema the judge must produce | Text |
| `lib_source/langchain-x.y.z/` | Vendored ground truth for the verifier | Hex tarball extract |

## Data Flow

```mermaid
sequenceDiagram
    participant U as User
    participant RB as run_benchmark.py
    participant RN as runner.py
    participant OC as opencode/codex/claude CLI
    participant FS as results/&lt;slug&gt;/
    participant RA as run_audit.py
    participant AU as auditor.py
    participant J as Judge LLM
    participant V as Verifier (grep)
    participant LS as lib_source/

    U->>RB: --model deepseek_v4_flash
    RB->>RN: run_model(slug, ..., phase 1 prompt)
    RN->>OC: spawn opencode run
    OC-->>RN: stream NDJSON (assistant, usage, ...)
    RN->>FS: write phase1-stdout.ndjson
    RN->>OC: spawn opencode run (phase 2, same session)
    OC-->>RN: stream NDJSON
    RN->>FS: write phase2-stdout.ndjson + result.json

    U->>RA: --model deepseek_v4_flash
    RA->>AU: audit_one(slug)
    AU->>FS: read project/ tree + key files
    AU->>LS: extract symbol summary
    AU->>J: system=audit_prompt + user=tree+files+symbols
    J-->>AU: JSON {scores, api_claims, tier}
    AU->>V: grep each api_claims[].symbol
    V->>FS: search candidate project
    V->>LS: search vendored library
    V-->>AU: discrepancies
    AU->>FS: write audit.json
```

## Design Decisions

### 1. Two halves, one filesystem contract

The benchmark half doesn't import the auditor. The auditor doesn't import the runner. They share only a folder schema:

```
results/<slug>/
├── project/                      # written by runner, read by everyone
├── result.json                   # runner output
├── audit.json                    # auditor output
├── runtime_validation.json       # validator output
├── phase1-stdout.ndjson          # raw stream from runner
├── phase1-stderr.log
├── phase2-stdout.ndjson
└── phase2-stderr.log
```

**Why:** lets you re-audit without re-running, validate without auditing, replace the runner without touching the auditor. Filesystem-as-API is dumb but durable.

### 2. Stdlib-only Python (with one lazy exception)

Everything except `auditor.call_judge_anthropic()` uses only Python's stdlib. The Anthropic SDK is imported inside the function — not at module top — so the runner half remains importable on a stdlib-only Python with no extra deps.

**Why:** ops portability. Anyone with Python 3.10+ can run the benchmark half. Only the audit driver needs `pip install anthropic`.

### 3. Judge + verifier instead of judge alone

The auditor never trusts the judge LLM on factual API claims. Every `api_claim` is grep-checked against the vendored `lib_source/`. Disagreements cap the `library_api_correctness` score and are recorded in `verifier_discrepancies`.

**Why:** API correctness is binary recall, and the failure mode of judges is the same as candidates — they invent symbols that "feel right". We make the judge accountable to ground truth.

### 4. Vendored library source instead of live hex queries

The auditor reads `lib_source/langchain-x.y.z/` from disk, not over the network. The pin is in `lib_source/VERSION`.

**Why:** reproducibility. A run audited yesterday must score the same today even if hex.pm goes down or the LangChain.ex maintainer pushes a breaking 0.4.0.

### 5. `prompt_sha256` in `result.json`

Every `result.json` records the hash of the exact prompt bytes used. Changing the prompt changes the hash; old results are no longer comparable to new ones.

**Why:** prevents silent benchmark drift. If you tweak the brief, the hash mismatch makes that visible and forces a re-run.

### 6. JSON-output judge instead of free-form markdown

The judge is instructed to produce a single JSON document with a strict schema. The auditor parses it with `json.loads`. No markdown, no preamble.

**Why:** structured comparison across runs requires structured output. Free-form markdown is unparsable at scale.

## Constraints & Trade-offs

| We chose | Trade-off |
|---|---|
| One brief, one library | Doesn't generalize to other tasks without rewriting `prompts/` + `lib_source/` |
| Filesystem-as-API | No streaming dashboard — you re-aggregate on demand |
| LLM judge + grep verifier | More expensive than pure-grep; less expensive than human review |
| Pinned `lib_source/` | Audits before/after a pin bump are not directly comparable |
| `opencode run --agent build` as default runner | Inherits any opencode bug (e.g. the historical `reasoning_content` strip for DeepSeek) |
| `--audit-judge-budget-usd` cap | Hard cap may abort an audit mid-sweep — better than surprise bills |

## Why we don't have a database

Sqlite-as-store would centralize the data but couples the runner and auditor at the schema level. The flat-file approach lets `jq` and `grep` work directly against the artifacts and lets you `tar` or `git ls-files` the results without an export step.
