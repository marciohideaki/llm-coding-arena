defmodule LlmChat.ChatSessionTest do
  use ExUnit.Case, async: false

  import Mox

  alias LlmChat.ChatSessions

  setup :set_mox_global
  setup :verify_on_exit!

  test "submitting a user message updates GenServer state (placeholder) and completes" do
    bypass = Bypass.open()
    test_pid = self()

    expect(LlmChat.LLM.ChatOpenAIMock, :new!, fn attrs ->
      assert attrs.endpoint == "https://openrouter.ai/api/v1/chat/completions"
      assert attrs.model == "anthropic/claude-sonnet-4.6"
      assert attrs.stream == true
      assert attrs.api_key == "test-key"

      LangChain.ChatModels.ChatOpenAI.new!(%{
        endpoint: "http://localhost:#{bypass.port}/api/v1/chat/completions",
        model: attrs.model,
        stream: true,
        api_key: attrs.api_key
      })
    end)

    previous_key = System.get_env("OPENROUTER_API_KEY")
    System.put_env("OPENROUTER_API_KEY", "test-key")

    on_exit(fn ->
      restore_env("OPENROUTER_API_KEY", previous_key)
    end)

    Bypass.expect(bypass, "POST", "/api/v1/chat/completions", fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      assert body =~ "\"model\":\"anthropic/claude-sonnet-4.6\""

      send(test_pid, {:llm_request, self()})

      receive do
        :continue -> :ok
      after
        2_000 -> raise "test did not continue streaming"
      end

      conn = Plug.Conn.put_resp_header(conn, "content-type", "text/event-stream")
      conn = Plug.Conn.send_chunked(conn, 200)

      chunks = [
        sse_chunk(%{"role" => "assistant", "content" => "Hi"}),
        sse_chunk(%{"content" => "!"}),
        "data: [DONE]\n\n"
      ]

      Enum.reduce(chunks, conn, fn chunk, conn ->
        {:ok, conn} = Plug.Conn.chunk(conn, chunk)
        conn
      end)
    end)

    session_id = "state-session"
    {:ok, pid} = ChatSessions.get_or_start(session_id)

    assert {:ok, assistant_id} = ChatSessions.submit(session_id, "Hello")

    assert_receive {:llm_request, handler_pid}, 2_000

    state = :sys.get_state(pid)
    assert state.in_flight? == true
    assert length(state.messages) == 2
    assert Enum.at(state.messages, 0).role == :user
    assert Enum.at(state.messages, 0).content == "Hello"
    assert Enum.at(state.messages, 1).role == :assistant
    assert Enum.at(state.messages, 1).id == assistant_id
    assert Enum.at(state.messages, 1).status == :incomplete
    assert Enum.at(state.messages, 1).content == ""

    send(handler_pid, :continue)

    wait_until(fn ->
      state = :sys.get_state(pid)

      state.in_flight? == false and
        Enum.at(state.messages, 1).status == :complete and
        Enum.at(state.messages, 1).content == "Hi!"
    end)
  end

  defp sse_chunk(map) do
    json =
      Jason.encode!(%{
        "id" => "x",
        "object" => "chat.completion.chunk",
        "choices" => [
          %{
            "index" => 0,
            "delta" => map,
            "finish_reason" => nil
          }
        ]
      })

    "data: " <> json <> "\n\n"
  end

  defp restore_env(key, nil), do: System.delete_env(key)
  defp restore_env(key, value), do: System.put_env(key, value)

  defp wait_until(fun, timeout_ms \\ 2_000) when is_function(fun, 0) do
    deadline = System.monotonic_time(:millisecond) + timeout_ms
    do_wait_until(fun, deadline)
  end

  defp do_wait_until(fun, deadline) do
    if fun.() do
      :ok
    else
      if System.monotonic_time(:millisecond) < deadline do
        Process.sleep(10)
        do_wait_until(fun, deadline)
      else
        flunk("condition was not met within timeout")
      end
    end
  end
end
