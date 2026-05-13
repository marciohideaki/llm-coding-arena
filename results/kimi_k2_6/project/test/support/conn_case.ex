defmodule ChatWeb.ConnCase do
  @moduledoc """
  This module defines the test case to be used by
  tests that require setting up a connection.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      use ChatWeb, :verified_routes

      import Plug.Conn
      import Phoenix.ConnTest
      import ChatWeb.ConnCase

      alias ChatWeb.Router.Helpers, as: Routes

      @endpoint ChatWeb.Endpoint
    end
  end

  setup tags do
    Chat.DataCase.setup_sandbox(tags)
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end
end
