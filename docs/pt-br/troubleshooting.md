# Solução de problemas

Organizado por domínio. Se não achar seu problema aqui, ver [`docs/pt-br/faq.md`](faq.md), depois [abrir issue](https://github.com/marciohideaki/llm-coding-arena/issues/new?template=bug_report.md).

---

## Problemas de instalação

### `./scripts/fetch_lib_source.sh` falha "no such file or directory"

```bash
chmod +x scripts/fetch_lib_source.sh
./scripts/fetch_lib_source.sh
```

Ou direto: `bash scripts/fetch_lib_source.sh`. Script precisa de `curl` ou `wget` e `tar`.

### `pip install --user anthropic` reporta erro de permissão

Use venv:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install anthropic
```

### `puppeteer` install trava no download Chromium

```bash
PUPPETEER_SKIP_CHROMIUM_DOWNLOAD=true npm install -g puppeteer
export PUPPETEER_EXECUTABLE_PATH="$(which chromium-browser || which chromium || which google-chrome)"
```

---

## Problemas de runtime

### `[error] <slug>: opencode runner requires --opencode-config`

Esqueceu `--opencode-config` ou usou path relativo. Runner exige absoluto porque opencode silenciosamente cai no `~/.config/opencode/opencode.json` em paths relativos.

```bash
python3 scripts/run_benchmark.py --model <slug> \
    --opencode-config "$(realpath ~/.config/opencode/opencode.json)"
```

### Benchmark trava sem produzir output

Provavelmente processo `opencode` velho segura lock SQLite. Runner mata proativamente, mas Ctrl-C no meio pode deixar zumbi.

```bash
pkill -f opencode
pkill -f codex
```

### Runner retorna `status=timeout`

Modelo passou do `--timeout-minutes` (default 90). Aumentar para modelos locais lentos:

```bash
python3 scripts/run_benchmark.py --model <slug> --timeout-minutes 180 ...
```

### Fase 2 silenciosamente não faz nada

Fase 2 só roda quando `enable_followup: true` E fase 1 retornou `completed`/`completed_with_errors`. Checar `result.json["phases"]`.

### `mix phx.server` boota mas validator marca `ok: false`

HTTP poll usa port discovery 4000-4099, mas Phoenix pode estar bound a port específico. Forçar:

```bash
cd results/<slug>/project && PORT=4042 mix phx.server
```

---

## Problemas de configuração

### `ANTHROPIC_API_KEY not set` mesmo após `export`

Export aplica só ao shell atual. Se exportou em shell diferente daquele que roda `run_audit.py`, é o problema. Verificar:

```bash
python3 -c "import os; print('set' if os.environ.get('ANTHROPIC_API_KEY') else 'unset')"
```

### Auditor produz `tier=D` mas projeto parece bom

Checar `audit.json["scores"]["library_api_correctness"]` — se está capado (`capped_library_api_correctness: true`), verifier discordou do juiz. Olhar `verifier_discrepancies` pra ver qual claim foi errado.

### `lib_source/langchain-x.y.z/` vazio após fetch

Tarball hex usa formato aninhado. Se script quebrou no meio:

```bash
rm -rf lib_source/langchain-*
./scripts/fetch_lib_source.sh
ls lib_source/langchain-*/lib/
```

### `config/models.json` parseia mas slug não é selecionado

Seleção default pula `skip_by_default: true`. Use `--include-skipped` ou passe slug via `--model`.

---

## Problemas de audit

### Verifier reporta `"symbol IS present in lib_source — judge wrongly flagged hallucination"`

Juiz disse algo é hallucinado mas verifier achou em `lib_source/`. Erro do juiz. Score capado. Para investigar:

```bash
grep -rn "<symbol>" lib_source/langchain-*/lib/
grep -rn "<symbol>" results/<slug>/project/
```

### `verifier_discrepancies` vazio mas score parece errado

Score é produto do juiz. Verifier só capa quando claims discordam de `lib_source/`. Se acha que pesos da rubrica estão errados, editar `config/auditor.json` `rubric_weights` e bumpar `auditor.SCHEMA_VERSION`.

---

## Problemas de custo

### Suite audit estourou budget inesperadamente

Checar `config/auditor.json` `judge_models[<juiz>].approx_cost_per_audit_usd`. Enforcement usa contagem live de tokens, não aproximação — audit de projeto grande pode custar mais. Passar `--audit-judge-budget-usd` explícito.

---

## Pedindo ajuda

Se seu problema não está listado:

1. Buscar [issues existentes](https://github.com/marciohideaki/llm-coding-arena/issues?q=).
2. Checar [discussions](https://github.com/marciohideaki/llm-coding-arena/discussions).
3. [Abrir bug](https://github.com/marciohideaki/llm-coding-arena/issues/new?template=bug_report.md) com:
   - Comando exato rodado.
   - `result.json` ou `audit.json` completo (redact API keys).
   - Logs de `results/<slug>/`.
   - Versões Python, opencode, OS.
