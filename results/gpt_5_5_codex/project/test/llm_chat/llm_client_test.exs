defmodule LlmChat.LLMClientTest do
  use ExUnit.Case, async: false

  import Mox

  alias LlmChat.LLMClient

  setup :set_mox_global
  setup :verify_on_exit!

  test "LLM client streams deltas and returns assistant content from last_message.content" do
    bypass = Bypass.open()
    previous_key = System.get_env("OPENROUTER_API_KEY")
    System.put_env("OPENROUTER_API_KEY", "test-key")

    on_exit(fn ->
      restore_env("OPENROUTER_API_KEY", previous_key)
    end)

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

    Bypass.expect(bypass, "POST", "/api/v1/chat/completions", fn conn ->
      conn = Plug.Conn.put_resp_header(conn, "content-type", "text/event-stream")
      conn = Plug.Conn.send_chunked(conn, 200)

      chunks = [
        sse_chunk(%{"role" => "assistant", "content" => "Hel"}),
        sse_chunk(%{"content" => "lo"}),
        "data: [DONE]\n\n"
      ]

      Enum.reduce(chunks, conn, fn chunk, conn ->
        {:ok, conn} = Plug.Conn.chunk(conn, chunk)
        conn
      end)
    end)

    chain = LLMClient.new_chain!() |> LLMClient.add_user_message("Say hello")

    {:ok, updated_chain} =
      LLMClient.run(chain, fn delta ->
        send(self(), {:delta, delta})
      end)

    assert_receive {:delta, "Hel"}
    assert_receive {:delta, "lo"}

    assert LLMClient.assistant_text(updated_chain) == "Hello"
  end

  defp restore_env(key, nil), do: System.delete_env(key)
  defp restore_env(key, value), do: System.put_env(key, value)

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
end
