# Referência de API

Comandos CLI, schemas de configuração, variáveis de ambiente.

## CLI: `scripts/run_benchmark.py`

| Flag | Default | Descrição |
|---|---|---|
| `--model SLUG` | (none, repetível) | Roda apenas modelo(s) nomeado(s) |
| `--max-runs N` | unlimited | Cap quantos selecionados rodam nesta invocação |
| `--force` | `false` | Re-roda mesmo se `result.json` já existe |
| `--include-skipped` | `false` | Inclui entries `skip_by_default: true` |
| `--timeout-minutes N` | `90` | Timeout por fase. Aumente para modelos locais lentos |
| `--results-dir PATH` | `results` | Onde escrever artefatos |
| `--models-config PATH` | `config/models.json` | Registry alternativo |
| `--prompt PATH` | `prompts/benchmark_prompt.txt` | Prompt fase 1 |
| `--followup-prompt PATH` | `prompts/benchmark_followup_prompt.txt` | Prompt fase 2 |
| `--opencode-config PATH` | (obrigatório p/ opencode) | Path **absoluto** do config opencode |
| `--report-only` | `false` | Skip runs, só rebuild `docs/report.md` |
| `--report-out PATH` | `docs/report.md` | Onde escrever report |

## CLI: `scripts/run_audit.py`

| Flag | Default | Descrição |
|---|---|---|
| `--model SLUG` | (none, repetível) | Audita modelo(s) específico(s) |
| `--all` | `false` | Audita todo `results/<slug>/` que tem `project/` |
| `--judge NAME` | (config default) | Juiz de `config/auditor.json` `judge_models` |
| `--re-audit` | `false` | Sobrescreve `audit.json` existente |
| `--results-dir PATH` | `results` | Onde ler artefatos |
| `--auditor-config PATH` | `config/auditor.json` | Config alternativo |
| `--audit-prompt PATH` | `prompts/audit_prompt.txt` | Template do system prompt |
| `--audit-judge-budget-usd N` | (config default) | Aborta se custo cumulativo exceder |
| `--quality-report PATH` | `docs/quality_report.md` | Onde escrever quality report |

## CLI: `scripts/analyze_results_runtime.py`

| Flag | Default | Descrição |
|---|---|---|
| `--model SLUG` | (none, repetível) | Valida modelo(s) específico(s) |
| `--all` | `false` | Valida todo modelo com `project/` |
| `--results-dir PATH` | `results` | Onde ler artefatos |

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
      "slug": "string (único, vira nome de diretório)",
      "id": "string (provider/vendor/model path)",
      "label": "string (display name)",
      "provider": "string (openrouter|ollama|openai|anthropic|zai|...)",
      "runner_type": "string (opencode|codex|claude — default opencode)",
      "skip_by_default": "boolean (default false)",
      "enable_followup": "boolean",
      "benchmark_context_override": "int? (max ctx em tokens)",
      "codex_reasoning_effort": "string?",
      "env_overrides": { "...": "..." },
      "selection_reason": "string"
    }
  ]
}
```

Semântica `env_overrides`:
- Valores plain são setados no env do subprocess.
- Valores começando com `$` resolvem do env do parent em runtime (mantém secrets fora do JSON).
- Keys começando com `UNSET:` removem variável do env do subprocess.

## Config: `config/auditor.json`

Ver [`docs/en/api-reference.md`](../en/api-reference.md#config-configauditorjson) para schema completo.

## Output: `result.json` e `audit.json`

Schemas completos em [`docs/en/api-reference.md`](../en/api-reference.md#output-schema-resultjson).

## Variáveis de ambiente

| Var | Necessário para | Notas |
|---|---|---|
| `OPENROUTER_API_KEY` | Maioria das runs cloud | Herdada pelo subprocess opencode |
| `ANTHROPIC_API_KEY` | Juiz default | Usado por `auditor.call_judge_anthropic` |
| `OPENAI_API_KEY` | GPT 5.x via Codex | Usado por `codex exec` |
| `OLLAMA_API_KEY` | Modelos Ollama Cloud | Opcional, só pra Ollama hosted |
| `OPENCODE_CONFIG` | Runner opencode | Setada automaticamente do `--opencode-config` |
| `BWRAP_BIN` | Sandboxing | Opcional, integração ai-jail |
| `PUPPETEER_EXECUTABLE_PATH` | Browser probe | Opcional, p/ bypass Chromium bundled |

## Exit codes

| Code | Significado |
|---|---|
| `0` | Tudo OK |
| `2` | Erro de uso CLI |
| `3` | Erro de runtime (fetch/build/audit) |
