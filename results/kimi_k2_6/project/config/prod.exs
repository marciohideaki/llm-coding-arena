import Config

config :chat, ChatWeb.Endpoint,
  live_view: [signing_salt: "changeme"]
