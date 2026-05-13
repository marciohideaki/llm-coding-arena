defmodule LlmChat.ChatSessions do
  @moduledoc false

  alias LlmChat.ChatSession

  @spec topic(String.t()) :: String.t()
  def topic(session_id), do: "chat_sessions:#{session_id}"

  @spec get_or_start(String.t()) :: {:ok, pid()} | {:error, term()}
  def get_or_start(session_id) when is_binary(session_id) do
    case Registry.lookup(LlmChat.ChatRegistry, session_id) do
      [{pid, _}] ->
        {:ok, pid}

      [] ->
        spec = {ChatSession, session_id: session_id}

        case DynamicSupervisor.start_child(LlmChat.ChatSupervisor, spec) do
          {:ok, pid} -> {:ok, pid}
          {:error, {:already_started, pid}} -> {:ok, pid}
          {:error, reason} -> {:error, reason}
        end
    end
  end

  @spec messages(String.t()) :: list(map())
  def messages(session_id) do
    {:ok, pid} = get_or_start(session_id)
    ChatSession.messages(pid)
  end

  @spec submit(String.t(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def submit(session_id, content) do
    {:ok, pid} = get_or_start(session_id)
    ChatSession.submit_user_message(pid, content)
  end
end

