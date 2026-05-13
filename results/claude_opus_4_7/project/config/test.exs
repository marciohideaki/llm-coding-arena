import Config

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :chat_app, ChatAppWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "test_only_secret_key_base_at_least_64_bytes_long_AAAAAAAAAAAAAAAAAA",
  server: false

# Use the Mox-defined mock chat model in tests so we never make
# real network calls during the suite.
config :chat_app,
  chat_model: ChatApp.LLM.ChatModelMock,
  # OpenRouter API key is intentionally absent in tests; the
  # LLM wrapper guards against missing keys when not using the mock.
  openrouter_endpoint: "http://localhost:0/test",
  openrouter_model: "anthropic/claude-sonnet-4.6"

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime
