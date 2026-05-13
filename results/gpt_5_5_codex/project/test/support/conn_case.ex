defmodule LlmChatWeb.ConnCase do
  @moduledoc false

  use ExUnit.CaseTemplate

  using do
    quote do
      use Phoenix.ConnTest

      import Plug.Conn
      import Phoenix.LiveViewTest

      @endpoint LlmChatWeb.Endpoint
    end
  end

  setup _tags do
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end
end

