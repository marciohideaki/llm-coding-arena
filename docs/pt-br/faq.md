# FAQ

## Começando

### Por que Elixir + Phoenix LiveView?

Duas razões. Primeiro, a stack força raciocínio real de framework: modelos precisam combinar Elixir, convenções OTP, Phoenix LiveView 1.7+, Docker, testes e uma biblioteca-alvo pequena. Segundo, LangChain.ex 0.3 é um alvo forte de hallucination porque o namespace LangChain é disputado por três ecossistemas (Python, JS, Elixir).

### Preciso ter Elixir instalado pra ler o output do auditor?

Não. Você só precisa de Elixir + Docker + Node para `scripts/analyze_results_runtime.py` (que boota cada app gerado). O runner do benchmark e o auditor funcionam só com Python 3.10+ e o SDK Anthropic.

### Preciso de acesso à API Anthropic?

Apenas para o juiz default (Claude Opus 4.7). Você pode trocar de juiz em `config/auditor.json`. Alternativas atuais: Claude Haiku 4.5 (~$0.02 por audit) e GPT 5.5 via Codex CLI.

## Uso

### Como adicionar um novo modelo ao benchmark?

Adicione entry em `config/models.json`:

```json
{
  "slug": "meu_novo_modelo",
  "id": "openrouter/vendor/model-name",
  "label": "Vendor Model X",
  "provider": "openrouter",
  "runner_type": "opencode",
  "enable_followup": true,
  "selection_reason": "Por que esse modelo merece um slot."
}
```

Depois rode `python3 scripts/run_benchmark.py --model meu_novo_modelo --opencode-config <abs path>`.

### Como mudar o juiz após uma sweep do benchmark?

```bash
python3 scripts/run_audit.py --all --re-audit --judge claude_haiku_4_5
```

Re-audita tudo em `results/` com novo juiz. As runs do benchmark em si não são re-executadas.

### Como capar o custo do audit?

```bash
python3 scripts/run_audit.py --all --audit-judge-budget-usd 5
```

Auditor rastreia custo cumulativo e aborta antes de cruzar o cap.

### Posso rodar só Fase 1 (pular validação)?

Sim — `enable_followup: false` em `config/models.json` para aquele modelo.

### Posso usar este benchmark pra algo além de Elixir + Phoenix?

Não sem reescrever `prompts/benchmark_prompt.txt`, `prompts/audit_prompt.txt`, listas canônicas/hallucination em `config/auditor.json`, e validator runtime. Arquitetura suporta (rubric weights e mecanismo verifier são domain-agnostic), mas o brief é Elixir-shaped agora. Briefs custom estão no roadmap 0.5.0.

## Configuração

### Onde configuro a base URL OpenRouter ou API key?

Harness lê `OPENROUTER_API_KEY` do environment. opencode handle base URL via `~/.config/opencode/opencode.json`. Para o pattern deepclaude, ver `config/claude_code_models.json` `env_overrides`.

### Por que opencode precisa de path absoluto pro config?

opencode-the-CLI silenciosamente usa fallback `~/.config/opencode/opencode.json` quando recebe path relativo. Passamos absoluto pra isolar runs do home config.

### O que é `prompt_sha256` e por que importa?

Hash dos bytes exatos do prompt usado. Mudou prompt → hash mudou → runs antigas têm hash diferente. Comparar entre hashes é comparar benchmarks diferentes.

### O que é `lib_source/VERSION` e por que importa?

Pin de qual versão LangChain.ex o verifier trata como ground truth. Quando bumpa: re-fetch snapshot, bumpa `auditor.SCHEMA_VERSION`, re-audita. Audits scoreadas contra `VERSION`s diferentes não são diretamente comparáveis.

## Solução de problemas

### Auditor errou com "ANTHROPIC_API_KEY not set"

Exporte: `export ANTHROPIC_API_KEY="sk-ant-..."`. Para debugar sem leak:

```bash
python3 -c "import os; print('set' if os.environ.get('ANTHROPIC_API_KEY') else 'unset')"
```

### Auditor errou com "judge returned invalid JSON"

Juiz embrulhou output em fence markdown ou adicionou preâmbulo. Parser tolera 1 fence; mais que isso falha. Olhar `audit.json["judge_raw_response"]`. Causas comuns: juiz pequeno demais (Haiku falha schema às vezes), prompt audit editado mas exemplo schema desatualizado, projeto grande demais e juiz truncou.

### `result.json` existe mas `total_cost_usd` é 0

Runner não conseguiu extrair cost do stream NDJSON. Extração é best-effort. Fallback: usar `config/pricing.json` × `usage_total`.

### `mix phx.server` falha em bootar

`scripts/analyze_results_runtime.py` tenta primeiro. Se falhar, ver `results/<slug>/runtime/phx_server.log`. Causas: app não compila (Tier C/D), env var faltando, port collision.

## Contribuindo

### Como propor um novo juiz?

PR adicionando entry em `config/auditor.json` `judge_models[]` e (se necessário) adapter em `auditor.py` modelado em `call_judge_anthropic()`. Incluir benchmark curto da confiabilidade do juiz em 3 runs locais conhecidas (1 Tier A, 1 Tier B, 1 Tier C) pra calibração.

### Como propor um novo domínio de brief?

Abrir discussion primeiro — mudar brief toca listas de símbolos do auditor, validator runtime, e set de prompts. Mais provável merge "segundo brief ao lado do existente" do que "substituir o existente".

## Ainda travado?

- 🐛 [Abrir issue](https://github.com/marciohideaki/llm-coding-arena/issues/new)
- 💬 [Discussion](https://github.com/marciohideaki/llm-coding-arena/discussions)
- 📖 [Doc de arquitetura](architecture.md)
