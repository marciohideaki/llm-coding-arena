defmodule ChatAppWeb.ChatLiveTest do
  @moduledoc """
  LiveView integration tests for the chat surface at `/`.

  These tests use the test runner (no LLM, no network) so we can exercise:

    - mounting and rendering an empty conversation
    - submitting a user message and observing it in the rendered output
    - reset clearing the message stream
  """
  use ChatAppWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  setup do
    test_pid = self()

    fake_runner = fn _messages, opts ->
      send(test_pid, :runner_invoked)
      on_delta = Keyword.fetch!(opts, :on_delta)
      on_complete = Keyword.fetch!(opts, :on_complete)
      on_delta.("Hi ")
      on_delta.("there")
      on_complete.("Hi there")
      {:ok, "Hi there"}
    end

    Application.put_env(:chat_app, :runner, fake_runner)
    on_exit(fn -> Application.delete_env(:chat_app, :runner) end)

    :ok
  end

  test "mounts and renders an empty conversation", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/")

    # The chat surface is on screen.
    assert html =~ "ChatApp"
    # Empty-state copy is shown when there are no messages.
    assert html =~ "Start a conversation"
    # The composer textarea is present and the send button is enabled.
    assert html =~ "Send a message"
    assert html =~ "Send"
  end

  test "submitting a user message renders it in the message log and streams a reply",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")

    rendered =
      view
      |> form("#composer", message: "Hello, model")
      |> render_submit()

    # The user's message is in the rendered DOM.
    assert rendered =~ "Hello, model"

    # The fake runner was called by the conversation GenServer.
    assert_receive :runner_invoked, 500

    # Eventually the streamed reply appears in full.
    assert eventually_renders?(view, "Hi there")
  end

  test "submitting an empty message does not produce a runner call", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")

    view
    |> form("#composer", message: "   ")
    |> render_submit()

    refute_receive :runner_invoked, 200
  end

  test "reset clears the conversation history", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")

    view
    |> form("#composer", message: "first message")
    |> render_submit()

    assert_receive :runner_invoked, 500
    assert eventually_renders?(view, "first message")

    rendered = render_click(element(view, "button", "New chat"))
    refute rendered =~ "first message"
  end

  defp eventually_renders?(view, text, timeout_ms \\ 1_000) do
    deadline = System.monotonic_time(:millisecond) + timeout_ms
    do_eventually_renders(view, text, deadline)
  end

  defp do_eventually_renders(view, text, deadline) do
    if render(view) =~ text do
      true
    else
      if System.monotonic_time(:millisecond) >= deadline do
        false
      else
        Process.sleep(20)
        do_eventually_renders(view, text, deadline)
      end
    end
  end
end
