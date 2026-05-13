defmodule ChatAppWeb.ChatLive.IndexTest do
  use ChatAppWeb.ConnCase

  import Phoenix.LiveViewTest

  test "disconnected and connected render", %{conn: conn} do
    {:ok, page_live, disconnected_html} = live(conn, ~p"/rooms")
    assert disconnected_html =~ "Chat Rooms"
    assert render(page_live) =~ "Chat Rooms"
  end

  test "shows empty state when no rooms", %{conn: conn} do
    {:ok, page_live, _html} = live(conn, ~p"/rooms")
    assert page_live |> render() =~ "No rooms yet"
  end
end