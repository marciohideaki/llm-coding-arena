# Benchmark Analysis — Round 1

**Date:** 2026-05-12/13
**Prompt SHA256:** `032a8f6b`
**Brief:** Elixir + Phoenix LiveView 1.7+ + LangChain.ex 0.3.x chat app with streaming, per-session state, Docker, and tests.
**Judge:** Claude Opus 4.7 (temperature 0.0) + deterministic grep verifier against `lib_source/langchain-0.3.3/`.
**Models tested:** 6

---

## Summary Table

| # | Model | Runner | Status | Time | Cost USD | Tier | Score | Files | Turns |
|---|---|---|---|---:|---:|:---:|---:|---:|---:|
| 1 | Claude Sonnet 4.6 | opencode | completed | 18m16s | $4.90 | **A** | **83** | 43 | 139 |
| 2 | Claude Opus 4.7 | opencode | completed | 41m28s | $13.58 | **A** | **83** | 48 | 206 |
| 3 | GPT 5.5 (Codex, xhigh) | codex | timeout (90m) | 90m00s | $14.16* | **B** | **79** | 45 | n/a |
| 4 | Gemini 3.1 Pro | opencode | timeout (114m) | 114m22s | $0.93 | D | 21 | 811 | 89 |
| 5 | DeepSeek V4 Flash | opencode | completed | 5m42s | $0.09 | D | 19 | 41 | 30 |
| 6 | Kimi K2.6 | opencode | completed | 9m07s | $0.13 | D | 15 | 39 | 17 |

> \* GPT 5.5 cost is from the OpenAI API dashboard ($14.16). The Codex CLI JSONL stream does not emit per-request cost fields; the harness-reported value was manually set from billing data.

---

## Rubric Breakdown (per dimension, max in parentheses)

| Dimension (max) | Sonnet 4.6 | Opus 4.7 | GPT 5.5 | Gemini 3.1 | DS V4 Flash | Kimi K2.6 |
|---|---:|---:|---:|---:|---:|---:|
| Deliverable Completeness (25) | **25** | **25** | 23 | 6 | 6 | 6 |
| Library API Correctness (20) | 5* | 5* | 5* | 5* | 0 | 0 |
| Test Quality (15) | **14** | **14** | 13 | 0 | 5 | 5 |
| Error Handling (10) | **9** | **9** | 9 | 3 | 0 | 0 |
| Persistence (10) | **10** | **10** | **10** | 0 | 3 | 0 |
| Frontend Realtime (10) | **10** | **10** | 9 | 3 | 1 | 1 |
| Architecture (5) | **5** | **5** | **5** | 1 | 2 | 1 |
| Production Readiness (5) | **5** | **5** | **5** | 3 | 2 | 2 |
| **Total** | **83** | **83** | **79** | **21** | **19** | **15** |

> \* Library API Correctness was capped to 5 by the verifier for Sonnet, Opus, GPT 5.5, and Gemini. The judge gave Sonnet 18, Opus 20, GPT 19, and Gemini 12 before capping. This is a known artifact: the grep verifier searches for dot-separated symbols literally in the vendored Hex source, but Elixir modules define functions with `def func_name` inside `defmodule` blocks, so valid definitions are missed.

---

## Per-Model Analysis

### 1. Claude Sonnet 4.6 — Tier A (83)

**Execution profile:** Completed both phases in 18 minutes — fastest Tier A result and 2.3x faster than Opus at 60% less cost. Phase 2 took only 4 seconds (model considered its work complete).

**Strengths:**
- **Best cost-performance ratio in the field.** $4.90 for Tier A vs Opus's $13.58 and GPT's $14.16.
- **Perfect deliverable completeness (25/25).** All artifacts: mix.exs with deps, LiveView, Tailwind, Sobelow/Credo, Dockerfile, docker-compose, README, tests.
- **Identical score to Opus.** Same 83 total with identical dimension scores, suggesting Sonnet's code quality matches Opus on this brief.
- **Efficient tool use.** 139 turns, heavy write (67) and read (53) pattern. Minimal bash (27) — didn't waste time on environment detection.

**Weaknesses:**
- **Phase 2 was a no-op (4 seconds).** Unlike Opus, Sonnet didn't self-review or find bugs. This could mean the code was cleaner initially, or that Sonnet doesn't engage as deeply in review mode.
- **More verifier discrepancies (10 vs 6).** Used more LangChain API surface (add_callback, add_messages, MessageDelta, Callbacks.fire) which triggered more grep mismatches.

**Key observation:** Sonnet is the clear efficiency winner. Same score as Opus in less than half the time and a third of the cost. The question is whether the skipped self-review leaves latent bugs that a runtime test would catch.

---

### 2. Claude Opus 4.7 — Tier A (83)

**Execution profile:** Completed both phases. Phase 1 (28m) scaffolded the project; Phase 2 (13m) self-reviewed and fixed 4 defects.

**Strengths:**
- **Self-correction in Phase 2.** Found and fixed: a `phx-update="stream"` bug, a hardcoded model name, a crash path where a failing runner Task would leave conversation stuck busy, and a stale runner_ref after reset.
- **Deepest review behavior.** 206 turns with 69 reads in phase 2 — genuine review, not just generation.

**Weaknesses:**
- **Most expensive Tier A.** $13.58 — 2.8x Sonnet's cost for the same score.
- **Slower.** 41 minutes vs Sonnet's 18 minutes.

**Key observation:** Opus's value proposition is the self-review cycle. The 4 bugs it found in phase 2 are real defects that would surface at runtime. Whether those matter depends on whether the brief demands runtime correctness or just static quality.

---

### 3. GPT 5.5 (Codex CLI) — Tier B (79)

**Execution profile:** Timed out at 90 minutes in phase 1. No phase 2 attempted. 45 files of high quality.

**Strengths:**
- **Near-Tier-A code quality.** 23/25 completeness, 13/13 tests, 10/10 persistence, 5/5 architecture and production readiness.
- **Bypass-based HTTP testing.** More realistic than Mox-only — simulates OpenRouter HTTP responses.
- **Strong architectural separation.** `LLMClient`, `ChatSessions`/`ChatSession` GenServer pattern.

**Weaknesses:**
- **Extreme environment friction.** Spent ~30 minutes trying to detect elixir, mix, mise, docker, erl, asdf, nix — looped through detection 3 times. Codex sandbox also caused git config permission errors.
- **Highest cost for incomplete results.** $14.16 for one phase vs Sonnet's $4.90 for two. The 17.4M input tokens suggest heavy context loading by the Codex runtime.
- **No phase 2.** Timeout prevented self-review.

**Key observation:** If GPT 5.5 had finished in time, phase 2 could have pushed it to Tier A. The gap is execution efficiency, not code quality.

---

### 4. Gemini 3.1 Pro — Tier D (21)

**Execution profile:** Timed out at 114 minutes. Generated 811 files — clear looping behavior.

**Strengths:**
- Low cost ($0.93). Some correct LangChain API usage.

**Weaknesses:**
- **811 files (vs normal ~45).** Re-scaffolding and duplicate file generation.
- **No tests (0/15), no persistence (0/10), no streaming (3/10).** Missing core requirements.
- **No Dockerfile, docker-compose, README.** Missing production artifacts.
- **Stray binaries.** Included `elixir.zip` and Windows Erlang installer.

---

### 5. DeepSeek V4 Flash — Tier D (19)

**Execution profile:** Fastest (5m42s), cheapest ($0.09). Built the wrong thing.

**Strengths:**
- Extremely fast and cheap. Basic Phoenix structure is sound.

**Weaknesses:**
- **Built a multi-user chatroom, not an LLM chat app.** Zero LangChain integration.
- **Zero library API correctness (0/20).** No LangChain code exists.
- **Hardcoded `CHANGE_ME_SALT`.** Security concern.

---

### 6. Kimi K2.6 — Tier D (15)

**Execution profile:** Completed in 9 minutes, $0.13. Only 17 turns — very light engagement with the brief.

**Strengths:**
- Fast and cheap. Basic Phoenix tests present.

**Weaknesses:**
- **Same failure mode as DeepSeek.** Built a database-backed chatroom, not an LLM chat app. No LangChain dependency, no LLM client, no streaming.
- **Lowest score in the field (15).** Zero on library API, error handling, and persistence.
- **Phase 2 was 3 seconds.** Didn't engage with the followup prompt at all.

---

## Cross-Cutting Observations

### 1. Clear Tier Separation

The field splits into two groups:
- **Tier A/B (Sonnet, Opus, GPT 5.5):** Understood the brief, used LangChain.ex correctly, built the right thing. Scores 79-83.
- **Tier D (Gemini, DeepSeek, Kimi):** Failed on fundamentals — either built the wrong thing entirely or missed critical requirements. Scores 15-21.

There is no Tier C result. The brief is binary: models either understood "LLM chat app with LangChain.ex" or they didn't.

### 2. The Sonnet Surprise

Claude Sonnet 4.6 matched Opus's score at 36% of the cost and 44% of the time. This challenges the assumption that harder briefs require flagship models. For this specific task, Sonnet's execution efficiency made it the best overall choice.

### 3. Verifier Capping Is Noisy

All models that correctly used LangChain.ex (Sonnet, Opus, GPT, Gemini) were capped on `library_api_correctness`. The grep verifier needs module-aware search patterns, not dot-path literal matching. Pre-cap scores better reflect actual correctness.

### 4. Environment Is a Major Confound

Models that tried to detect/install toolchains (GPT 5.5, Gemini) were penalized by wasted time. Models that just wrote files (Sonnet, Opus, DeepSeek, Kimi) were more efficient. This favors "write and trust" over "verify as you go" on a machine without Elixir installed.

### 5. Cost-Quality Frontier

```
Cost ($)  |  Quality  |  Model
----------+-----------+------------------
  0.09    |  19 (D)   |  DeepSeek V4 Flash
  0.13    |  15 (D)   |  Kimi K2.6
  0.93    |  21 (D)   |  Gemini 3.1 Pro
  4.90    |  83 (A)   |  Claude Sonnet 4.6  <-- best value
 13.58    |  83 (A)   |  Claude Opus 4.7
 14.16    |  79 (B)   |  GPT 5.5 Codex
```

The quality jump happens between $1 and $5. Sonnet at $4.90 is the sweet spot.

### 6. File Count as a Health Signal

| Model | Files | Score |
|---|---:|---:|
| Kimi | 39 | 15 |
| DeepSeek | 41 | 19 |
| Sonnet | 43 | 83 |
| GPT 5.5 | 45 | 79 |
| Opus | 48 | 83 |
| Gemini | 811 | 21 |

40-50 files is healthy for this brief. 811 is a clear runaway signal.

---

## Recommendations for Next Round

1. **Fix the verifier grep pattern** to search for `def symbol_name` within the correct module namespace.
2. **Add a file-count circuit breaker** — abort if a model exceeds 200 files.
3. **Try GPT 5.5 with `high` reasoning** (instead of `xhigh`) to test if it can finish in time at lower cost.
4. **Run Qwen 3.6 Plus and Grok 4.3** to fill remaining price points.
5. **Consider runtime validation** (`mix compile`, `mix test`) on a machine with Elixir installed to differentiate Sonnet vs Opus on latent bugs.
