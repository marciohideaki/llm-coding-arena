# Script for populating the database. You can run it as:
#     mix run priv/repo/seeds.exs

alias Chat.Messages

rooms = ["general", "random", "tech", "elixir"]

for room <- rooms do
  Messages.create_message(%{
    content: "Welcome to the #{room} room! Start chatting.",
    username: "system",
    room: room
  })
end

IO.puts("Database seeded with welcome messages for #{length(rooms)} rooms.")
