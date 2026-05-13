defmodule Chat.MessagesTest do
  use Chat.DataCase

  alias Chat.Messages
  alias Chat.Messages.Message

  describe "messages" do
    test "list_messages/1 returns messages for a room ordered by time" do
      {:ok, msg1} = Messages.create_message(%{content: "Hello", username: "user1", room: "general"})
      {:ok, msg2} = Messages.create_message(%{content: "Hi", username: "user2", room: "general"})
      {:ok, _} = Messages.create_message(%{content: "Other", username: "user3", room: "other"})

      messages = Messages.list_messages("general")
      assert length(messages) == 2
      assert Enum.map(messages, & &1.id) == [msg1.id, msg2.id]
    end

    test "create_message/1 with valid data creates a message" do
      assert {:ok, %Message{} = message} = Messages.create_message(%{
        content: "Hello world",
        username: "testuser",
        room: "general"
      })

      assert message.content == "Hello world"
      assert message.username == "testuser"
      assert message.room == "general"
    end

    test "create_message/1 with invalid data returns error changeset" do
      assert {:error, %Ecto.Changeset{}} = Messages.create_message(%{content: nil, username: nil, room: nil})
    end

    test "create_message/1 with long content returns error" do
      long_content = String.duplicate("a", 1001)

      assert {:error, %Ecto.Changeset{}} = Messages.create_message(%{
        content: long_content,
        username: "user",
        room: "general"
      })
    end

    test "get_message!/1 returns the message" do
      {:ok, message} = Messages.create_message(%{content: "Test", username: "user", room: "general"})
      assert Messages.get_message!(message.id).id == message.id
    end

    test "delete_message/1 deletes the message" do
      {:ok, message} = Messages.create_message(%{content: "Test", username: "user", room: "general"})
      assert {:ok, %Message{}} = Messages.delete_message(message)
      assert_raise Ecto.NoResultsError, fn -> Messages.get_message!(message.id) end
    end
  end
end
