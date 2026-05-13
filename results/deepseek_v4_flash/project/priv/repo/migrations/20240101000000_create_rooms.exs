defmodule ChatApp.Repo.Migrations.CreateRooms do
  use Ecto.Migration

  def change do
    create table(:rooms, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :topic, :string

      timestamps(type: :utc_datetime)
    end

    create unique_index(:rooms, [:name])
  end
end