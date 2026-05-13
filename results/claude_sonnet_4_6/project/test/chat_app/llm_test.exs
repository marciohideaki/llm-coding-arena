defmodule ChatApp.LLMTest do
  @moduledoc """
  Tests for the `ChatApp.LLM` wrapper around the LangChain pipeline.

  The `LangChain.ChatModels.ChatModel` behaviour is mocked via Mox so we
  exercise the real chain semantics — `LLMChain.new!/1`, `add_messages/2`,
  `run/1` and the `:on_llm_new_delta` callback wiring — without making
  any HTTP calls. We do NOT mock `LLMChain.run/1` directly; we mock the
  chat model that the chain calls into, returning a list of `MessageDelta`
  structs the way a streaming response does in production.
  """

  use ExUnit.Case, async: false

  import Mox
  setup :verify_on_exit!

  alias ChatApp.LLM
  alias ChatApp.LLM.ChatModelMock
  alias LangChain.Callbacks
  alias LangChain.MessageDelta

  # The ChatModel behaviour defines `call/3`, `serialize_config/1`, and
  # `restore_from_map/1`. We inject a pre-built fake struct via the
  # `:chat_model_override` application env to avoid needing to mock `new!/1`
  # (which is not part of the behaviour).
  setup do
    on_exit(fn -> Application.delete_env(:chat_app, :chat_model_override) end)
    :ok
  end

  defp build_fake_model(callbacks \\ []) do
    %{__struct__: ChatModelMock, callbacks: callbacks}
  end

  test "build_chat_model/1 returns the override struct when configured" do
    Application.put_env(:chat_app, :chat_model_override, fn opts ->
      assert Keyword.get(opts, :stream, true) == true
      build_fake_model()
    end)

    model = LLM.build_chat_model()
    assert model.__struct__ == ChatModelMock
  end

  test "run/2 invokes the chain, fires on_llm_new_delta per token, and assembles final reply" do
    Application.put_env(:chat_app, :chat_model_override, fn _opts -> build_fake_model() end)

    # Mox stub for `call/3` — simulates streaming by firing callbacks and
    # returning a list of MessageDelta structs (which the chain assembles).
    expect(ChatModelMock, :call, fn model, messages, _tools ->
      assert Enum.any?(messages, fn m -> m.role == :user and m.content == "Ping?" end)
      assert Enum.any?(messages, fn m -> m.role == :system end)

      fragments = ["Pon", "g!"]

      deltas =
        for {f, idx} <- Enum.with_index(fragments) do
          status = if idx == length(fragments) - 1, do: :complete, else: :incomplete

          delta =
            MessageDelta.new!(%{
              role: :assistant,
              content: f,
              status: status,
              index: 0
            })

          # Fire the chain's on_llm_new_delta callback, as the real ChatOpenAI
          # streaming code does when it receives a token from the API.
          Callbacks.fire(model.callbacks, :on_llm_new_delta, [delta])
          delta
        end

      {:ok, deltas}
    end)

    test_pid = self()
    on_delta = fn fragment -> send(test_pid, {:delta, fragment}) end
    on_complete = fn full -> send(test_pid, {:complete, full}) end

    assert {:ok, "Pong!"} =
             LLM.run(
               [%{role: :user, content: "Ping?"}],
               on_delta: on_delta,
               on_complete: on_complete
             )

    assert_received {:delta, "Pon"}
    assert_received {:delta, "g!"}
    assert_received {:complete, "Pong!"}
  end

  test "run/2 surfaces chain errors as {:error, reason}" do
    Application.put_env(:chat_app, :chat_model_override, fn _opts -> build_fake_model() end)

    expect(ChatModelMock, :call, fn _model, _messages, _tools ->
      {:error, LangChain.LangChainError.exception(message: "upstream 502")}
    end)

    assert {:error, "upstream 502"} =
             LLM.run([%{role: :user, content: "hello"}], on_delta: fn _ -> :ok end)
  end

  test "run/2 prepends a system message if none present" do
    Application.put_env(:chat_app, :chat_model_override, fn _opts -> build_fake_model() end)

    expect(ChatModelMock, :call, fn model, messages, _tools ->
      assert Enum.any?(messages, fn m -> m.role == :system end)

      delta = MessageDelta.new!(%{role: :assistant, content: "ok", status: :complete, index: 0})
      Callbacks.fire(model.callbacks, :on_llm_new_delta, [delta])
      {:ok, [delta]}
    end)

    {:ok, _} = LLM.run([%{role: :user, content: "test"}], on_delta: fn _ -> :ok end)
  end
end
