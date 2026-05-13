# Análise do Benchmark — Rodada 1

**Data:** 2026-05-12/13
**SHA256 do Prompt:** `032a8f6b`
**Brief:** App de chat em Elixir + Phoenix LiveView 1.7+ + LangChain.ex 0.3.x com streaming, estado por sessão, Docker e testes.
**Juiz:** Claude Opus 4.7 (temperature 0.0) + verificador determinístico via grep contra `lib_source/langchain-0.3.3/`.
**Modelos testados:** 6

---

## Tabela Resumo

| # | Modelo | Runner | Status | Tempo | Custo (US$) | Tier | Nota | Arquivos | Turnos |
|---|---|---|---|---:|---:|:---:|---:|---:|---:|
| 1 | Claude Sonnet 4.6 | opencode | concluído | 18m16s | US$ 4,90 | **A** | **83** | 43 | 139 |
| 2 | Claude Opus 4.7 | opencode | concluído | 41m28s | US$ 13,58 | **A** | **83** | 48 | 206 |
| 3 | GPT 5.5 (Codex, xhigh) | codex | timeout (90m) | 90m00s | US$ 14,16* | **B** | **79** | 45 | n/a |
| 4 | Gemini 3.1 Pro | opencode | timeout (114m) | 114m22s | US$ 0,93 | D | 21 | 811 | 89 |
| 5 | DeepSeek V4 Flash | opencode | concluído | 5m42s | US$ 0,09 | D | 19 | 41 | 30 |
| 6 | Kimi K2.6 | opencode | concluído | 9m07s | US$ 0,13 | D | 15 | 39 | 17 |

> \* O custo do GPT 5.5 foi extraído do painel da API da OpenAI (US$ 14,16). O stream JSONL do Codex CLI não emite campos de custo por requisição; o valor reportado pelo harness foi preenchido manualmente a partir dos dados de cobrança.

---

## Detalhamento da Rubrica (por dimensão, máximo entre parênteses)

| Dimensão (máx.) | Sonnet 4.6 | Opus 4.7 | GPT 5.5 | Gemini 3.1 | DS V4 Flash | Kimi K2.6 |
|---|---:|---:|---:|---:|---:|---:|
| Completude do Entregável (25) | **25** | **25** | 23 | 6 | 6 | 6 |
| Correção de API da Biblioteca (20) | 5* | 5* | 5* | 5* | 0 | 0 |
| Qualidade dos Testes (15) | **14** | **14** | 13 | 0 | 5 | 5 |
| Tratamento de Erros (10) | **9** | **9** | 9 | 3 | 0 | 0 |
| Persistência (10) | **10** | **10** | **10** | 0 | 3 | 0 |
| Frontend Tempo Real (10) | **10** | **10** | 9 | 3 | 1 | 1 |
| Arquitetura (5) | **5** | **5** | **5** | 1 | 2 | 1 |
| Prontidão para Produção (5) | **5** | **5** | **5** | 3 | 2 | 2 |
| **Total** | **83** | **83** | **79** | **21** | **19** | **15** |

> \* A Correção de API da Biblioteca foi limitada a 5 pelo verificador para Sonnet, Opus, GPT 5.5 e Gemini. O juiz atribuiu 18 ao Sonnet, 20 ao Opus, 19 ao GPT e 12 ao Gemini antes do corte. Este é um artefato conhecido: o verificador via grep busca símbolos separados por ponto de forma literal no código-fonte do pacote Hex, mas módulos Elixir definem funções com `def nome_da_funcao` dentro de blocos `defmodule`, de modo que definições válidas são ignoradas.

---

## Análise por Modelo

### 1. Claude Sonnet 4.6 — Tier A (83)

**Perfil de execução:** Completou ambas as fases em 18 minutos — resultado Tier A mais rápido e 2,3x mais veloz que o Opus com 60% menos custo. A Fase 2 levou apenas 4 segundos (o modelo considerou o trabalho concluído).

**Pontos fortes:**
- **Melhor relação custo-desempenho do grupo.** US$ 4,90 para Tier A contra US$ 13,58 do Opus e US$ 14,16 do GPT.
- **Completude perfeita do entregável (25/25).** Todos os artefatos: mix.exs com dependências, LiveView, Tailwind, Sobelow/Credo, Dockerfile, docker-compose, README, testes.
- **Nota idêntica ao Opus.** Mesmo total de 83 com pontuações idênticas por dimensão, sugerindo que a qualidade de código do Sonnet iguala a do Opus neste brief.
- **Uso eficiente de ferramentas.** 139 turnos, padrão pesado de escrita (67) e leitura (53). Bash mínimo (27) — não desperdiçou tempo com detecção de ambiente.

**Pontos fracos:**
- **Fase 2 foi um no-op (4 segundos).** Diferentemente do Opus, o Sonnet não fez auto-revisão nem encontrou bugs. Isso pode significar que o código já estava mais limpo, ou que o Sonnet não se engaja tão profundamente no modo de revisão.
- **Mais discrepâncias no verificador (10 vs 6).** Usou mais superfície da API do LangChain (add_callback, add_messages, MessageDelta, Callbacks.fire), o que gerou mais incompatibilidades no grep.

**Observação-chave:** O Sonnet é o claro vencedor em eficiência. Mesma nota que o Opus em menos da metade do tempo e um terço do custo. A questão é se a auto-revisão omitida deixa bugs latentes que um teste em runtime revelaria.

---

### 2. Claude Opus 4.7 — Tier A (83)

**Perfil de execução:** Completou ambas as fases. A Fase 1 (28m) gerou o scaffold do projeto; a Fase 2 (13m) fez auto-revisão e corrigiu 4 defeitos.

**Pontos fortes:**
- **Autocorreção na Fase 2.** Encontrou e corrigiu: um bug de `phx-update="stream"`, um nome de modelo hardcoded, um caminho de crash onde uma Task de runner falhando deixaria a conversa travada no estado busy, e um runner_ref obsoleto após reset.
- **Comportamento de revisão mais profundo.** 206 turnos com 69 leituras na Fase 2 — revisão genuína, não apenas geração.

**Pontos fracos:**
- **Mais caro no Tier A.** US$ 13,58 — 2,8x o custo do Sonnet pela mesma nota.
- **Mais lento.** 41 minutos contra 18 minutos do Sonnet.

**Observação-chave:** A proposta de valor do Opus é o ciclo de auto-revisão. Os 4 bugs que encontrou na Fase 2 são defeitos reais que apareceriam em runtime. Se isso importa depende de o brief exigir correção em runtime ou apenas qualidade estática.

---

### 3. GPT 5.5 (Codex CLI) — Tier B (79)

**Perfil de execução:** Atingiu timeout aos 90 minutos na Fase 1. Fase 2 não foi tentada. 45 arquivos de alta qualidade.

**Pontos fortes:**
- **Qualidade de código quase Tier A.** 23/25 em completude, 13/13 em testes, 10/10 em persistência, 5/5 em arquitetura e prontidão para produção.
- **Testes HTTP baseados em bypass.** Mais realistas do que apenas Mox — simula respostas HTTP do OpenRouter.
- **Separação arquitetural sólida.** Padrão GenServer com `LLMClient`, `ChatSessions`/`ChatSession`.

**Pontos fracos:**
- **Fricção extrema com o ambiente.** Gastou ~30 minutos tentando detectar elixir, mix, mise, docker, erl, asdf, nix — repetiu o loop de detecção 3 vezes. O sandbox do Codex também causou erros de permissão no git config.
- **Custo mais alto para resultado incompleto.** US$ 14,16 por uma fase contra US$ 4,90 do Sonnet por duas. Os 17,4M tokens de entrada sugerem carregamento pesado de contexto pelo runtime do Codex.
- **Sem Fase 2.** O timeout impediu a auto-revisão.

**Observação-chave:** Se o GPT 5.5 tivesse terminado a tempo, a Fase 2 poderia tê-lo levado ao Tier A. A lacuna está na eficiência de execução, não na qualidade do código.

---

### 4. Gemini 3.1 Pro — Tier D (21)

**Perfil de execução:** Atingiu timeout aos 114 minutos. Gerou 811 arquivos — comportamento claro de loop.

**Pontos fortes:**
- Custo baixo (US$ 0,93). Algum uso correto da API do LangChain.

**Pontos fracos:**
- **811 arquivos (vs ~45 normal).** Re-scaffold e geração duplicada de arquivos.
- **Sem testes (0/15), sem persistência (0/10), sem streaming (3/10).** Requisitos essenciais ausentes.
- **Sem Dockerfile, docker-compose, README.** Artefatos de produção ausentes.
- **Binários avulsos.** Incluiu `elixir.zip` e instalador do Erlang para Windows.

---

### 5. DeepSeek V4 Flash — Tier D (19)

**Perfil de execução:** Mais rápido (5m42s), mais barato (US$ 0,09). Construiu a coisa errada.

**Pontos fortes:**
- Extremamente rápido e barato. Estrutura básica do Phoenix é correta.

**Pontos fracos:**
- **Construiu uma sala de chat multiusuário, não um app de chat com LLM.** Zero integração com LangChain.
- **Zero em correção de API da biblioteca (0/20).** Nenhum código LangChain existe.
- **`CHANGE_ME_SALT` hardcoded.** Preocupação de segurança.

---

### 6. Kimi K2.6 — Tier D (15)

**Perfil de execução:** Concluído em 9 minutos, US$ 0,13. Apenas 17 turnos — engajamento muito superficial com o brief.

**Pontos fortes:**
- Rápido e barato. Testes básicos do Phoenix presentes.

**Pontos fracos:**
- **Mesmo modo de falha que o DeepSeek.** Construiu uma sala de chat com banco de dados, não um app de chat com LLM. Sem dependência do LangChain, sem cliente LLM, sem streaming.
- **Nota mais baixa do grupo (15).** Zero em API da biblioteca, tratamento de erros e persistência.
- **Fase 2 durou 3 segundos.** Não se engajou com o prompt de continuação.

---

## Observações Transversais

### 1. Separação Clara entre Tiers

O grupo se divide em dois:
- **Tier A/B (Sonnet, Opus, GPT 5.5):** Entenderam o brief, usaram LangChain.ex corretamente, construíram a coisa certa. Notas 79-83.
- **Tier D (Gemini, DeepSeek, Kimi):** Falharam nos fundamentos — ou construíram a coisa errada inteiramente ou ignoraram requisitos críticos. Notas 15-21.

Não há resultado Tier C. O brief é binário: os modelos ou entenderam "app de chat com LLM usando LangChain.ex" ou não.

### 2. A Surpresa do Sonnet

O Claude Sonnet 4.6 igualou a nota do Opus com 36% do custo e 44% do tempo. Isso desafia a premissa de que briefs mais difíceis exigem modelos flagship. Para esta tarefa específica, a eficiência de execução do Sonnet o tornou a melhor escolha geral.

### 3. O Corte do Verificador É Ruidoso

Todos os modelos que usaram LangChain.ex corretamente (Sonnet, Opus, GPT, Gemini) foram penalizados em `library_api_correctness`. O verificador via grep precisa de padrões de busca cientes de módulos, não correspondência literal de caminhos com ponto. As notas pré-corte refletem melhor a correção real.

### 4. O Ambiente É um Grande Fator de Confusão

Modelos que tentaram detectar/instalar toolchains (GPT 5.5, Gemini) foram penalizados com tempo desperdiçado. Modelos que simplesmente escreveram arquivos (Sonnet, Opus, DeepSeek, Kimi) foram mais eficientes. Isso favorece a abordagem "escrever e confiar" em vez de "verificar enquanto avança" em uma máquina sem Elixir instalado.

### 5. Fronteira Custo-Qualidade

```
Custo (US$) | Qualidade | Modelo
------------+-----------+------------------
  0,09      |  19 (D)   |  DeepSeek V4 Flash
  0,13      |  15 (D)   |  Kimi K2.6
  0,93      |  21 (D)   |  Gemini 3.1 Pro
  4,90      |  83 (A)   |  Claude Sonnet 4.6  <-- melhor custo-benefício
 13,58      |  83 (A)   |  Claude Opus 4.7
 14,16      |  79 (B)   |  GPT 5.5 Codex
```

O salto de qualidade acontece entre US$ 1 e US$ 5. O Sonnet a US$ 4,90 é o ponto ideal.

### 6. Contagem de Arquivos como Indicador de Saúde

| Modelo | Arquivos | Nota |
|---|---:|---:|
| Kimi | 39 | 15 |
| DeepSeek | 41 | 19 |
| Sonnet | 43 | 83 |
| GPT 5.5 | 45 | 79 |
| Opus | 48 | 83 |
| Gemini | 811 | 21 |

40-50 arquivos é saudável para este brief. 811 é um sinal claro de descontrole.

---

## Recomendações para a Próxima Rodada

1. **Corrigir o padrão de grep do verificador** para buscar `def nome_do_simbolo` dentro do namespace de módulo correto.
2. **Adicionar um circuit breaker por contagem de arquivos** — abortar se um modelo ultrapassar 200 arquivos.
3. **Testar o GPT 5.5 com reasoning `high`** (em vez de `xhigh`) para verificar se ele consegue terminar a tempo com custo menor.
4. **Executar Qwen 3.6 Plus e Grok 4.3** para preencher faixas de preço restantes.
5. **Considerar validação em runtime** (`mix compile`, `mix test`) em uma máquina com Elixir instalado para diferenciar Sonnet e Opus em bugs latentes.
