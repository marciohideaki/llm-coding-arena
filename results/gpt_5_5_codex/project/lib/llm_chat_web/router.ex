defmodule LlmChatWeb.Router do
  use LlmChatWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {LlmChatWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug LlmChatWeb.Plugs.EnsureChatSession
  end

  scope "/", LlmChatWeb do
    pipe_through :browser

    live "/", ChatLive, :index
  end
end

