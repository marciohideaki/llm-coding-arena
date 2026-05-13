# AI Chat Application

A single-page chat application built with Elixir, Phoenix LiveView, and LangChain.ex that streams responses from Claude via OpenRouter.

## What the app does

This application provides a ChatGPT-like interface where you can have multi-turn conversations with Claude. Responses are streamed token-by-token in real time using Phoenix LiveView's WebSocket connection and the LangChain.ex streaming callback system.

## Prerequisites

- **Elixir** 1.17.3+
- **Erlang/OTP** 27.1.2+
- **mise** (recommended for version management) or **asdf**
- **Docker** and **Docker Compose** (for containerized deployment)
- An **OpenRouter API key** (set as `OPENROUTER_API_KEY` environment variable)

### Installing prerequisites with mise

```bash
# Install mise: https://mise.jdx.dev/getting-started.html
mise install
```

## Running locally

```bash
# 1. Get dependencies
mix deps.get

# 2. Install Tailwind CSS
mix assets.setup

# 3. Start the server
mix phx.server
```

The app will be available at [http://localhost:4000](http://localhost:4000).

### API Key

The application reads the OpenRouter API key from the `OPENROUTER_API_KEY` environment variable:

```bash
export OPENROUTER_API_KEY=your_api_key_here
mix phx.server
```

## Running via Docker

```bash
# Build and run with Docker Compose
OPENROUTER_API_KEY=your_api_key_here docker compose up --build
```

The app will be available at [http://localhost:4000](http://localhost:4000).

## Running tests

```bash
mix test
```

## Running all checks

```bash
mix check
```

This runs:
- `mix hex.audit` — check for vulnerable dependencies
- `mix sobelow` — security scanner
- `mix credo --strict` — code linter
- `mix coveralls` — test coverage

## Architecture

- **ChatApp.ChatServer** — A GenServer that manages per-session conversation history using process state (no database)
- **ChatAppWeb.ChatLive** — A Phoenix LiveView that subscribes to PubSub events for streaming tokens
- **LangChain.ex** — Used for the LLM pipeline: `ChatOpenAI.new!/1` → `LLMChain.new!/1` → `LLMChain.run/1`
- **Phoenix.PubSub** — Broadcasts streaming tokens from the GenServer to the LiveView
- **Req** — HTTP client used by LangChain.ex for OpenRouter API calls
