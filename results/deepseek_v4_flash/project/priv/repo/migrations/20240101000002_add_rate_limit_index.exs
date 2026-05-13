defmodule ChatApp.Repo.Migrations.AddRateLimitIndexToMessages do
  use Ecto.Migration

  def change do
    create index(:messages, [:username, :inserted_at])
  end
end