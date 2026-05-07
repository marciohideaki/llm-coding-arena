# Arquitetura

## Visão geral

`llm-coding-arena` tem duas metades que se comunicam via um único contrato de filesystem: `results/<slug>/`. O que uma metade escreve lá, a outra lê.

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
        RP[report.py] --> QR[quality_report.md]
    end
    RF --> RA
    RF --> VV
    AF --> QR
    VF --> RP
```

## Componentes

| Componente | Responsabilidade | Tech |
|---|---|---|
| `run_benchmark.py` | CLI da metade benchmark | Python stdlib |
| `benchmark/runner.py` | Execução de fases, streaming subprocess, parse NDJSON | Python stdlib + subprocess |
| `benchmark/backends.py` | Preflight de servers locais (Ollama / llama-swap) | Python stdlib + urllib |
| `benchmark/config.py` | Loader do registry de modelos, dataclasses | Python stdlib |
| `benchmark/util.py` | JSON I/O, hashing, formatação | Python stdlib |
| `benchmark/report.py` | Agregar `result.json` → `report.md` | Python stdlib |
| `run_audit.py` | CLI da metade audit | Python stdlib |
| `benchmark/auditor.py` | Dispatcher do juiz + verificador grep + checks determinísticos | stdlib + import lazy de `anthropic` |
| `analyze_results_runtime.py` | Bootar apps gerados em Docker + browser probe | stdlib + subprocess + Docker CLI |
| `browser_probe.mjs` | Probe headless Chromium do Phoenix LiveView | Node + Puppeteer |
| `prompts/benchmark_prompt.txt` | O brief — o que pedimos pra cada modelo construir | Texto |
| `prompts/audit_prompt.txt` | A rubrica — schema JSON que o juiz deve produzir | Texto |
| `lib_source/langchain-x.y.z/` | Ground truth vendored para o verificador | Extract do hex tarball |

## Fluxo de dados

```mermaid
sequenceDiagram
    participant U as Usuário
    participant RB as run_benchmark.py
    participant RN as runner.py
    participant OC as opencode/codex/claude
    participant FS as results/&lt;slug&gt;/
    participant RA as run_audit.py
    participant AU as auditor.py
    participant J as Juiz LLM
    participant V as Verificador (grep)
    participant LS as lib_source/

    U->>RB: --model deepseek_v4_flash
    RB->>RN: run_model(slug, ..., prompt fase 1)
    RN->>OC: spawn
    OC-->>RN: stream NDJSON
    RN->>FS: phase1-stdout.ndjson
    RN->>OC: spawn fase 2 (mesma sessão)
    OC-->>RN: stream NDJSON
    RN->>FS: phase2-stdout.ndjson + result.json

    U->>RA: --model deepseek_v4_flash
    RA->>AU: audit_one(slug)
    AU->>FS: read project/
    AU->>LS: extrair sumário de símbolos
    AU->>J: system=audit_prompt + user=tree+arquivos
    J-->>AU: JSON
    AU->>V: grep cada api_claim
    V-->>AU: discrepâncias
    AU->>FS: audit.json
```

## Decisões de design

### 1. Duas metades, um contrato de filesystem

Benchmark não importa auditor. Auditor não importa runner. Compartilham só o esquema de pastas. **Por quê:** permite re-auditar sem re-rodar, validar sem auditar, trocar runner sem mexer auditor. Filesystem-as-API é dumb mas durável.

### 2. Stdlib-only Python (com uma exceção lazy)

Tudo exceto `auditor.call_judge_anthropic()` usa só stdlib. SDK Anthropic importado dentro da função. **Por quê:** portabilidade ops. Qualquer Python 3.10+ roda a metade benchmark; só audit precisa de `pip install anthropic`.

### 3. Juiz + verificador, não juiz sozinho

Auditor nunca confia cego no juiz para claims factuais de API. Cada `api_claim` é grep-checado contra `lib_source/`. Discrepâncias capam o score `library_api_correctness` em 5 e ficam registradas em `verifier_discrepancies`. **Por quê:** correção de API é binary recall, e o failure mode dos juízes é o mesmo dos candidatos — inventam símbolos que "soam certos". Tornamos o juiz accountable a ground truth.

### 4. Source vendored em vez de queries hex live

Auditor lê `lib_source/langchain-x.y.z/` do disco, não da rede. Pin em `lib_source/VERSION`. **Por quê:** reproducibilidade. Run auditada ontem pontua igual hoje, mesmo se hex.pm cair ou maintainer publicar 0.4.0 com breaking changes.

### 5. `prompt_sha256` em `result.json`

Cada `result.json` registra o hash dos bytes exatos do prompt usado. Mudar prompt muda hash; runs antigas deixam de ser comparáveis às novas. **Por quê:** previne drift silencioso.

### 6. Juiz com saída JSON em vez de markdown livre

Juiz recebe instrução de produzir um único documento JSON com schema estrito. Auditor parseia com `json.loads`. **Por quê:** comparação estruturada cross-runs requer saída estruturada.

## Trade-offs

| Escolhemos | Trade-off |
|---|---|
| Um brief, uma library | Não generaliza pra outras tasks sem reescrever `prompts/` + `lib_source/` |
| Filesystem-as-API | Sem dashboard streaming — re-agrega sob demanda |
| Juiz LLM + verificador grep | Mais caro que grep puro; mais barato que revisão humana |
| `lib_source/` pinado | Audits antes/depois de bumpar pin não são diretamente comparáveis |
| `opencode run` como runner default | Herda qualquer bug do opencode |
| Cap `--audit-judge-budget-usd` | Cap rígido pode abortar audit no meio — melhor que conta surpresa |

## Por que não temos banco de dados

SQLite-as-store centralizaria os dados mas acopla runner e auditor no nível do schema. A abordagem flat-file deixa `jq` e `grep` trabalharem direto nos artefatos e permite `tar` ou `git ls-files` sem step de export.
