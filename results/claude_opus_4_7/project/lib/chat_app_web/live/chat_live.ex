defmodule ChatAppWeb.ChatLive do
  @moduledoc """
  Single-page chat surface mounted at `/`.

  Wires the user's session into a `ChatApp.Conversation` GenServer and
  subscribes to its `Phoenix.PubSub` topic. Streamed assistant fragments
  arrive as `{:conversation, session_id, {:assistant_delta, ...}}`
  messages and are appended to the in-flight assistant bubble in real
  time.
  """

  use ChatAppWeb, :live_view

  alias ChatApp.Conversation
  alias ChatAppWeb.Plugs.ChatSession

  @impl true
  def mount(_params, session, socket) do
    session_id = Map.get(session, ChatSession.session_key()) || fallback_session_id()

    if connected?(socket) do
      {:ok, _} = Conversation.start_or_get(session_id)
      :ok = Conversation.subscribe(session_id)
    end

    messages =
      if connected?(socket) do
        Conversation.messages(session_id)
        |> Enum.with_index()
        |> Enum.map(fn {m, i} -> Map.put(m, :id, "m-" <> Integer.to_string(i)) end)
      else
        []
      end

    socket =
      socket
      |> assign(:page_title, "ChatApp")
      |> assign(:session_id, session_id)
      |> assign(:composer, "")
      |> assign(:busy?, false)
      |> assign(:error, nil)
      |> assign(:pending_assistant_id, nil)
      |> assign(:pending_buffer, "")
      |> assign(:has_messages?, messages != [])
      |> assign(:model_name, Application.get_env(:chat_app, :openrouter_model, ""))
      |> stream(:messages, messages)

    {:ok, socket}
  end

  @impl true
  def handle_event("send", %{"message" => content}, socket) do
    case Conversation.send_user_message(socket.assigns.session_id, content) do
      {:ok, %{user_id: user_id, assistant_id: _assistant_id}} ->
        socket =
          socket
          |> stream_insert(:messages, %{id: user_id, role: :user, content: content})
          |> assign(:composer, "")
          |> assign(:busy?, true)
          |> assign(:error, nil)
          |> assign(:has_messages?, true)

        {:noreply, socket}

      {:error, :busy} ->
        {:noreply, assign(socket, :error, "Wait for the current reply to finish.")}

      {:error, :empty} ->
        {:noreply, socket}
    end
  end

  def handle_event("composer_change", %{"message" => content}, socket) do
    {:noreply, assign(socket, :composer, content)}
  end

  def handle_event("reset", _params, socket) do
    :ok = Conversation.reset(socket.assigns.session_id)

    socket =
      socket
      |> stream(:messages, [], reset: true)
      |> assign(:busy?, false)
      |> assign(:pending_assistant_id, nil)
      |> assign(:pending_buffer, "")
      |> assign(:error, nil)
      |> assign(:has_messages?, false)

    {:noreply, socket}
  end

  @impl true
  def handle_info({:conversation, _session_id, payload}, socket) do
    handle_conversation_event(payload, socket)
  end

  def handle_info(_msg, socket), do: {:noreply, socket}

  defp handle_conversation_event({:user_message_appended, _msg}, socket) do
    # Already inserted optimistically in handle_event/3; nothing to do.
    {:noreply, socket}
  end

  defp handle_conversation_event({:assistant_started, assistant_id}, socket) do
    socket =
      socket
      |> assign(:pending_assistant_id, assistant_id)
      |> assign(:pending_buffer, "")
      |> assign(:has_messages?, true)
      |> stream_insert(:messages, %{
        id: assistant_id,
        role: :assistant,
        content: ""
      })

    {:noreply, socket}
  end

  defp handle_conversation_event({:assistant_delta, assistant_id, fragment}, socket) do
    if socket.assigns.pending_assistant_id == assistant_id do
      buffer = socket.assigns.pending_buffer <> fragment

      socket =
        socket
        |> assign(:pending_buffer, buffer)
        |> stream_insert(
          :messages,
          %{id: assistant_id, role: :assistant, content: buffer},
          at: -1
        )

      {:noreply, socket}
    else
      {:noreply, socket}
    end
  end

  defp handle_conversation_event({:assistant_finished, assistant_id, full_text}, socket) do
    socket =
      socket
      |> assign(:pending_assistant_id, nil)
      |> assign(:pending_buffer, "")
      |> assign(:busy?, false)
      |> stream_insert(
        :messages,
        %{id: assistant_id, role: :assistant, content: full_text},
        at: -1
      )

    {:noreply, socket}
  end

  defp handle_conversation_event({:assistant_failed, assistant_id, reason}, socket) do
    error_text = "Assistant reply failed: " <> format_error(reason)

    socket =
      socket
      |> assign(:pending_assistant_id, nil)
      |> assign(:pending_buffer, "")
      |> assign(:busy?, false)
      |> assign(:error, error_text)
      |> stream_insert(
        :messages,
        %{id: assistant_id, role: :assistant, content: "[error: " <> format_error(reason) <> "]"},
        at: -1
      )

    {:noreply, socket}
  end

  defp handle_conversation_event(:conversation_reset, socket) do
    {:noreply, socket}
  end

  defp handle_conversation_event(_other, socket), do: {:noreply, socket}

  defp format_error(reason) when is_binary(reason), do: reason
  defp format_error(reason), do: inspect(reason)

  # Defensive fallback if the Plug session somehow lacks a chat session id —
  # shouldn't happen in production because the ChatSession plug runs first.
  defp fallback_session_id do
    "anon-" <> (:crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false))
  end

  ## Render

  @impl true
  def render(assigns) do
    ~H"""
    <div class="flex h-full flex-col bg-zinc-50">
      <header class="flex items-center justify-between border-b border-zinc-200 bg-white px-4 py-3 sm:px-6">
        <div class="flex items-center gap-2">
          <span class="inline-flex h-7 w-7 items-center justify-center rounded-md bg-zinc-900 text-xs font-semibold text-white">
            CA
          </span>
          <h1 class="text-sm font-semibold tracking-tight text-zinc-900">ChatApp</h1>
          <span class="ml-2 hidden text-xs text-zinc-500 sm:inline">
            Powered by {@model_name} via OpenRouter
          </span>
        </div>
        <button
          type="button"
          phx-click="reset"
          class="rounded-md border border-zinc-200 bg-white px-2.5 py-1.5 text-xs font-medium text-zinc-700 shadow-sm hover:bg-zinc-50"
        >
          New chat
        </button>
      </header>

      <div
        id="messages-scroll"
        phx-hook="ScrollToBottom"
        class="flex-1 overflow-y-auto px-4 py-6 sm:px-6"
        role="log"
        aria-live="polite"
      >
        <div
          id="messages-empty"
          :if={not @has_messages? and not @busy?}
          class="mx-auto mt-24 max-w-md text-center text-zinc-500"
        >
          <p class="text-base font-medium text-zinc-700">Start a conversation</p>
          <p class="mt-2 text-sm">
            Ask anything. Replies stream token-by-token from the model.
          </p>
        </div>

        <div id="messages" phx-update="stream">
          <div
            :for={{dom_id, message} <- @streams.messages}
            id={dom_id}
            class={[
              "group mx-auto mb-4 flex max-w-3xl gap-3",
              message.role == :user && "flex-row-reverse"
            ]}
          >
            <div class={[
              "flex h-7 w-7 shrink-0 items-center justify-center rounded-full text-xs font-semibold",
              message.role == :user && "bg-zinc-900 text-white",
              message.role == :assistant && "bg-emerald-600 text-white",
              message.role == :system && "bg-zinc-300 text-zinc-700"
            ]}>
              {role_initial(message.role)}
            </div>
            <div class={[
              "max-w-[80%] whitespace-pre-wrap break-words rounded-2xl px-4 py-2 text-sm leading-6 shadow-sm ring-1 ring-inset",
              message.role == :user && "bg-zinc-900 text-white ring-zinc-900",
              message.role == :assistant && "bg-white text-zinc-900 ring-zinc-200",
              message.role == :system && "bg-zinc-100 text-zinc-700 ring-zinc-200"
            ]}>
              {message.content}
            </div>
          </div>
        </div>
      </div>

      <div
        :if={@error}
        class="mx-auto mb-2 max-w-3xl rounded-md border border-rose-200 bg-rose-50 px-3 py-2 text-sm text-rose-800"
      >
        {@error}
      </div>

      <form
        id="composer"
        phx-submit="send"
        phx-change="composer_change"
        class="border-t border-zinc-200 bg-white px-4 py-3 sm:px-6"
      >
        <div class="mx-auto flex max-w-3xl items-end gap-2">
          <label for="composer-input" class="sr-only">Message</label>
          <textarea
            id="composer-input"
            name="message"
            rows="1"
            placeholder="Send a message…"
            class="block w-full resize-none rounded-md border border-zinc-300 bg-white px-3 py-2 text-sm text-zinc-900 placeholder-zinc-400 shadow-sm focus:border-zinc-500 focus:outline-none focus:ring-1 focus:ring-zinc-500"
            phx-debounce="50"
          >{@composer}</textarea>
          <button
            type="submit"
            disabled={@busy?}
            class={[
              "inline-flex h-9 items-center justify-center rounded-md px-3 text-sm font-medium text-white shadow-sm",
              @busy? && "bg-zinc-400 cursor-not-allowed",
              not @busy? && "bg-zinc-900 hover:bg-zinc-800"
            ]}
          >
            {if @busy?, do: "…", else: "Send"}
          </button>
        </div>
      </form>
    </div>
    """
  end

  defp role_initial(:user), do: "U"
  defp role_initial(:assistant), do: "A"
  defp role_initial(:system), do: "S"
end
