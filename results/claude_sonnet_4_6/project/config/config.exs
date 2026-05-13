import Config

config :chat_app,
  generators: [timestamp_type: :utc_datetime]

config :chat_app, ChatAppWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: ChatAppWeb.ErrorHTML, json: ChatAppWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: ChatApp.PubSub,
  live_view: [signing_salt: "vJJQ1lZ3"]

config :tailwind,
  version: "3.4.6",
  chat_app: [
    args: ~w(
      --config=tailwind.config.js
      --input=css/app.css
      --output=../priv/static/assets/app.css
    ),
    cd: Path.expand("../assets", __DIR__)
  ]

config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

config :phoenix, :json_library, Jason

# Default LLM configuration. The chat_model is configurable so tests can
# override it with a Mox mock that implements LangChain.ChatModels.ChatModel.
config :chat_app,
  chat_model: LangChain.ChatModels.ChatOpenAI,
  openrouter_endpoint: "https://openrouter.ai/api/v1/chat/completions",
  openrouter_model: "anthropic/claude-sonnet-4.6"

import_config "#{config_env()}.exs"
