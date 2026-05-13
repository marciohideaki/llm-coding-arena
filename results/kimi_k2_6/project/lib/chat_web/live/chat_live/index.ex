defmodule ChatWeb.ChatLive.Index do
  use ChatWeb, :live_view

  alias Chat.Messages

  @default_rooms ["general", "random", "tech", "elixir"]

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:rooms, @default_rooms)
     |> assign(:username, nil)
     |> assign(:page_title, "Chat Rooms")}
  end

  @impl true
  def handle_params(_params, _uri, socket) do
    {:noreply, socket}
  end

  @impl true
  def handle_event("set_username", %{"username" => username}, socket) do
    trimmed = String.trim(username)

    if trimmed == "" do
      {:noreply, put_flash(socket, :error, "Username cannot be empty")}
    else
      {:noreply, assign(socket, :username, trimmed)}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="chat-container">
      <h1>Phoenix LiveView Chat</h1>

      <%= if @username do %>
        <p class="welcome">Welcome, <strong><%= @username %></strong>!</p>

        <h2>Join a Room</h2>
        <div class="rooms-grid">
          <%= for room <- @rooms do %>
            <.link navigate={~p"/rooms/#{room}"} class="room-card">
              <h3># <%= room %></h3>
              <p>Click to join the conversation</p>
            </.link>
          <% end %>
        </div>
      <% else %>
        <div class="username-form">
          <h2>Choose Your Username</h2>
          <form phx-submit="set_username">
            <input
              type="text"
              name="username"
              placeholder="Enter your username..."
              maxlength="50"
              required
            />
            <button type="submit">Join Chat</button>
          </form>
        </div>
      <% end %>
    </div>
    """
  end
end