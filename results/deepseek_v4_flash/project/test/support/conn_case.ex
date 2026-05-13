defmodule ChatAppWeb.ConnCase do
  @moduledoc """
  Test helper for Phoenix connections.
  """
  use ExUnit.CaseTemplate

using do
    quote do
      import Phoenix.ConnTest
      import Phoenix.LiveViewTest

      alias ChatApp.Repo

      @endpoint ChatAppWeb.Endpoint
    end
  end
  end

  setup tags do
    ChatApp.DataCase.setup_sandbox(tags)
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end
end