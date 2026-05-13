defmodule ChatApp.Chat.Message do
  use Ecto.Schema
  import Ecto.Changeset

  schema "messages" do
    field :username, :string
    field :body, :string
    belongs_to :room, ChatApp.Chat.Room

    timestamps(type: :utc_datetime)
  end

  def changeset(message, attrs) do
    message
    |> cast(attrs, [:username, :body, :room_id])
    |> validate_required([:username, :body, :room_id])
    |> validate_length(:username, min: 1, max: 50)
    |> validate_length(:body, min: 1, max: 2000)
    |> foreign_key_constraint(:room_id)
  end
end
