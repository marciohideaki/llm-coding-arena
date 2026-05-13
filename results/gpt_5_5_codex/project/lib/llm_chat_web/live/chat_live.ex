defmodule LlmChatWeb.ChatLive do
  @moduledoc false

  use LlmChatWeb, :live_view

  alias LlmChat.ChatSessions

  @impl true
  def mount(_params, session, socket) do
    session_id =
      session["chat_session_id"] ||
        session[:chat_session_id]

    socket =
      socket
      |> assign(page_title: "Chat")
      |> assign(session_id: session_id)
      |> assign(messages: [])
      |> assign(connected: connected?(socket))
      |> assign(composer: "")

    socket =
      case session_id do
        id when is_binary(id) ->
          {:ok, _pid} = ChatSessions.get_or_start(id)
          assign(socket, messages: ChatSessions.messages(id))

        _ ->
          socket
      end

    if connected?(socket) do
      session_id = socket.assigns.session_id || connect_session_id(socket)
      {:ok, _pid} = ChatSessions.get_or_start(session_id)
      Phoenix.PubSub.subscribe(LlmChat.PubSub, ChatSessions.topic(session_id))

      {:ok,
       socket
       |> assign(session_id: session_id)
       |> assign(connected: true)
       |> assign(messages: ChatSessions.messages(session_id))}
    else
      {:ok, socket}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="mx-auto flex h-screen max-w-4xl flex-col px-4">
      <header class="flex items-center justify-between py-4">
        <h1 class="text-sm font-semibold text-zinc-200">LLM Chat</h1>
        <p class="text-xs text-zinc-500">
          Uses OpenRouter via LangChain.ex
        </p>
      </header>

      <section
        id="messages"
        phx-hook="AutoScroll"
        class="flex-1 space-y-4 overflow-y-auto rounded-lg border border-zinc-800 bg-zinc-950/50 p-4"
      >
        <%= if @messages == [] do %>
          <div class="py-12 text-center text-sm text-zinc-500">
            Start a conversation.
          </div>
        <% end %>

        <%= for msg <- @messages do %>
          <div class={["flex w-full", msg.role == :user && "justify-end" || "justify-start"]}>
            <div
              id={"msg-#{msg.id}"}
              class={[
                "max-w-[85%] whitespace-pre-wrap rounded-2xl px-4 py-3 text-sm leading-6 shadow",
                msg.role == :user && "bg-zinc-200 text-zinc-900" || "bg-zinc-800 text-zinc-100"
              ]}
            >
              <%= msg.content %><%= if msg.role == :assistant and msg.status == :incomplete do %><span class="animate-pulse">▍</span><% end %>
            </div>
          </div>
        <% end %>
      </section>

      <footer class="sticky bottom-0 bg-zinc-950 py-4">
        <.form for={%{}} as={:message} id="composer" phx-submit="send" class="flex gap-2">
          <textarea
            name="message[content]"
            rows="1"
            class="min-h-[44px] flex-1 resize-none rounded-xl border border-zinc-800 bg-zinc-950 px-4 py-3 text-sm text-zinc-100 placeholder:text-zinc-600 focus:border-zinc-600 focus:outline-none focus:ring-0"
            placeholder="Message…"
            value={@composer}
            phx-change="typing"
          ></textarea>
          <button
            type="submit"
            class="rounded-xl bg-emerald-500 px-4 py-3 text-sm font-semibold text-zinc-950 hover:bg-emerald-400 disabled:cursor-not-allowed disabled:opacity-50"
            disabled={!@connected or String.trim(@composer) == ""}
          >
            Send
          </button>
        </.form>
        <p class="mt-2 text-center text-xs text-zinc-600">
          API key is read from <code class="text-zinc-400">OPENROUTER_API_KEY</code>.
        </p>
      </footer>
    </div>
    """
  end

  @impl true
  def handle_event("typing", %{"message" => %{"content" => content}}, socket) do
    {:noreply, assign(socket, composer: content)}
  end

  def handle_event("send", %{"message" => %{"content" => content}}, socket) do
    content = content |> to_string() |> String.trim()

    case ChatSessions.submit(socket.assigns.session_id, content) do
      {:ok, _assistant_id} ->
        {:noreply,
         socket
         |> assign(composer: "")
         |> assign(messages: ChatSessions.messages(socket.assigns.session_id))}

      {:error, _reason} ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_info({:assistant_started, assistant_id}, socket) do
    {:noreply,
     update(socket, :messages, fn messages ->
       ensure_assistant_message(messages, assistant_id)
     end)}
  end

  def handle_info({:assistant_delta, assistant_id, delta_text}, socket) do
    {:noreply,
     update(socket, :messages, fn messages ->
       messages
       |> ensure_assistant_message(assistant_id)
       |> Enum.map(fn
         %{id: ^assistant_id} = msg -> %{msg | content: msg.content <> delta_text}
         msg -> msg
       end)
     end)}
  end

  def handle_info({:assistant_done, assistant_id, final_text}, socket) do
    {:noreply,
     update(socket, :messages, fn messages ->
       messages
       |> ensure_assistant_message(assistant_id)
       |> Enum.map(fn
         %{id: ^assistant_id} = msg -> %{msg | content: final_text, status: :complete}
         msg -> msg
       end)
     end)}
  end

  def handle_info({:assistant_error, assistant_id, error_text}, socket) do
    {:noreply,
     update(socket, :messages, fn messages ->
       messages
       |> ensure_assistant_message(assistant_id)
       |> Enum.map(fn
         %{id: ^assistant_id} = msg -> %{msg | content: error_text, status: :complete}
         msg -> msg
       end)
     end)}
  end

  defp connect_session_id(socket) do
    session = Phoenix.LiveView.get_connect_info(socket, :session) || %{}

    session["chat_session_id"] ||
      session[:chat_session_id] ||
      raise "chat_session_id missing from session"
  end

  defp ensure_assistant_message(messages, assistant_id) do
    if Enum.any?(messages, &(&1.id == assistant_id)) do
      messages
    else
      messages ++ [%{id: assistant_id, role: :assistant, content: "", status: :incomplete}]
    end
  end
end
