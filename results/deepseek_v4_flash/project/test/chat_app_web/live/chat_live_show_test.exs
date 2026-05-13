defmodule ChatAppWeb.ChatLive.ShowTest do
  use ChatAppWeb.ConnCase

  import Phoenix.LiveViewTest

  alias ChatApp.Chat

  setup do
    {:ok, room} = Chat.create_room(%{name: "Test Room", topic: "Testing"})
    {:ok, %{room: room}}
  end

  test "disconnected and connected render", %{conn: conn, room: room} do
    {:ok, _show_live, disconnected_html} = live(conn, ~p"/rooms/#{room.id}")
    assert disconnected_html =~ "Test Room"
    assert disconnected_html =~ "Choose your username"
  end

  test "prompts for username", %{conn: conn, room: room} do
    {:ok, show_live, _html} = live(conn, ~p"/rooms/#{room.id}")
    assert show_live |> render() =~ "Choose your username"
  end
end