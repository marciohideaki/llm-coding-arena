import Config

config :llm_chat, LlmChatWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "0oY8c0C2tq9GJwQJQf8P2vKfMZgL8lqYqQpWbqzqfO2z1s3bH1nQ9s4Gkqv4z2l",
  server: false

config :logger, level: :warning

config :phoenix, :plug_init_mode, :runtime

