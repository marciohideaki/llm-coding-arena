defmodule ChatAppWeb.Router do
  use ChatAppWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {ChatAppWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", ChatAppWeb do
    pipe_through :browser

    live "/", ChatLive.Index, :index
    live "/rooms", ChatLive.Index, :index
    live "/rooms/new", ChatLive.Index, :new
    live "/rooms/:id", ChatLive.Show, :show
  end
end