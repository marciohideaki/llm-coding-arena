# Começando

Este guia leva você de "clone fresh" até "primeiro benchmark auditado" em ~15 minutos.

## Modos de operação

```mermaid
flowchart LR
    A[Clone fresh] --> B{O que você<br/>quer fazer?}
    B -->|Rodar benchmarks| C[scripts/run_benchmark.py]
    B -->|Re-auditar runs existentes| D[scripts/run_audit.py]
    B -->|Validar boot dos apps gerados| E[scripts/analyze_results_runtime.py]
    C --> F[results/&lt;slug&gt;/result.json]
    F --> D
    D --> G[results/&lt;slug&gt;/audit.json]
    G --> H[docs/quality_report.md]
    F --> E
```

| Modo | Quando usar |
|---|---|
| Benchmark + audit | Primeira rodada; quer um pass end-to-end fresh |
| Apenas audit | Mudou rubrica ou juiz e quer re-pontuar runs completas |
| Validate runtime | Quer saber quais apps gerados realmente bootam em Docker |

## Glossário

| Termo | Definição |
|---|---|
| **slug** | Identificador curto do modelo (ex. `claude_opus_4_7`). Vira nome de diretório em `results/` e argumento `--model`. |
| **brief** | Prompt que define o que pedimos para cada modelo construir. Vive em `prompts/benchmark_prompt.txt`. |
| **runner** | CLI que executa a sessão de coding: `opencode run`, `codex exec`, ou `claude -p`. |
| **fase 1** | Implementação inicial — modelo constrói o app Phoenix do zero. |
| **fase 2** | Continuação de validação — mesma sessão, pede pro modelo bootar e fixar quebras. |
| **judge / juiz** | LLM (default: Claude Opus 4.7) que pontua cada projeto contra a rubrica. |
| **verifier / verificador** | Checador grep determinístico que valida claims de API do juiz contra fonte vendored. |
| **lib_source** | Snapshot vendored da LangChain.ex usado como ground truth (gitignored; populado por `scripts/fetch_lib_source.sh`). |
| **tier** | Bucket A/B/C/D derivado mecanicamente do score total (≥80=A, ≥60=B, ≥40=C, senão D). |
| **deepclaude** | Padrão de rotear o tool loop do Claude Code via endpoint Anthropic-compatible do OpenRouter para modelos não-Anthropic. |

## Pré-requisitos detalhados

```bash
python3 --version    # 3.10+
opencode --version   # default runner
codex --version      # apenas se rodar GPT 5.x
claude --version     # apenas se rodar variantes Claude Code
elixir --version     # 1.17+
docker --version     # 24+
node --version       # 20+
```

## Instalação

```bash
git clone https://github.com/marciohideaki/llm-coding-arena.git
cd llm-coding-arena
python scripts/fetch_lib_source.py   # cross-platform
# ou no Unix: ./scripts/fetch_lib_source.sh
pip install --user anthropic
npm install -g puppeteer    # opcional
export OPENROUTER_API_KEY="sk-or-..."
export ANTHROPIC_API_KEY="sk-ant-..."
```

## Primeira sessão — primeiros 10 minutos

### Passo 1: rodar um modelo barato

```bash
python3 scripts/run_benchmark.py --model deepseek_v4_flash \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"
```

Esperado: ~3-5min, ~$0.01 OpenRouter, `results/deepseek_v4_flash/result.json` + `project/` populado.

### Passo 2: auditar

```bash
python3 scripts/run_audit.py --model deepseek_v4_flash
```

Esperado: ~30s, ~$0.20 Anthropic, `audit.json` escrito, `docs/quality_report.md` atualizado.

### Passo 3: olhar o resultado

```bash
jq '{tier, total, halls: (.api_claims | map(select(.claim == "hallucinated_used")) | map(.symbol))}' \
    results/deepseek_v4_flash/audit.json
```

### Passo 4 (opcional): validar boot

```bash
python3 scripts/analyze_results_runtime.py --model deepseek_v4_flash
```

Roda `mix compile`, `mix phx.server`, `docker build`, `docker compose up`, browser probe. ~5-10min.

## Workflows comuns

| Quando | O que rodar |
|---|---|
| Adicionar novo modelo | Editar `config/models.json`, depois `run_benchmark.py --model <slug>` |
| Re-pontuar com juiz diferente | `run_audit.py --all --re-audit --judge claude_haiku_4_5` |
| Sweep cloud completo | `run_benchmark.py --include-skipped` (atenção: ~$60-100) |
| Cap de custo | `run_audit.py --all --audit-judge-budget-usd 5` |
| Rebuild relatórios sem re-rodar | `run_benchmark.py --report-only && run_audit.py --all` |
| Bumpar pin LangChain.ex | Atualizar `lib_source/VERSION`, rodar `fetch_lib_source.sh`, bumpar `auditor.SCHEMA_VERSION`, `--re-audit` tudo |

## Próximos passos

- [Arquitetura em profundidade](architecture.md)
- [FAQ](faq.md)
- [Solução de problemas](troubleshooting.md)
- [Referência de API](api-reference.md)
