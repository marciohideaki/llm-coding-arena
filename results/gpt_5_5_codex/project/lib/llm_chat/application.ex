defmodule LlmChat.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      {Phoenix.PubSub, name: LlmChat.PubSub},
      {Registry, keys: :unique, name: LlmChat.ChatRegistry},
      {DynamicSupervisor, name: LlmChat.ChatSupervisor, strategy: :one_for_one},
      LlmChatWeb.Telemetry,
      LlmChatWeb.Endpoint
    ]

    opts = [strategy: :one_for_one, name: LlmChat.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @impl true
  def config_change(changed, _new, removed) do
    LlmChatWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end

