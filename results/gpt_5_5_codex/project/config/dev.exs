import Config

config :llm_chat, LlmChatWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4000],
  check_origin: false,
  code_reloader: true,
  debug_errors: true,
  secret_key_base: "cXg6a5uQv0nQ6ZtY0r6K0p7nQmQ7jK8hUjZbYQyqH0m6l8hQ9xJ0b0q0J0x0d0y",
  watchers: [
    tailwind: {Tailwind, :install_and_run, [:default, ~w(--watch)]},
    esbuild: {Esbuild, :install_and_run, [:default, ~w(--sourcemap=inline --watch)]}
  ]

config :llm_chat, LlmChatWeb.Endpoint,
  live_reload: [
    patterns: [
      ~r"priv/static/.*(js|css|png|jpeg|jpg|gif|svg)$",
      ~r"lib/llm_chat_web/(controllers|live|components)/.*(ex|heex)$"
    ]
  ]

config :logger, level: :debug

config :phoenix, :stacktrace_depth, 20
