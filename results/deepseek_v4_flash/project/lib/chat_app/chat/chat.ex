defmodule ChatApp.Chat do
  @moduledoc """
  The Chat context — manages rooms and messages.
  """
  import Ecto.Query, warn: false
  alias ChatApp.Repo
  alias ChatApp.Chat.{Room, Message}

  @doc """
  Lists all chat rooms ordered by insertion time (newest first).
  """
  def list_rooms do
    Repo.all(from r in Room, order_by: [desc: r.inserted_at])
  end

  @doc """
  Gets a single room by id. Raises if not found.
  """
  def get_room!(id), do: Repo.get!(Room, id)

  @doc """
  Creates a room.
  """
  def create_room(attrs \\ %{}) do
    %Room{}
    |> Room.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Deletes a room.
  """
  def delete_room(%Room{} = room) do
    Repo.delete(room)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for room changes.
  """
  def change_room(%Room{} = room, attrs \\ %{}) do
    Room.changeset(room, attrs)
  end

  @doc """
  Returns messages for a room, most recent first, limited to `limit`.
  """
  def list_messages(room_id, opts \\ []) do
    limit = Keyword.get(opts, :limit, 100)

    Repo.all(
      from m in Message,
        where: m.room_id == ^room_id,
        order_by: [desc: m.inserted_at],
        limit: ^limit
    )
    |> Enum.reverse()
  end

  @doc """
  Creates a message and broadcasts it via PubSub.
  """
  def create_message(attrs \\ %{}) do
    %Message{}
    |> Message.changeset(attrs)
    |> Repo.insert()
    |> broadcast_message()
  end

  defp broadcast_message({:ok, %Message{} = message}) do
    Phoenix.PubSub.broadcast(
      ChatApp.PubSub,
      "room:#{message.room_id}",
      {:new_message, message}
    )

    {:ok, message}
  end

  defp broadcast_message({:error, _} = error), do: error

  @doc """
  Returns an `%Ecto.Changeset{}` for message changes.
  """
  def change_message(%Message{} = message, attrs \\ %{}) do
    Message.changeset(message, attrs)
  end

  @doc """
  Subscribe to new messages in a room.
  """
  def subscribe_to_room(room_id) do
    Phoenix.PubSub.subscribe(ChatApp.PubSub, "room:#{room_id}")
  end

  @doc """
  Unsubscribe from a room.
  """
  def unsubscribe_from_room(room_id) do
    Phoenix.PubSub.unsubscribe(ChatApp.PubSub, "room:#{room_id}")
  end
end
