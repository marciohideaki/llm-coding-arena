defmodule Chat.Messages.Message do
  use Ecto.Schema
  import Ecto.Changeset

  schema "messages" do
    field :content, :string
    field :username, :string
    field :room, :string

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(message, attrs) do
    message
    |> cast(attrs, [:content, :username, :room])
    |> validate_required([:content, :username, :room])
    |> validate_length(:content, max: 1000)
    |> validate_length(:username, max: 50)
  end
end