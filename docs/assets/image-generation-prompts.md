# Image Generation Prompts

This file maps the documentation images and preserves production prompts for future visual asset refreshes.

Reference standard: `/opt/marciohideaki/second-brain-starter` uses visual assets as documentation content, not decoration. Each image explains a workflow, a mental model, or a concrete output state. The same standard should apply here.

## Current Asset Map

| Asset | Size | Used in | Current status | Refresh goal |
|---|---:|---|---|---|
| `banner.png` | 1983x793 | `README.md` top hero | Production artwork present | Branded light-mode hero for the benchmark project |
| `banner-dark.png` | 1983x793 | `README.md` top hero via `<picture>` | Production artwork present | Branded dark-mode hero matching `banner.png` |
| `demo.png` | 1536x1024 | `README.md` "What this does" | Production artwork present | Product demo panel showing run -> audit -> report |
| `flow-overview.png` | 1536x1024 | `README.md` "How it works" | Production artwork present | Main pipeline diagram from model config to quality report |
| `architecture.png` | 1536x1024 | `README.md` "Architecture" | Production artwork present | Two-half architecture with filesystem contract |
| `getting-started-flow.png` | 1536x1024 | `docs/assets/README.md`; intended for onboarding docs | Production artwork present | First-run decision flow for benchmark, audit, and validation |
| `screenshots/feature-main.png` | 1586x992 | `README.md` "Quick Start" | Production artwork present | Realistic quality report screenshot |
| `screenshots/feature-secondary.png` | 1536x1024 | `docs/assets/README.md`; intended for docs/FAQ | Production artwork present | Realistic `audit.json` / verifier discrepancy viewer |

## Visual Direction

- Style: technical, precise, GitHub README friendly, similar documentation richness to `second-brain-starter`.
- Palette: neutral GitHub light/dark surfaces with restrained accents: blue for runners, orange for Phoenix/LiveView, green for verified facts, red only for hallucinations, violet for judge LLM.
- Typography: clean sans-serif, readable at README scale. Do not use tiny labels.
- Layout: diagrams should be self-explanatory when embedded at 800-1000 px wide.
- Avoid: generic AI robots, stock clouds, abstract gradient blobs, fake code that cannot be read, decorative-only graphics.
- Text rule: keep text short inside images. The markdown around the image carries the detailed explanation.

## Prompts

### `docs/assets/banner.png`

Purpose: README hero, light mode.

Prompt:

```text
Create a polished technical README hero banner for an open-source project named "llm-coding-arena".

Canvas: 1983x793 PNG, light mode.

Concept: an automated coding benchmark arena where multiple LLM coding agents compete to build the same Phoenix LiveView + LangChain.ex app, then an auditor verifies hallucinated API claims against vendored source code.

Composition:
- Large title: "llm-coding-arena"
- Subtitle: "Automated assertiveness benchmark for LLM coding agents"
- Left-to-right visual flow: Model Runners -> Phoenix LiveView App -> LLM Judge -> Deterministic Verifier -> Quality Report
- Include small labeled chips for: Claude, GPT, Gemini, DeepSeek, Kimi, Grok
- Include a subtle code/documentation motif: result.json, audit.json, quality_report.md, lib_source/
- Use clean geometric panels and thin connector lines, like a professional systems diagram.

Style:
- GitHub documentation aesthetic, crisp vector-like rendering, high contrast, no photorealism.
- Background #f6f8fa with white panels and dark text.
- Accent colors: blue for runners, orange for Phoenix, violet for judge, green for verified, red for hallucination warnings.
- No logos for proprietary brands, use text labels only.
- No clutter, no tiny unreadable text.
```

Negative prompt:

```text
No robots, no stock-photo people, no fantasy arena, no dense paragraphs, no blurry UI, no fake proprietary logos, no abstract gradient blob background.
```

### `docs/assets/banner-dark.png`

Purpose: README hero, dark mode variant.

Prompt:

```text
Create a dark-mode companion banner for the open-source project "llm-coding-arena".

Canvas: 1983x793 PNG, dark mode.

Use the same layout as the light banner:
Model Runners -> Phoenix LiveView App -> LLM Judge -> Deterministic Verifier -> Quality Report.

Must include:
- Title: "llm-coding-arena"
- Subtitle: "Automated assertiveness benchmark for LLM coding agents"
- Labeled artifacts: result.json, audit.json, quality_report.md, lib_source/
- Small model chips: Claude, GPT, Gemini, DeepSeek, Kimi, Grok

Style:
- Dark GitHub-like background #0d1117, panels #161b22, text #f0f6fc.
- Thin luminous connector lines, restrained accents: blue, orange, violet, green, red.
- Crisp vector-like technical illustration, not photorealistic.
- Match the exact composition of the light banner so the README `<picture>` swap feels consistent.
```

Negative prompt:

```text
No neon cyberpunk excess, no unreadable small labels, no mascot, no proprietary logos, no 3D render, no decorative-only shapes.
```

### `docs/assets/flow-overview.png`

Purpose: main "How it works" diagram in `README.md`.

Prompt:

```text
Create a clean technical flow diagram for the project "llm-coding-arena".

Canvas: 1536x1024 PNG.

Show the full benchmark and audit pipeline:

1. Inputs:
- config/models.json
- prompts/benchmark_prompt.txt
- prompts/benchmark_followup_prompt.txt

2. Runner:
- scripts/run_benchmark.py
- opencode / codex / claude CLI
- phase 1: build app
- phase 2: boot and fix

3. Per-model artifacts:
- results/<slug>/project/
- result.json
- phase stdout/stderr logs

4. Audit:
- scripts/run_audit.py
- LLM judge
- prompts/audit_prompt.txt

5. Deterministic verification:
- grep candidate project
- grep lib_source/langchain-0.3.x/
- verifier_discrepancies

6. Outputs:
- audit.json
- docs/quality_report.md
- tier A/B/C/D
- score, cost, elapsed time

Layout:
- Left-to-right pipeline with grouped swimlanes.
- Use numbered stages and short labels.
- Make the deterministic verifier visually prominent as the trust boundary.
- Include a small callout: "Judge claims are checked against vendored source."

Style:
- GitHub README diagram, flat vector style, light background, high contrast.
- Use icons sparingly: config file, terminal, folder, judge, magnifier, report.
- Keep text readable at 900 px display width.
```

Negative prompt:

```text
No decorative AI faces, no long paragraphs, no low-contrast pastel text, no generic cloud architecture, no microscopic labels.
```

### `docs/assets/architecture.png`

Purpose: architecture section in `README.md` and architecture docs.

Prompt:

```text
Create a system architecture diagram for "llm-coding-arena".

Canvas: 1536x1024 PNG.

Main idea: two decoupled halves connected by one filesystem contract: results/<slug>/.

Diagram structure:
- Left half: Benchmark half
  - scripts/run_benchmark.py
  - benchmark/runner.py
  - benchmark/backends.py
  - model CLIs: opencode, codex, claude
  - writes: project/, result.json, phase logs

- Center contract: results/<slug>/
  - project/
  - result.json
  - audit.json
  - runtime_validation.json
  - phase logs

- Right half: Audit and validation half
  - scripts/run_audit.py
  - benchmark/auditor.py
  - LLM judge
  - deterministic grep verifier
  - lib_source/langchain-0.3.x/
  - analyze_results_runtime.py
  - browser_probe.mjs
  - outputs: quality_report.md

Visual emphasis:
- The benchmark half does not import the auditor.
- The auditor does not import the runner.
- The shared folder is the API.

Style:
- Professional architecture diagram, flat vector style, crisp lines.
- Neutral background with three large zones: Benchmark, Filesystem Contract, Audit + Validate.
- Use color coding but keep it restrained.
- Use short labels only.
```

Negative prompt:

```text
No Kubernetes cluster diagram, no database cylinder as central component, no tiny code blocks, no generic microservices icons, no 3D isometric scene.
```

### `docs/assets/getting-started-flow.png`

Purpose: onboarding decision flow for `docs/en/getting-started.md` and `docs/pt-br/getting-started.md`.

Prompt:

```text
Create an onboarding decision-flow diagram for first-time users of "llm-coding-arena".

Canvas: 1536x1024 PNG.

Show a simple path from fresh clone to first audited benchmark:

Start:
- Fresh clone
- Install prerequisites: Python 3.10+, model CLI, Elixir, Docker, Node optional
- Vendor LangChain.ex source with scripts/fetch_lib_source.sh
- Export API keys

Decision 1: What do you want to do?
- Run benchmark -> scripts/run_benchmark.py --model deepseek_v4_flash
- Audit existing result -> scripts/run_audit.py --model deepseek_v4_flash
- Validate runtime -> scripts/analyze_results_runtime.py --model deepseek_v4_flash

Outputs:
- results/<slug>/result.json
- results/<slug>/audit.json
- docs/quality_report.md
- runtime_validation.json

Include small warning callouts:
- Use absolute --opencode-config path
- Cost-cap audit sweeps
- Re-audit without re-running when only the rubric changes

Style:
- Friendly technical onboarding map, GitHub docs quality.
- Light background, clear flow arrows, readable labels.
- More practical than decorative.
```

Negative prompt:

```text
No marketing funnel, no cartoon characters, no vague roadmap, no unreadable command snippets, no overly dense decision tree.
```

### `docs/assets/demo.png`

Purpose: compact demo panel in `README.md`; can later be replaced by GIF.

Prompt:

```text
Create a compact product demo image for "llm-coding-arena".

Canvas: 800x500 PNG.

Show a realistic documentation-friendly composite of three states:

1. Terminal panel:
   python3 scripts/run_benchmark.py --model deepseek_v4_flash

2. Audit panel:
   python3 scripts/run_audit.py --model deepseek_v4_flash
   tier: C
   score: 52
   hallucinated API symbols: LangChain.Client.new, response.text

3. Report panel:
   docs/quality_report.md
   columns: model, tier, score, cost, elapsed, verifier discrepancies

Include a small footer label:
"Run -> Audit -> Verify -> Report"

Style:
- Realistic but synthetic terminal/report UI.
- Dark terminal on left, light report table on right.
- Crisp text, no tiny unreadable details.
- Should look like a real project screenshot, not a placeholder.
```

Negative prompt:

```text
No fake browser chrome clutter, no full-screen IDE, no unreadable tiny logs, no decorative background, no random code unrelated to Python benchmark commands.
```

### `docs/assets/screenshots/feature-main.png`

Purpose: primary feature screenshot in `README.md` after the Quick Start.

Prompt:

```text
Create a realistic screenshot-style image of the generated `docs/quality_report.md` for "llm-coding-arena".

Canvas: 1280x800 PNG.

The screenshot should show a polished markdown report table with:
- Title: "Quality Report"
- Summary cards: total models audited, Tier A count, average cost, average elapsed time
- Main table columns:
  Model, Runner, Tier, Score, Cost USD, Elapsed, API hallucinations, Verifier discrepancies
- Example rows:
  claude_opus_4_7 | claude | A | 87 | 4.12 | 18m | 0 | 0
  gpt_5_2_high | codex | A | 84 | 3.70 | 21m | 1 | 0
  deepseek_v4_flash | opencode | C | 52 | 0.01 | 4m | 2 | 0
  local_qwen | opencode | D | 31 | 0.00 | 36m | 5 | 2
- Include a small legend explaining tiers A/B/C/D.

Style:
- Looks like a GitHub-rendered markdown document or clean docs page.
- High readability, realistic spacing, no placeholder labels.
- Use color badges for tiers, but keep them accessible.
```

Negative prompt:

```text
No impossible UI widgets, no charts with unreadable axes, no fake browser tabs with unrelated pages, no tiny text.
```

### `docs/assets/screenshots/feature-secondary.png`

Purpose: secondary feature screenshot for auditor/verifier docs.

Prompt:

```text
Create a realistic screenshot-style image showing the auditor verifier workflow for "llm-coding-arena".

Canvas: 1280x800 PNG.

Show a split interface:

Left panel: audit.json excerpt
- tier: "C"
- total: 52
- scores.library_api_correctness.value: 8
- api_claims:
  - symbol: "LangChain.Client.new"
    claim: "hallucinated_used"
  - symbol: "LangChain.ChatModels.ChatOpenAI.new!"
    claim: "correct_used"

Right panel: deterministic verifier results
- Candidate project grep: found LangChain.Client.new
- Vendored lib_source grep: not found
- Discrepancy: hallucination confirmed
- Score cap applied to library_api_correctness

Bottom strip:
"LLM judge proposes claims. Grep verifier checks facts."

Style:
- Technical, realistic, clean dark-code panels.
- Use green check marks for verified existing symbols and red warning markers for hallucinated symbols.
- Text must be legible at 1280x800.
```

Negative prompt:

```text
No scary security dashboard, no random JSON keys, no unrelated Python code, no illegible code wall, no decorative robot imagery.
```

## Additional Rich Documentation Candidates

These images are not required by the current README, but would bring the repo closer to the `second-brain-starter` documentation standard.

| Proposed asset | Suggested location | Purpose |
|---|---|---|
| `docs/assets/auditor-verifier-loop.png` | `docs/en/architecture.md` and `docs/pt-br/architecture.md` | Explain why the LLM judge is not trusted blindly |
| `docs/assets/runtime-validation.png` | `docs/en/troubleshooting.md` | Show Docker, Phoenix boot, and browser probe validation steps |
| `docs/assets/model-registry-map.png` | `docs/en/api-reference.md` | Explain model config, runner type, provider, env overrides, and skip flags |
| `docs/assets/cost-quality-matrix.png` | future `docs/quality_report.md` | Visualize tier vs cost vs elapsed time |

### `docs/assets/auditor-verifier-loop.png`

```text
Create a 1536x1024 technical diagram titled "Auditor + Verifier Loop" for llm-coding-arena.

Show a loop:
Candidate project -> LLM judge -> structured api_claims -> grep candidate project -> grep vendored lib_source -> verifier discrepancies -> final audit.json -> quality_report.md.

Emphasize that the judge produces claims and the verifier checks facts. Include examples of one correct symbol and one hallucinated symbol.

Use a clean GitHub documentation style, readable labels, and restrained colors.
```

### `docs/assets/runtime-validation.png`

```text
Create a 1536x1024 process diagram titled "Runtime Validation" for llm-coding-arena.

Show analyze_results_runtime.py running checks against a generated Phoenix LiveView app:
mix compile -> mix phx.server -> docker build -> docker compose up -> browser_probe.mjs -> runtime_validation.json.

Include output artifacts and failure logs under results/<slug>/runtime/.

Style: practical engineering checklist, not marketing.
```

### `docs/assets/model-registry-map.png`

```text
Create a 1536x1024 technical map of config/models.json for llm-coding-arena.

Show each model entry as a card with slug, provider, runner_type, id, enable_followup, env_overrides, skip_by_default, and selection_reason.

Connect providers to runner CLIs: opencode, codex, claude.

Include an env_overrides example showing ANTHROPIC_BASE_URL and OPENROUTER_API_KEY routing for deepclaude.

Style: clean configuration reference diagram, readable, GitHub docs friendly.
```

### `docs/assets/cost-quality-matrix.png`

```text
Create a 1536x1024 scatterplot-style documentation graphic for llm-coding-arena titled "Cost vs Assertiveness".

X axis: audit + benchmark cost in USD.
Y axis: total assertiveness score.
Bubble size: elapsed time.
Color: tier A/B/C/D.

Use sample labeled points for Claude Opus, GPT high reasoning, DeepSeek Flash, Gemini, Kimi, local Qwen.

Include a note: "Illustrative until real benchmark results are published."

Style: polished report visualization, clean grid, accessible colors, no fake precision.
```

## Replacement Checklist

1. Generate the required eight images first.
2. Preserve exact dimensions listed in `docs/assets/README.md`.
3. Optimize PNGs before commit.
4. Keep `README.md` alt text aligned with the final image content.
5. Add any new optional images only after the markdown section that references them exists.
6. Keep Mermaid fallbacks for flow and architecture diagrams.
