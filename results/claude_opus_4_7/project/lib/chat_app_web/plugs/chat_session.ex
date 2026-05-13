defmodule ChatAppWeb.Plugs.ChatSession do
  @moduledoc """
  Ensures the connection has a stable `chat_session_id` in its Plug
  session. This id is the key the LiveView uses to look up its
  per-session conversation GenServer — it is NOT used as transport for
  any chat data.
  """

  import Plug.Conn

  @session_key "chat_session_id"

  def init(opts), do: opts

  def call(conn, _opts) do
    case get_session(conn, @session_key) do
      id when is_binary(id) and byte_size(id) > 0 ->
        conn

      _ ->
        new_id = generate_id()
        put_session(conn, @session_key, new_id)
    end
  end

  @doc "The Plug session key that holds the chat session id."
  def session_key, do: @session_key

  defp generate_id do
    :crypto.strong_rand_bytes(16) |> Base.url_encode64(padding: false)
  end
end
