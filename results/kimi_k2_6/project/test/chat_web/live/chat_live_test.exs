defmodule ChatWeb.ChatLiveTest do
  use ChatWeb.ConnCase

  import Phoenix.LiveViewTest

  describe "Index" do
    test "renders chat rooms page", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/")

      assert html =~ "Phoenix LiveView Chat"
      assert html =~ "Choose Your Username"
    end

    test "sets username and shows rooms", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/")

      assert lv
             |> form("form", %{"username" => "testuser"})
             |> render_submit() =~ "Welcome, testuser"

      assert render(lv) =~ "general"
      assert render(lv) =~ "random"
      assert render(lv) =~ "tech"
      assert render(lv) =~ "elixir"
    end

    test "validates empty username", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/")

      result =
        lv
        |> form("form", %{"username" => "  "})
        |> render_submit()

      assert result =~ "Username cannot be empty"
    end
  end

  describe "Show" do
    test "renders chat room", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/rooms/general")

      assert html =~ "# general"
      assert html =~ "Choose Your Username to Join #general"
    end

    test "sets username in room", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/rooms/general")

      assert lv
             |> form("form", %{"username" => "testuser"})
             |> render_submit() =~ "testuser"
    end

    test "sends a message", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/rooms/general")

      lv
      |> form("form", %{"username" => "testuser"})
      |> render_submit()

      assert lv
             |> form(".message-form form", %{"message" => %{"content" => "Hello everyone!"}})
             |> render_submit() =~ "Hello everyone!"
    end
  end
end
