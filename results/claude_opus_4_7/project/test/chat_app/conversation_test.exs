defmodule ChatApp.ConversationTest do
  @moduledoc """
  Tests for the per-session conversation GenServer.

  The runner is replaced with a synchronous in-test fake so we can
  assert state transitions deterministically without mocking
  `LLMChain.run/1` — these tests only exercise the GenServer's
  responsibilities, not the LLM wrapper.
  """
  use ExUnit.Case, async: false

  alias ChatApp.Conversation

  setup do
    test_pid = self()

    fake_runner = fn messages, opts ->
      send(test_pid, {:runner_invoked, messages, opts})
      on_delta = Keyword.fetch!(opts, :on_delta)
      on_complete = Keyword.fetch!(opts, :on_complete)
      on_delta.("Hello ")
      on_delta.("world")
      on_complete.("Hello world")
      {:ok, "Hello world"}
    end

    Application.put_env(:chat_app, :runner, fake_runner)
    on_exit(fn -> Application.delete_env(:chat_app, :runner) end)

    session_id = "test-" <> Base.url_encode64(:crypto.strong_rand_bytes(8), padding: false)
    :ok = Conversation.subscribe(session_id)

    {:ok, session_id: session_id}
  end

  test "starts empty and lazily creates a process per session", %{session_id: session_id} do
    assert Conversation.messages(session_id) == []
    refute Conversation.busy?(session_id)
  end

  test "appending a user message transitions state and broadcasts the assistant lifecycle",
       %{session_id: session_id} do
    {:ok, %{user_id: user_id, assistant_id: assistant_id}} =
      Conversation.send_user_message(session_id, "Hi there!")

    assert is_binary(user_id)
    assert is_binary(assistant_id)

    # The user message lands in the conversation immediately and the
    # assistant lifecycle events are broadcast in order.
    assert_receive {:conversation, ^session_id, {:user_message_appended, user_msg}}
    assert user_msg.role == :user
    assert user_msg.content == "Hi there!"

    assert_receive {:conversation, ^session_id, {:assistant_started, ^assistant_id}}
    assert_receive {:conversation, ^session_id, {:assistant_delta, ^assistant_id, "Hello "}}
    assert_receive {:conversation, ^session_id, {:assistant_delta, ^assistant_id, "world"}}
    assert_receive {:conversation, ^session_id, {:assistant_finished, ^assistant_id, "Hello world"}}

    # Final state: 2 messages in history, no longer busy.
    messages = Conversation.messages(session_id)
    assert length(messages) == 2
    assert [%{role: :user, content: "Hi there!"}, %{role: :assistant, content: "Hello world"}] = messages
    refute Conversation.busy?(session_id)
  end

  test "the runner is invoked with the conversation history", %{session_id: session_id} do
    {:ok, _} = Conversation.send_user_message(session_id, "first")
    assert_receive {:runner_invoked, history, _opts}
    assert [%{role: :user, content: "first"}] = history
  end

  test "rejects empty messages without changing state", %{session_id: session_id} do
    assert {:error, :empty} = Conversation.send_user_message(session_id, "   ")
    assert Conversation.messages(session_id) == []
    refute Conversation.busy?(session_id)
  end

  test "rejects concurrent submissions while busy", %{session_id: session_id} do
    # Replace the runner with one that blocks on a message we control,
    # so we can observe the GenServer's :busy state explicitly.
    parent = self()

    blocking_runner = fn _messages, opts ->
      on_complete = Keyword.fetch!(opts, :on_complete)
      send(parent, {:runner_started, self()})

      receive do
        :release ->
          on_complete.("done")
          {:ok, "done"}
      after
        5_000 -> {:error, :timeout}
      end
    end

    Application.put_env(:chat_app, :runner, blocking_runner)

    {:ok, _} = Conversation.send_user_message(session_id, "first")

    # Wait for the runner Task to actually start.
    assert_receive {:runner_started, runner_pid}, 500

    assert Conversation.busy?(session_id)
    assert {:error, :busy} = Conversation.send_user_message(session_id, "second")

    send(runner_pid, :release)

    assert_receive {:conversation, ^session_id, {:assistant_finished, _, "done"}}, 1_000
    refute Conversation.busy?(session_id)
  end

  test "reset clears history", %{session_id: session_id} do
    {:ok, _} = Conversation.send_user_message(session_id, "hi")
    assert_receive {:conversation, ^session_id, {:assistant_finished, _, _}}

    :ok = Conversation.reset(session_id)
    assert Conversation.messages(session_id) == []
    assert_receive {:conversation, ^session_id, :conversation_reset}
  end
end
