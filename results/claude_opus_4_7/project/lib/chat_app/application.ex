defmodule ChatApp.Application do
  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      ChatAppWeb.Telemetry,
      {DNSCluster, query: Application.get_env(:chat_app, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: ChatApp.PubSub},
      # Per-session conversation processes are spawned on demand under this
      # supervisor. ETS-backed registry maps session_id -> pid.
      {Registry, keys: :unique, name: ChatApp.ConversationRegistry},
      {DynamicSupervisor, name: ChatApp.ConversationSupervisor, strategy: :one_for_one},
      # Start the Endpoint (http/https) last so we don't accept requests
      # until everything else is ready.
      ChatAppWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: ChatApp.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    ChatAppWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
