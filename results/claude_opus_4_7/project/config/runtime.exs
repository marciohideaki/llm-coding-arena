import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere.

if System.get_env("PHX_SERVER") do
  config :chat_app, ChatAppWeb.Endpoint, server: true
end

# OpenRouter API key — runtime only, never compiled in.
# In production we require it; in dev/test we allow it to be missing
# so that `mix compile` and the test suite work without secrets.
openrouter_api_key = System.get_env("OPENROUTER_API_KEY")

config :chat_app,
  openrouter_api_key: openrouter_api_key

if config_env() == :prod do
  if openrouter_api_key in [nil, ""] do
    raise """
    environment variable OPENROUTER_API_KEY is missing.
    The application talks to OpenRouter and will not function without it.
    """
  end

  host = System.get_env("PHX_HOST") || "localhost"
  port = String.to_integer(System.get_env("PORT") || "4000")

  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  config :chat_app, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :chat_app, ChatAppWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      ip: {0, 0, 0, 0, 0, 0, 0, 0},
      port: port
    ],
    secret_key_base: secret_key_base
end
