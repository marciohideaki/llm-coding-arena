defmodule ChatApp.DataCase do
  @moduledoc """
  Test helper for Ecto data operations.
  """
  use ExUnit.CaseTemplate

  using do
    quote do
      alias ChatApp.Repo
    end
  end

  setup tags do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(ChatApp.Repo)

    unless tags[:async] do
      Ecto.Adapters.SQL.Sandbox.mode(ChatApp.Repo, {:shared, self()})
    end

    :ok
  end

  def setup_sandbox(tags) do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(ChatApp.Repo)

    unless tags[:async] do
      Ecto.Adapters.SQL.Sandbox.mode(ChatApp.Repo, {:shared, self()})
    end
  end
end