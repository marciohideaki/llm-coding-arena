defmodule ChatApp.Conversation do
  @moduledoc """
  Per-session conversation GenServer.

  Holds the message list for a single browser session in process state.
  When the LiveView calls `send_user_message/2`, the GenServer:

    1. Appends the user message to its history.
    2. Generates an `assistant_id` for the in-flight reply.
    3. Broadcasts `{:assistant_started, assistant_id}` over `Phoenix.PubSub`.
    4. Spawns a Task that calls `ChatApp.LLM.run/2`. The streaming callback
       broadcasts `{:assistant_delta, assistant_id, fragment}` as tokens
       arrive.
    5. On completion, persists the full assistant text into history and
       broadcasts `{:assistant_finished, assistant_id, full_text}`.

  Conversations are registered in a `Registry` keyed by `session_id` and
  spawned on demand via `ChatApp.ConversationSupervisor`. They idle-stop
  themselves after `@idle_timeout_ms` of inactivity to avoid orphan
  processes from abandoned sessions.
  """

  use GenServer

  require Logger

  alias Phoenix.PubSub

  @idle_timeout_ms :timer.minutes(60)
  @pubsub ChatApp.PubSub

  ## Public API

  @doc """
  Return `{:ok, pid}` for the conversation owning `session_id`, starting
  one under the dynamic supervisor if necessary.
  """
  @spec start_or_get(String.t()) :: {:ok, pid()}
  def start_or_get(session_id) when is_binary(session_id) do
    case Registry.lookup(ChatApp.ConversationRegistry, session_id) do
      [{pid, _}] ->
        {:ok, pid}

      [] ->
        spec = {__MODULE__, session_id: session_id}

        case DynamicSupervisor.start_child(ChatApp.ConversationSupervisor, spec) do
          {:ok, pid} -> {:ok, pid}
          {:error, {:already_started, pid}} -> {:ok, pid}
        end
    end
  end

  @doc """
  PubSub topic for a session — LiveViews subscribe here.
  """
  @spec topic(String.t()) :: String.t()
  def topic(session_id), do: "conversation:" <> session_id

  @doc """
  Subscribe the calling process to streaming events for `session_id`.
  """
  @spec subscribe(String.t()) :: :ok | {:error, term()}
  def subscribe(session_id) do
    PubSub.subscribe(@pubsub, topic(session_id))
  end

  @doc "Snapshot of the conversation's current message list."
  @spec messages(String.t()) :: [ChatApp.LLM.message()]
  def messages(session_id) do
    {:ok, pid} = start_or_get(session_id)
    GenServer.call(pid, :messages)
  end

  @doc "Whether an assistant reply is currently in flight."
  @spec busy?(String.t()) :: boolean()
  def busy?(session_id) do
    {:ok, pid} = start_or_get(session_id)
    GenServer.call(pid, :busy?)
  end

  @doc """
  Append a user message and kick off the LLM reply. Returns the
  generated `assistant_id` for the reply slot. Streaming events are
  broadcast on `topic(session_id)`.

  `opts` is forwarded to the runner — primarily used by tests to inject
  a synchronous runner.
  """
  @spec send_user_message(String.t(), String.t(), keyword()) ::
          {:ok, %{user_id: String.t(), assistant_id: String.t()}} | {:error, :busy | :empty}
  def send_user_message(session_id, content, opts \\ []) do
    {:ok, pid} = start_or_get(session_id)
    GenServer.call(pid, {:send_user_message, content, opts})
  end

  @doc "Reset (clear) the conversation history."
  @spec reset(String.t()) :: :ok
  def reset(session_id) do
    {:ok, pid} = start_or_get(session_id)
    GenServer.call(pid, :reset)
  end

  ## GenServer

  @doc false
  def child_spec(opts) do
    session_id = Keyword.fetch!(opts, :session_id)

    %{
      id: {__MODULE__, session_id},
      start: {__MODULE__, :start_link, [opts]},
      restart: :transient,
      shutdown: 5_000,
      type: :worker
    }
  end

  def start_link(opts) do
    session_id = Keyword.fetch!(opts, :session_id)
    name = {:via, Registry, {ChatApp.ConversationRegistry, session_id}}
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @impl true
  def init(opts) do
    session_id = Keyword.fetch!(opts, :session_id)

    state = %{
      session_id: session_id,
      # ordered list of %{id, role, content} maps
      messages: [],
      # in-flight assistant message id (nil when idle)
      pending_assistant_id: nil,
      # accumulated fragments for the in-flight reply
      pending_buffer: "",
      # the Task.Supervisor child running the LLM call (nil when idle)
      runner_ref: nil
    }

    {:ok, state, @idle_timeout_ms}
  end

  @impl true
  def handle_call(:messages, _from, state) do
    {:reply, public_messages(state), state, @idle_timeout_ms}
  end

  def handle_call(:busy?, _from, state) do
    {:reply, state.pending_assistant_id != nil, state, @idle_timeout_ms}
  end

  def handle_call({:send_user_message, content, _opts}, _from, state) do
    cond do
      state.pending_assistant_id != nil ->
        {:reply, {:error, :busy}, state, @idle_timeout_ms}

      String.trim(content) == "" ->
        {:reply, {:error, :empty}, state, @idle_timeout_ms}

      true ->
        user_id = new_id("u")
        assistant_id = new_id("a")

        user_msg = %{id: user_id, role: :user, content: content}

        new_state = %{
          state
          | messages: state.messages ++ [user_msg],
            pending_assistant_id: assistant_id,
            pending_buffer: ""
        }

        broadcast(new_state.session_id, {:user_message_appended, user_msg})

        broadcast(
          new_state.session_id,
          {:assistant_started, assistant_id}
        )

        new_state = start_runner(new_state, assistant_id)

        {:reply, {:ok, %{user_id: user_id, assistant_id: assistant_id}}, new_state,
         @idle_timeout_ms}
    end
  end

  def handle_call(:reset, _from, state) do
    # If a runner Task is in flight we leave it to finish on its own —
    # its delta/complete casts will be ignored because they reference
    # an assistant_id no longer present in state. We do clear
    # `runner_ref` here so a stale `:DOWN` from the old Task doesn't get
    # re-interpreted as a crash for a fresh conversation.
    new_state = %{
      state
      | messages: [],
        pending_assistant_id: nil,
        pending_buffer: "",
        runner_ref: nil
    }

    broadcast(state.session_id, :conversation_reset)
    {:reply, :ok, new_state, @idle_timeout_ms}
  end

  @impl true
  def handle_cast({:delta, assistant_id, fragment}, state) do
    if state.pending_assistant_id == assistant_id do
      new_state = %{state | pending_buffer: state.pending_buffer <> fragment}
      broadcast(state.session_id, {:assistant_delta, assistant_id, fragment})
      {:noreply, new_state, @idle_timeout_ms}
    else
      {:noreply, state, @idle_timeout_ms}
    end
  end

  def handle_cast({:complete, assistant_id, full_text}, state) do
    if state.pending_assistant_id == assistant_id do
      assistant_msg = %{id: assistant_id, role: :assistant, content: full_text}

      new_state = %{
        state
        | messages: state.messages ++ [assistant_msg],
          pending_assistant_id: nil,
          pending_buffer: "",
          runner_ref: nil
      }

      broadcast(state.session_id, {:assistant_finished, assistant_id, full_text})
      {:noreply, new_state, @idle_timeout_ms}
    else
      {:noreply, state, @idle_timeout_ms}
    end
  end

  def handle_cast({:failed, assistant_id, reason}, state) do
    if state.pending_assistant_id == assistant_id do
      Logger.warning("Assistant reply failed: #{inspect(reason)}")

      new_state = %{
        state
        | pending_assistant_id: nil,
          pending_buffer: "",
          runner_ref: nil
      }

      broadcast(state.session_id, {:assistant_failed, assistant_id, reason})
      {:noreply, new_state, @idle_timeout_ms}
    else
      {:noreply, state, @idle_timeout_ms}
    end
  end

  @impl true
  def handle_info(:timeout, state) do
    if state.pending_assistant_id == nil do
      {:stop, :normal, state}
    else
      {:noreply, state, @idle_timeout_ms}
    end
  end

  # The runner Task we monitored exited. If it exited normally (because
  # `runner.()` returned and we already received the `:complete` cast),
  # `pending_assistant_id` is already nil — nothing to do. If the Task
  # crashed before completing (`reason != :normal`), we need to clear
  # the busy state and notify subscribers, otherwise the conversation
  # stays stuck rejecting new messages with `{:error, :busy}`.
  def handle_info({:DOWN, ref, :process, _pid, reason}, state) do
    cond do
      state.runner_ref == ref and reason != :normal and state.pending_assistant_id != nil ->
        Logger.warning("Conversation runner crashed: #{inspect(reason)}")
        assistant_id = state.pending_assistant_id

        new_state = %{
          state
          | pending_assistant_id: nil,
            pending_buffer: "",
            runner_ref: nil
        }

        broadcast(state.session_id, {:assistant_failed, assistant_id, reason})
        {:noreply, new_state, @idle_timeout_ms}

      true ->
        {:noreply, state, @idle_timeout_ms}
    end
  end

  def handle_info(_msg, state), do: {:noreply, state, @idle_timeout_ms}

  ## Internals

  # Spawn the LLM runner. Default runner is `ChatApp.LLM.run/2`; tests
  # may inject `:runner` to make this synchronous and deterministic.
  defp start_runner(state, assistant_id) do
    server = self()
    runner = Application.get_env(:chat_app, :runner, &ChatApp.LLM.run/2)
    history = public_messages(state)

    {:ok, pid} =
      Task.start(fn ->
        on_delta = fn fragment ->
          GenServer.cast(server, {:delta, assistant_id, fragment})
        end

        on_complete = fn full_text ->
          GenServer.cast(server, {:complete, assistant_id, full_text})
        end

        case runner.(history, on_delta: on_delta, on_complete: on_complete) do
          {:ok, _full_text} ->
            :ok

          {:error, reason} ->
            GenServer.cast(server, {:failed, assistant_id, reason})
        end
      end)

    ref = Process.monitor(pid)
    %{state | runner_ref: ref}
  end

  defp public_messages(state) do
    Enum.map(state.messages, fn %{role: role, content: content} ->
      %{role: role, content: content}
    end)
  end

  defp new_id(prefix) do
    bytes = :crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false)
    prefix <> "-" <> bytes
  end

  defp broadcast(session_id, payload) do
    PubSub.broadcast(@pubsub, topic(session_id), {:conversation, session_id, payload})
  end
end
