defmodule ChatAppWeb.CoreComponents do
  use ChatAppWeb, :html

  attr :id, :string, default: nil
  attr :flash, :map, required: true
  attr :title, :string, default: nil

  def flash_group(assigns) do
    ~H"""
    <div id={@id || "flash-group"} class="fixed top-4 right-4 z-50 space-y-2">
      <.flash
        :for={{kind, msg} <- @flash}
        kind={kind}
        msg={msg}
      />
    </div>
    """
  end

  attr :kind, :string, required: true
  attr :msg, :string, required: true

  def flash(assigns) do
    ~H"""
    <div
      class={
        "px-4 py-3 rounded-lg shadow-lg text-white text-sm " <>
        if(@kind == "info", do: "bg-indigo-600", else: "bg-red-600")
      }
      phx-click="lv:clear-flash"
      phx-value-key={@kind}
    >
      {@msg}
    </div>
    """
  end

  attr :title, :string, default: nil

  def live_title(assigns) do
    ~H"""
    <title>{if @title, do: "#{@title} — Chat App", else: "Chat App"}</title>
    """
  end
end