defmodule ChatAppWeb.ChatLive.Index do
  use ChatAppWeb, :live_view

  alias ChatApp.Chat
  alias ChatApp.Chat.Room

  def mount(_params, _session, socket) do
    rooms = Chat.list_rooms()

    socket =
      socket
      |> assign(:rooms, rooms)
      |> assign(:room_changeset, Chat.change_room(%Room{}))

    {:ok, socket}
  end

  def handle_params(params, _uri, socket) do
    {:noreply, apply_action(socket, socket.assigns.live_action, params)}
  end

  defp apply_action(socket, :new, _params) do
    socket
    |> assign(:page_title, "New Room")
    |> assign(:room_changeset, Chat.change_room(%Room{}))
  end

  defp apply_action(socket, :index, _params) do
    socket
    |> assign(:page_title, "Chat Rooms")
    |> assign(:room_changeset, nil)
  end

  def handle_event("create_room", %{"room" => room_params}, socket) do
    case Chat.create_room(room_params) do
      {:ok, room} ->
        socket =
          socket
          |> put_flash(:info, "Room created successfully")
          |> push_navigate(to: ~p"/rooms/#{room.id}")

        {:noreply, socket}

      {:error, changeset} ->
        {:noreply, assign(socket, :room_changeset, changeset)}
    end
  end

  def handle_event("delete", %{"id" => id}, socket) do
    room = Chat.get_room!(id)
    {:ok, _} = Chat.delete_room(room)

    {:noreply, assign(socket, :rooms, Chat.list_rooms())}
  end

  def render(assigns) do
    ~H"""
    <div class="max-w-4xl mx-auto px-4 py-8">
      <div class="flex items-center justify-between mb-8">
        <h1 class="text-3xl font-bold text-gray-900">Chat Rooms</h1>
        <.link
          patch={~p"/rooms/new"}
          class="inline-flex items-center px-4 py-2 bg-indigo-600 text-white rounded-lg hover:bg-indigo-700 transition-colors"
        >
          New Room
        </.link>
      </div>

      <div class="space-y-4">
        <div :for={room <- @rooms} class="bg-white rounded-lg shadow-sm border border-gray-200 p-6 hover:shadow-md transition-shadow">
          <div class="flex items-center justify-between">
            <div>
              <h2 class="text-xl font-semibold text-gray-900">
                <.link navigate={~p"/rooms/#{room.id}"} class="hover:text-indigo-600">
                  {room.name}
                </.link>
              </h2>
              <p :if={room.topic} class="text-sm text-gray-500 mt-1">{room.topic}</p>
            </div>
            <button
              phx-click="delete"
              phx-value-id={room.id}
              class="text-red-500 hover:text-red-700 transition-colors"
            >
              Delete
            </button>
          </div>
        </div>

        <div :if={@rooms == []} class="text-center py-16 text-gray-400">
          <p class="text-lg">No rooms yet. Create one to get started!</p>
        </div>
      </div>
    </div>
    """
  end
end