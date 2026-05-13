defmodule ChatWeb.ChatLive.Show do
  use ChatWeb, :live_view

  alias Chat.Messages
  alias Chat.Messages.Message

  @impl true
  def mount(%{"id" => room}, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(Chat.PubSub, "room:#{room}")
    end

    messages = Messages.list_messages(room)

    {:ok,
     socket
     |> assign(:room, room)
     |> assign(:messages, messages)
     |> assign(:username, nil)
     |> assign(:page_title, "# #{room}")
     |> assign(:form, to_form(Messages.Message.changeset(%Message{}, %{})))}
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
  def handle_event("send_message", %{"message" => message_params}, socket) do
    %{room: room, username: username} = socket.assigns

    attrs =
      message_params
      |> Map.put("room", room)
      |> Map.put("username", username)

    case Messages.create_message(attrs) do
      {:ok, message} ->
        Phoenix.PubSub.broadcast(Chat.PubSub, "room:#{room}", {:new_message, message})

        {:noreply,
         socket
         |> assign(:form, to_form(Message.changeset(%Message{}, %{})))
         |> push_event("scroll_bottom", %{})}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset))}
    end
  end

  @impl true
  def handle_info({:new_message, message}, socket) do
    messages = socket.assigns.messages ++ [message]
    {:noreply, assign(socket, :messages, messages)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="chat-room" id="chat-room" phx-hook="ChatScroll">
      <div class="room-header">
        <.link navigate={~p"/"} class="back-link">&larr; Back to Rooms</.link>
        <h1># <%= @room %></h1>
      </div>

      <%= if @username do %>
        <div class="messages-container" id="messages">
          <%= if @messages == [] do %>
            <p class="no-messages">No messages yet. Start the conversation!</p>
          <% else %>
            <%= for msg <- @messages do %>
              <div class="message">
                <div class="message-header">
                  <strong class="username"><%= msg.username %></strong>
                  <span class="timestamp">
                    <%= Calendar.strftime(msg.inserted_at, "%H:%M") %>
                  </span>
                </div>
                <p class="message-content"><%= msg.content %></p>
              </div>
            <% end %>
          <% end %>
        </div>

        <div class="message-form">
          <.form for={@form} phx-submit="send_message">
            <div class="input-group">
              <input
                type="text"
                name={@form[:content].name}
                value={@form[:content].value}
                placeholder="Type your message..."
                maxlength="1000"
                required
                class="message-input"
              />
              <button type="submit" class="send-button">Send</button>
            </div>
            <.error :for={err <- Phoenix.HTML.FormData.to_form(@form.source, []).errors}>
              <%= err %>
            </.error>
          </.form>
        </div>
      <% else %>
        <div class="username-form">
          <h2>Choose Your Username to Join #<%= @room %></h2>
          <form phx-submit="set_username">
            <input
              type="text"
              name="username"
              placeholder="Enter your username..."
              maxlength="50"
              required
            />
            <button type="submit">Join Room</button>
          </form>
        </div>
      <% end %>
    </div>
    """
  end
end