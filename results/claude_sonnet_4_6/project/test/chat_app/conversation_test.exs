defmodule ChatApp.ConversationTest do
  @moduledoc """
  Tests for the `ChatApp.Conversation` GenServer.

  Uses a fake runner to test state transitions without making real LLM calls.
  """

  use ExUnit.Case, async: false

  alias ChatApp.Conversation

  setup do
    session_id = "test-" <> (:crypto.strong_rand_bytes(8) |> Base.url_encode64(padding: false))
    test_pid = self()

    fake_runner = fn _messages, opts ->
      send(test_pid, :runner_invoked)
      on_delta = Keyword.fetch!(opts, :on_delta)
      on_complete = Keyword.fetch!(opts, :on_complete)
      on_delta.("Pong!")
      on_complete.("Pong!")
      {:ok, "Pong!"}
    end

    Application.put_env(:chat_app, :runner, fake_runner)
    on_exit(fn -> Application.delete_env(:chat_app, :runner) end)

    {:ok, session_id: session_id}
  end

  test "starts with an empty message list", %{session_id: session_id} do
    {:ok, _pid} = Conversation.start_or_get(session_id)
    assert Conversation.messages(session_id) == []
  end

  test "send_user_message/3 triggers state transition to busy", %{session_id: session_id} do
    {:ok, _pid} = Conversation.start_or_get(session_id)
    :ok = Conversation.subscribe(session_id)

    {:ok, %{user_id: user_id, assistant_id: assistant_id}} =
      Conversation.send_user_message(session_id, "Ping?")

    assert is_binary(user_id)
    assert is_binary(assistant_id)

    # user_message_appended broadcast
    assert_receive {:conversation, ^session_id, {:user_message_appended, %{role: :user, content: "Ping?"}}},
                   500

    # assistant_started broadcast
    assert_receive {:conversation, ^session_id, {:assistant_started, ^assistant_id}}, 500

    # runner was invoked
    assert_receive :runner_invoked, 500
  end

  test "send_user_message/3 adds user message to state", %{session_id: session_id} do
    {:ok, _pid} = Conversation.start_or_get(session_id)

    {:ok, _ids} = Conversation.send_user_message(session_id, "Hello GenServer")

    # Give the runner time to complete
    :timer.sleep(200)

    messages = Conversation.messages(session_id)
    assert Enum.any?(messages, fn m -> m.role == :user and m.content == "Hello GenServer" end)
  end

  test "send_user_message/3 returns error when busy", %{session_id: session_id} do
    # Use a slow runner that blocks
    slow_runner = fn _messages, _opts ->
      :timer.sleep(5_000)
      {:ok, "too late"}
    end

    Application.put_env(:chat_app, :runner, slow_runner)

    {:ok, _pid} = Conversation.start_or_get(session_id)
    {:ok, _ids} = Conversation.send_user_message(session_id, "First message")

    # Second message should be rejected while busy
    result = Conversation.send_user_message(session_id, "Second message")
    assert result == {:error, :busy}
  end

  test "send_user_message/3 returns error for empty message", %{session_id: session_id} do
    {:ok, _pid} = Conversation.start_or_get(session_id)
    assert {:error, :empty} = Conversation.send_user_message(session_id, "   ")
  end

  test "reset/1 clears conversation history", %{session_id: session_id} do
    {:ok, _pid} = Conversation.start_or_get(session_id)

    {:ok, _ids} = Conversation.send_user_message(session_id, "To be cleared")
    :timer.sleep(200)

    assert length(Conversation.messages(session_id)) > 0

    :ok = Conversation.reset(session_id)
    assert Conversation.messages(session_id) == []
  end

  test "assistant reply is stored after completion", %{session_id: session_id} do
    {:ok, _pid} = Conversation.start_or_get(session_id)

    {:ok, _ids} = Conversation.send_user_message(session_id, "Ping?")

    assert_receive :runner_invoked, 500

    # Allow time for the runner task to complete and cast back
    :timer.sleep(200)

    messages = Conversation.messages(session_id)
    assert Enum.any?(messages, fn m -> m.role == :assistant and m.content == "Pong!" end)
  end
end
