defmodule LlmChatWeb.Plugs.EnsureChatSession do
  @moduledoc false

  import Plug.Conn

  alias LlmChat.Ids

  @key "chat_session_id"

  def init(opts), do: opts

  def call(conn, _opts) do
    case get_session(conn, @key) do
      nil -> put_session(conn, @key, Ids.new())
      _ -> conn
    end
  end
end
