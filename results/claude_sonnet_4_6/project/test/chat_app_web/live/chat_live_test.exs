defmodule ChatAppWeb.ChatLiveTest do
  @moduledoc """
  LiveView integration tests for the chat surface at `/`.

  These tests use a fake runner (no LLM, no network) to exercise:
    - mounting and rendering an empty conversation
    - submitting a user message and observing it rendered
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
      on_delta.("Hello ")
      on_delta.("world!")
      on_complete.("Hello world!")
      {:ok, "Hello world!"}
    end

    Application.put_env(:chat_app, :runner, fake_runner)
    on_exit(fn -> Application.delete_env(:chat_app, :runner) end)

    :ok
  end

  test "mounts and renders an empty conversation", %{conn: conn} do
    {:ok, _view, html} = live(conn, "/")

    assert html =~ "AI Chat"
    assert html =~ "How can I help you today?"
    assert html =~ "Send a message"
  end

  test "submitting a user message renders it in the message log and streams a reply",
       %{conn: conn} do
    {:ok, view, _html} = live(conn, "/")

    rendered =
      view
      |> form("#composer", message: "Hello, model!")
      |> render_submit()

    assert rendered =~ "Hello, model!"
    assert_receive :runner_invoked, 500
    assert eventually_renders?(view, "Hello world!")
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
