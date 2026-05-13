defmodule LlmChat.ChatSession do
  @moduledoc false

  use GenServer

  alias LlmChat.ChatSessions
  alias LlmChat.Ids
  alias LlmChat.LLMClient
  alias LangChain.Chains.LLMChain

  defstruct [
    :session_id,
    :chain,
    :chain_error,
    messages: [],
    in_flight?: false,
    inflight_assistant_id: nil
  ]

  @type message_status :: :complete | :incomplete
  @type message_role :: :user | :assistant
  @type chat_message :: %{
          id: String.t(),
          role: message_role(),
          content: String.t(),
          status: message_status()
        }

  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    session_id = Keyword.fetch!(opts, :session_id)
    name = {:via, Registry, {LlmChat.ChatRegistry, session_id}}
    GenServer.start_link(__MODULE__, %{session_id: session_id}, name: name)
  end

  @impl true
  def init(%{session_id: session_id}) do
    {chain, chain_error} =
      try do
        {LLMClient.new_chain!(), nil}
      rescue
        e in [ArgumentError, System.EnvError] -> {nil, Exception.message(e)}
      end

    {:ok, %__MODULE__{session_id: session_id, chain: chain, chain_error: chain_error}}
  end

  @spec messages(pid()) :: [chat_message()]
  def messages(pid), do: GenServer.call(pid, :messages)

  @spec submit_user_message(pid(), String.t()) :: {:ok, String.t()} | {:error, term()}
  def submit_user_message(pid, content), do: GenServer.call(pid, {:submit, content})

  @spec child_spec(keyword()) :: Supervisor.child_spec()
  def child_spec(opts) do
    session_id = Keyword.fetch!(opts, :session_id)

    %{
      id: {__MODULE__, session_id},
      start: {__MODULE__, :start_link, [opts]},
      restart: :transient,
      type: :worker
    }
  end

  @impl true
  def handle_call(:messages, _from, state) do
    {:reply, state.messages, state}
  end

  @impl true
  def handle_call({:submit, content}, _from, state) do
    content = content |> to_string() |> String.trim()

    cond do
      content == "" ->
        {:reply, {:error, :empty}, state}

      state.chain == nil ->
        {:reply, {:error, {:missing_api_key, state.chain_error}}, state}

      state.in_flight? ->
        {:reply, {:error, :in_flight}, state}

      true ->
        user_message = %{id: Ids.new(), role: :user, content: content, status: :complete}
        assistant_id = Ids.new()
        assistant_message = %{id: assistant_id, role: :assistant, content: "", status: :incomplete}

        chain = LLMClient.add_user_message(state.chain, content)
        topic = ChatSessions.topic(state.session_id)

        Phoenix.PubSub.broadcast(LlmChat.PubSub, topic, {:assistant_started, assistant_id})

        server = self()

        Task.start(fn ->
          result =
            LLMClient.run(chain, fn delta_text ->
              send(server, {:assistant_delta, assistant_id, delta_text})
            end)

          send(server, {:llm_result, assistant_id, result})
        end)

        new_state = %{
          state
          | chain: chain,
            messages: state.messages ++ [user_message, assistant_message],
            in_flight?: true,
            inflight_assistant_id: assistant_id
        }

        {:reply, {:ok, assistant_id}, new_state}
    end
  end

  @impl true
  def handle_info({:assistant_delta, assistant_id, delta_text}, state) when is_binary(delta_text) do
    topic = ChatSessions.topic(state.session_id)
    Phoenix.PubSub.broadcast(LlmChat.PubSub, topic, {:assistant_delta, assistant_id, delta_text})

    {:noreply, %{state | messages: append_assistant_delta(state.messages, assistant_id, delta_text)}}
  end

  @impl true
  def handle_info({:llm_result, assistant_id, {:ok, %LLMChain{} = updated_chain}}, state) do
    final_text = LLMClient.assistant_text(updated_chain)
    topic = ChatSessions.topic(state.session_id)

    Phoenix.PubSub.broadcast(LlmChat.PubSub, topic, {:assistant_done, assistant_id, final_text})

    {:noreply,
     %{
       state
       | chain: LLMClient.cleanup_chain(updated_chain),
         messages: put_assistant_final(state.messages, assistant_id, final_text),
         in_flight?: false,
         inflight_assistant_id: nil
     }}
  end

  def handle_info({:llm_result, assistant_id, {:error, %LLMChain{} = chain, error}}, state) do
    topic = ChatSessions.topic(state.session_id)
    msg = format_llm_error(error)

    Phoenix.PubSub.broadcast(LlmChat.PubSub, topic, {:assistant_error, assistant_id, msg})

    {:noreply,
     %{
       state
       | chain: LLMClient.cleanup_chain(chain),
         messages: put_assistant_final(state.messages, assistant_id, msg),
         in_flight?: false,
         inflight_assistant_id: nil
     }}
  end

  def handle_info({:llm_result, assistant_id, {:error, reason}}, state) do
    topic = ChatSessions.topic(state.session_id)
    msg = format_llm_error(reason)

    Phoenix.PubSub.broadcast(LlmChat.PubSub, topic, {:assistant_error, assistant_id, msg})

    {:noreply,
     %{
       state
       | messages: put_assistant_final(state.messages, assistant_id, msg),
         in_flight?: false,
         inflight_assistant_id: nil
     }}
  end

  @impl true
  def handle_info(_message, state) do
    {:noreply, state}
  end

  defp put_assistant_final(messages, assistant_id, text) do
    Enum.map(messages, fn
      %{id: ^assistant_id} = msg -> %{msg | content: text, status: :complete}
      msg -> msg
    end)
  end

  defp append_assistant_delta(messages, assistant_id, delta_text) do
    Enum.map(messages, fn
      %{id: ^assistant_id} = msg -> %{msg | content: msg.content <> delta_text}
      msg -> msg
    end)
  end

  defp format_llm_error(error) when is_exception(error) do
    "LLM error: #{Exception.message(error)}"
  end

  defp format_llm_error(error) do
    "LLM error: #{inspect(error)}"
  end
end
