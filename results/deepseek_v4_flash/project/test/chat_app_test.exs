defmodule ChatApp.ChatTest do
  use ChatApp.DataCase

  alias ChatApp.Chat
  alias ChatApp.Chat.{Room, Message}

  describe "rooms" do
    test "list_rooms/0 returns empty list initially" do
      assert Chat.list_rooms() == []
    end

    test "create_room/1 with valid data creates a room" do
      assert {:ok, %Room{} = room} = Chat.create_room(%{name: "General", topic: "General chat"})
      assert room.name == "General"
      assert room.topic == "General chat"
    end

    test "create_room/1 with invalid data returns error changeset" do
      assert {:error, %Ecto.Changeset{}} = Chat.create_room(%{name: nil})
    end
  end

  describe "messages" do
    setup do
      {:ok, room} = Chat.create_room(%{name: "Test Room"})
      %{room: room}
    end

    test "list_messages/1 returns empty for new room", %{room: room} do
      assert Chat.list_messages(room.id) == []
    end

    test "create_message/1 with valid data creates a message", %{room: room} do
      attrs = %{username: "alice", body: "Hello!", room_id: room.id}
      assert {:ok, %Message{} = message} = Chat.create_message(attrs)
      assert message.username == "alice"
      assert message.body == "Hello!"
      assert message.room_id == room.id
    end

    test "create_message/1 broadcasts via PubSub", %{room: room} do
      Chat.subscribe_to_room(room.id)
      attrs = %{username: "bob", body: "Hi!", room_id: room.id}

      assert {:ok, %Message{} = message} = Chat.create_message(attrs)
      assert_receive {:new_message, ^message}
    end
  end
end