# ChatApp — Phoenix LiveView + LangChain.ex chat surface

A single-page chat application that streams replies token-by-token from
an LLM through [OpenRouter](https://openrouter.ai/), built end-to-end on
Elixir / Phoenix LiveView and the [`langchain` Elixir hex package](https://hexdocs.pm/langchain).

The UI is intentionally minimal: a message list that auto-scrolls as
fragments arrive, a composer at the bottom, a "New chat" button that
clears the in-memory history. Conversations live in process state for
the duration of the browser session — there is no database.

## What's inside

| Concern | How it's done |
| --- | --- |
| Web server | Phoenix 1.7 + Bandit |
| UI | Phoenix LiveView (1.0+) at `/`, Tailwind via the `tailwind` hex package (no Node) |
| LLM client | `LangChain.ChatModels.ChatOpenAI` pointed at the OpenRouter endpoint, driven by `LangChain.Chains.LLMChain` |
| HTTP transport | `Req` (langchain's default) |
| Streaming | `:on_llm_new_delta` chain callback → `Phoenix.PubSub` → LiveView assigns |
| Session state | Per-session `GenServer` registered under a `Registry`, supervised by a `DynamicSupervisor` |
| Tests | ExUnit + Mox + Bypass; `LangChain.ChatModels.ChatModel` behaviour is mocked |
| CI | `mix check` runs `deps.unlock --check-unused`, `hex.audit`, `sobelow`, `credo --strict`, and `test --cover` |
| Container | Multi-stage `mix release` Dockerfile, `docker-compose.yml` for local runs |

## Prerequisites

- Erlang/OTP 27+
- Elixir 1.17+ (compiled against OTP 27)

The exact pinned versions live in `mise.toml` (and `.tool-versions` for
`asdf`-style tooling). Install [`mise`](https://mise.jdx.dev/) and run
`mise install` from this directory to get the right toolchain.

## Configuration

The application reads its OpenRouter API key from the
`OPENROUTER_API_KEY` environment variable at runtime. It is never
hard-coded, written to a `.env` file, baked into the Docker image, or
logged. If the key is missing in production, the application refuses to
start; in development it logs a warning and any chat call will return
an error.

The default model is `anthropic/claude-sonnet-4.6` (configurable in
`config/config.exs`).

## Running locally

```sh
# 1. Install dependencies
mix deps.get
mix assets.setup
mix assets.build

# 2. Provide the API key in your shell
export OPENROUTER_API_KEY=...        # macOS / Linux
$env:OPENROUTER_API_KEY = "..."      # PowerShell

# 3. Start the server
mix phx.server
```

Open [http://localhost:4000](http://localhost:4000) and start chatting.

## Running the test suite

```sh
mix deps.get
mix test
```

The suite never makes real network calls. The chat-model module is
swapped out for a Mox-defined mock (`ChatApp.LLM.ChatModelMock`) that
implements the real `LangChain.ChatModels.ChatModel` behaviour, so the
chain semantics — `LLMChain.run/1`, `add_messages/2`, the
`:on_llm_new_delta` callback contract — are exercised end-to-end.

To run the full CI bundle (security scan, linter, coverage, dep audit,
and tests):

```sh
mix check
```

## Running via Docker

The Dockerfile is the canonical multi-stage `mix release` build.

```sh
# Build and start
export OPENROUTER_API_KEY=...
export SECRET_KEY_BASE=$(mix phx.gen.secret)   # 64+ char random string
docker compose up --build
```

The container exposes port `4000`. Both `OPENROUTER_API_KEY` and
`SECRET_KEY_BASE` are read from the host shell environment via
`docker-compose.yml`'s `${VAR}` interpolation — neither value is
committed to source.

To rebuild from scratch:

```sh
docker compose build --no-cache
```

## Project layout

```
lib/
├── chat_app.ex                       # Empty context shell
├── chat_app/
│   ├── application.ex                # Supervision tree
│   ├── conversation.ex               # Per-session GenServer
│   └── llm.ex                        # LangChain pipeline wrapper
└── chat_app_web/
    ├── components/
    │   ├── core_components.ex        # flash + icon helpers
    │   ├── layouts.ex
    │   └── layouts/{app,root}.html.heex
    ├── controllers/
    │   ├── error_html.ex
    │   └── error_json.ex
    ├── live/
    │   └── chat_live.ex              # The single-page chat surface
    ├── plugs/
    │   └── chat_session.ex           # Stable session id plug
    ├── endpoint.ex
    ├── router.ex
    └── telemetry.ex

config/
├── config.exs       # Compile-time defaults
├── dev.exs
├── prod.exs
├── runtime.exs      # Reads OPENROUTER_API_KEY here, runtime only
└── test.exs

assets/
├── css/app.css
├── js/app.js        # ScrollToBottom hook + LiveSocket boot
└── tailwind.config.js

rel/                 # mix release overlays
test/                # ExUnit + Mox + Bypass
Dockerfile
docker-compose.yml
mix.exs
mise.toml
```

## License

MIT.
