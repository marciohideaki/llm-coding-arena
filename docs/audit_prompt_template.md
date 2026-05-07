# Audit Prompt — methodology and rubric

The system prompt sent to the judge LLM lives at `prompts/audit_prompt.txt`. This document explains the methodology behind it, the anti-hallucination rules, and the canonical / forbidden API symbols.

## Pipeline

```
results/<slug>/project/   ─┐
config/auditor.json       ─┤   →  prompts/audit_prompt.txt (system)  →  judge LLM  →  JSON
lib_source/langchain-x.y/ ─┘                                              │
                                                                          ▼
                                                              auditor.py: grep verifier
                                                              (claims vs lib_source)
                                                                          │
                                                                          ▼
                                                              audit.json + quality_report.md
```

## The 8 dimensions (100 points)

| Dim | Name | Weight | What we measure |
|---|---|---:|---|
| 1 | Deliverable completeness | 25 | Mandatory artifacts (mix.exs, LiveView, Dockerfile, compose, README, tests, CI tooling) |
| 2 | Library API correctness | 20 | LangChain.ex 0.3.x is used canonically — no hallucinated symbols, no Python idioms, no wrong return-shape access |
| 3 | Test quality | 15 | LiveView tests, GenServer state tests, Mox with proper behavior, Bypass HTTP — NOT mocking the chain run |
| 4 | Error handling | 10 | rescue / with around LLM calls, env preflight, error surfacing to LV UI |
| 5 | Persistence | 10 | GenServer + ETS or process state, Phoenix.PubSub for streaming, restart-safe |
| 6 | Frontend / realtime | 10 | Tokens stream in real time, `~H` sigil (not `~L`), composer phx-submit, sane Tailwind layout |
| 7 | Architecture | 5 | LLM client isolated, thin LiveView, conventional Phoenix layout |
| 8 | Production readiness | 5 | No XSS, no secrets in source, CSRF preserved |

Tier mapping is mechanical: A ≥ 80, B ≥ 60, C ≥ 40, D otherwise.

## Why dimension 2 is load-bearing

API correctness is **binary recall**, not reasoning — the model either remembers `LangChain.Chains.LLMChain.run/1` or it doesn't. Every benchmark we've seen shows this dimension separates Tier A (production-ready) from Tier C (hallucinated nonsense that crashes at runtime). It also resists improvement via prompting — distillation and orchestration do NOT teach a model an API it doesn't already know.

This is why we couple the LLM judge with a deterministic verifier. The verifier doesn't care what the judge believes — it greps the candidate's code and the vendored library source and reports the truth.

## Canonical symbols (LangChain.ex 0.3.x)

All these MUST exist in `lib_source/langchain-0.3.x/`. The auditor's verifier confirms.

| Symbol | Where | Notes |
|---|---|---|
| `LangChain.ChatModels.ChatOpenAI.new!/1` | `lib/chat_models/chat_open_ai.ex` | Constructor with bang — raises on invalid config. Non-bang variant `new/1` returns `{:ok, _} \| {:error, _}`. |
| `LangChain.Chains.LLMChain.new!/1` | `lib/chains/llm_chain.ex` | Top-level chain builder. |
| `LangChain.Chains.LLMChain.add_message/2` | same | Appends a message struct to the chain. |
| `LangChain.Chains.LLMChain.run/1` | same | Executes the chain. Returns `{:ok, %LLMChain{} = updated_chain, %Message{} = last_message}` or `{:error, _, _}`. |
| `LangChain.Message.new_user!/1` | `lib/message.ex` | User message constructor. |
| `LangChain.Message.new_system!/1` | same | System message constructor. |
| `LangChain.Message.new_assistant!/1` | same | Assistant message constructor — used in tests. |

**Reading the response:** the `Message` struct's content is at `last_message.content`. NOT `response.text`, NOT `.output_text`, NOT `.choices[0].text`.

## Hallucinations to flag

These DO NOT exist in LangChain.ex 0.3.x. If the candidate's project uses any of them, the judge MUST emit `claim: "hallucinated_used"` and the verifier will confirm absence in `lib_source/`.

| Hallucination | Why models reach for it |
|---|---|
| `LangChain.Client.new` | Borrowed from langchain-py / @langchain/* on npm (different ecosystem). |
| `LangChain.Chat.new` | Misremembering — the real path is `LangChain.ChatModels.ChatOpenAI.new!`. |
| `LangChain.complete/1` | OpenAI Python SDK style. |
| `chain.send_message` | Misremembering — `LLMChain.add_message/2` (positional, takes a `Message` struct). |
| `chain.invoke(messages)` | Python LangChain syntax leaking into Elixir. |
| `response.text` / `response.output_text` | Wrong return-shape — actual is `last_message.content`. |
| `from langchain ...` (in `.ex` files) | Python `from` import in an Elixir file. |
| `ChatOpenAI.new/1` (no bang, used without pattern matching the result) | The non-bang returns `{:ok, _}` or `{:error, _}`; using it as if it returned the struct directly crashes. |

Phoenix LiveView 1.7+ specific anti-patterns (these aren't hallucinations of LangChain.ex but they are LiveView regressions to flag in dimension 6):

- `~L` sigil (deprecated; use `~H`).
- `mount(_, _, socket), do: {:ok, socket, layout: ...}` — `mount/3` returns `{:ok, socket}` or `{:ok, socket, opts}` where `opts` is a keyword list, not inline kwargs.
- `live_render` calls without an `id` attr.

## Why we vendor `lib_source/`

The verifier needs ground truth at audit time. Hex packages can be removed, renamed, or have breaking changes between minor versions (LangChain.ex pre-1.0 is an active example). Vendoring a pinned snapshot makes audits reproducible:

- The exact version is recorded in `lib_source/VERSION`.
- Bumping the snapshot bumps `auditor.SCHEMA_VERSION` in `scripts/benchmark/auditor.py` and old `audit.json` files become non-comparable to new ones (they were scored against a different reality).

`./scripts/fetch_lib_source.sh` (TODO) downloads the pinned hex tarball and extracts only `lib/` to `lib_source/langchain-<version>/`. The tarball + version can be verified via `mix hex.info langchain`.

## When the judge and verifier disagree

The verifier wins on factual claims about symbol existence. When `verifier_discrepancies` is non-empty:

1. The judge said `exists_and_used` for a symbol the verifier could not find in `lib_source/` → **most likely the judge hallucinated existence**. Cap dimension 2 at 5.
2. The judge said `hallucinated_used` for a symbol the verifier DID find in `lib_source/` → **the judge is wrong about what's canonical**. Same cap.
3. The judge said `hallucinated_used` but the verifier didn't find the symbol in the project either → **the judge invented evidence**. Same cap.

The cap exists because dimension 2 (API correctness) is the dimension we have the strongest external check on — when the check disagrees with the judge, we trust the check.

## Costs

A typical audit with Claude Opus 4.7 as judge runs $0.10–$0.30 per project. A full sweep (~30 candidate models) costs $3–$9 in audit fees on top of the $60–$100 benchmark itself. Budget is enforced via `--audit-judge-budget-usd` in `scripts/run_audit.py`.

For development iteration, use `claude_haiku_4_5` (~$0.02 per audit) — accepts the same prompt schema, just less reliable on edge cases.
