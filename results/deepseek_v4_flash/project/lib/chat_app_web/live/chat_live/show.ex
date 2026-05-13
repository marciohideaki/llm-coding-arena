defmodule ChatAppWeb.ChatLive.Show do
  use ChatAppWeb, :live_view

  alias ChatApp.Chat
  alias ChatApp.Chat.Message

  def mount(_params, _session, socket) do
    socket =
      socket
      |> assign(:username, nil)
      |> assign(:messages, [])
      |> assign(:message_body, "")
      |> assign(:message_changeset, Chat.change_message(%Message{}))

    {:ok, socket}
  end

  def handle_params(%{"id" => id}, _uri, socket) do
    room = Chat.get_room!(id)
    messages = Chat.list_messages(id)
    Chat.subscribe_to_room(id)

    socket =
      socket
      |> assign(:room, room)
      |> assign(:messages, messages)
      |> assign(:page_title, room.name)

    {:noreply, socket}
  end

  def handle_info({:new_message, message}, socket) do
    {:noreply, assign(socket, :messages, socket.assigns.messages ++ [message])}
  end

  def handle_event("set_username", %{"username" => username}, socket) do
    {:noreply, assign(socket, :username, username)}
  end

  def handle_event("send_message", %{"message" => message_params}, socket) do
    attrs =
      message_params
      |> Map.put("room_id", socket.assigns.room.id)
      |> Map.put("username", socket.assigns.username)

    case Chat.create_message(attrs) do
      {:ok, _message} ->
        {:noreply, assign(socket, :message_body, "")}

      {:error, changeset} ->
        {:noreply, assign(socket, :message_changeset, changeset)}
    end
  end

  def handle_event("validate_message", %{"message" => message_params}, socket) do
    changeset =
      %Message{}
      |> Message.changeset(
        message_params
        |> Map.put("room_id", socket.assigns.room.id)
        |> Map.put("username", socket.assigns.username)
      )
      |> Map.put(:action, :validate)

    {:noreply, assign(socket, :message_changeset, changeset)}
  end

  def render(assigns) do
    ~H"""
    <div class="max-w-4xl mx-auto px-4 py-8">
      <div class="mb-4">
        <.link navigate={~p"/rooms"} class="text-indigo-600 hover:text-indigo-800">
          &larr; Back to Rooms
        </.link>
      </div>

      <div class="bg-white rounded-lg shadow-sm border border-gray-200 overflow-hidden">
        <div class="p-6 border-b border-gray-200">
          <h1 class="text-2xl font-bold text-gray-900">{@room.name}</h1>
          <p :if={@room.topic} class="text-sm text-gray-500 mt-1">{@room.topic}</p>
        </div>

        <div :if={is_nil(@username)} class="p-6">
          <h2 class="text-lg font-semibold text-gray-900 mb-4">Choose your username</h2>
          <form phx-submit="set_username" class="flex gap-2">
            <input
              type="text"
              name="username"
              placeholder="Enter your username"
              required
              class="flex-1 px-4 py-2 border border-gray-300 rounded-lg focus:ring-2 focus:ring-indigo-500 focus:border-indigo-500"
            />
            <button
              type="submit"
              class="px-6 py-2 bg-indigo-600 text-white rounded-lg hover:bg-indigo-700 transition-colors"
            >
              Join Chat
            </button>
          </form>
        </div>

        <div :if={!is_nil(@username)} class="flex flex-col h-[500px]">
          <div class="flex-1 overflow-y-auto p-6 space-y-3 bg-gray-50" phx-update="append" id="messages">
            <div
              :for={message <- @messages}
              id={"message-#{message.id}"}
              class={"flex " <> if(message.username == @username, do: "justify-end", else: "justify-start")}
            >
              <div class={
                "max-w-[70%] rounded-lg px-4 py-2 " <>
                if(message.username == @username,
                  do: "bg-indigo-600 text-white",
                  else: "bg-white border border-gray-200 text-gray-900")
              }>
                <p class={"text-xs font-semibold mb-1 " <> if(message.username == @username, do: "text-indigo-200", else: "text-gray-500")}>
                  {message.username}
                </p>
                <p class="text-sm">{message.body}</p>
                <p class={"text-xs mt-1 " <> if(message.username == @username, do: "text-indigo-200", else: "text-gray-400")}>
                  {format_time(message.inserted_at)}
                </p>
              </div>
            </div>
          </div>

          <div class="border-t border-gray-200 p-4">
            <form phx-submit="send_message" class="flex gap-2">
              <input
                type="text"
                name="message[body]"
                value={@message_body}
                placeholder="Type a message..."
                class="flex-1 px-4 py-2 border border-gray-300 rounded-lg focus:ring-2 focus:ring-indigo-500 focus:border-indigo-500"
              />
              <button
                type="submit"
                class="px-6 py-2 bg-indigo-600 text-white rounded-lg hover:bg-indigo-700 transition-colors"
              >
                Send
              </button>
            </form>
          </div>
        </div>
      </div>
    </div>
    """
  end

  defp format_time(nil), do: ""

  defp format_time(datetime) do
    Calendar.strftime(datetime, "%H:%M")
  end
end