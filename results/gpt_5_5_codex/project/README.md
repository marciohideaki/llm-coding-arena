# LLM Chat (Phoenix LiveView + OpenRouter)

A single-page, ChatGPT-style chat app built with Elixir + Phoenix LiveView. Messages stream token-by-token in real time while the assistant is responding. Conversation history is kept in server memory per browser session (no database).

## Prerequisites

- Elixir `1.17+` and Erlang/OTP `27+` (pinned in `mise.toml`)

## Configuration

The OpenRouter API key is read at runtime from:

- `OPENROUTER_API_KEY`

Never hard-code the key into source, `.env`, Docker, or this README.

## Run locally

```sh
mix deps.get
mix assets.setup
mix phx.server
```

Then open `http://localhost:4000`.

## Run with Docker

```sh
export OPENROUTER_API_KEY="..."
docker compose up --build
```

Then open `http://localhost:4000`.

