defmodule ChatWeb.RoomChannel do
  use ChatWeb, :channel

  alias Chat.Messages

  @impl true
  def join("room:" <> room_id, _payload, socket) do
    messages = Messages.list_messages(room_id)
    {:ok, %{messages: messages}, assign(socket, :room_id, room_id)}
  end

  @impl true
  def handle_in("new_msg", %{"content" => content, "username" => username}, socket) do
    room_id = socket.assigns.room_id

    case Messages.create_message(%{content: content, username: username, room: room_id}) do
      {:ok, message} ->
        broadcast!(socket, "new_msg", %{
          id: message.id,
          content: message.content,
          username: message.username,
          inserted_at: message.inserted_at
        })

        {:reply, :ok, socket}

      {:error, _changeset} ->
        {:reply, {:error, %{reason: "failed to create message"}}, socket}
    end
  end
end
