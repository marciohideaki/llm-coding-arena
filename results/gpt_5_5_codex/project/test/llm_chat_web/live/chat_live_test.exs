defmodule LlmChatWeb.ChatLiveTest do
  use LlmChatWeb.ConnCase, async: false

  test "mount renders empty conversation", %{conn: conn} do
    conn = Plug.Test.init_test_session(conn, %{"chat_session_id" => "lv-empty"})

    {:ok, _view, html} = live(conn, "/")
    assert html =~ "Start a conversation."
  end
end
