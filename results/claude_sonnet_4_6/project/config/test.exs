import Config

config :chat_app, ChatAppWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "test_only_secret_key_base_at_least_64_bytes_long_AAAAAAAAAAAAAAAAAA",
  server: false

# Use the Mox-defined mock chat model in tests so we never make real network calls.
config :chat_app,
  chat_model: ChatApp.LLM.ChatModelMock,
  openrouter_endpoint: "http://localhost:0/test",
  openrouter_model: "anthropic/claude-sonnet-4.6"

config :logger, level: :warning

config :phoenix, :plug_init_mode, :runtime
