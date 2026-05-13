defmodule ChatAppWeb.ErrorHTML do
  @moduledoc """
  This module is invoked by your endpoint in case of errors on HTML requests.
  """
  use ChatAppWeb, :html

  def render("404.html", assigns) do
    ~H"""
    <div class="flex items-center justify-center h-screen">
      <div class="text-center">
        <h1 class="text-6xl font-bold text-gray-300">404</h1>
        <p class="text-gray-500 mt-4">Page not found</p>
      </div>
    </div>
    """
  end

  def render("500.html", assigns) do
    ~H"""
    <div class="flex items-center justify-center h-screen">
      <div class="text-center">
        <h1 class="text-6xl font-bold text-gray-300">500</h1>
        <p class="text-gray-500 mt-4">Internal server error</p>
      </div>
    </div>
    """
  end

  def render(template, _assigns) do
    Phoenix.Controller.status_message_from_template(template)
  end
end
