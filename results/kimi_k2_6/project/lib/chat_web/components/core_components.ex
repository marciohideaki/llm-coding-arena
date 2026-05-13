defmodule ChatWeb.CoreComponents do
  use ChatWeb, :html

  attr :flash, :map, default: %{}, doc: "the map of flash messages to display"
  attr :title, :string, default: nil
  attr :kind, :atom, values: [:info, :error], doc: "used for colors and icon"
  attr :rest, :global, doc: "the arbitrary HTML attributes to add to the flash container"
  slot :inner_block, doc: "the optional inner block that renders the flash message"

  def flash(assigns) do
    ~H"""
    <div
      :if={msg = render_slot(@inner_block) || Phoenix.Flash.get(@flash, @kind)}
      id={@kind}
      role="alert"
      {@rest}
    >
      <p><%= msg %></p>
      <button type="button" aria-label="close">&times;</button>
    </div>
    """
  end

  def flash_group(assigns) do
    ~H"""
    <div id="flash-group">
      <.flash kind={:info} title="Success!" flash={@flash} />
      <.flash kind={:error} title="Error!" flash={@flash} />
    </div>
    """
  end

  attr :for, :any, required: true, doc: "the data structure for the form"
  attr :as, :any, default: nil, doc: "the server side parameter to collect all input under"
  attr :rest, :global
  slot :inner_block, required: true

  def simple_form(assigns) do
    ~H"""
    <.form :let={f} for={@for} as={@as} {@rest}>
      <%= render_slot(@inner_block, f) %>
    </.form>
    """
  end

  attr :field, :any, doc: "a form field struct retrieved from the form"

  def error(assigns) do
    ~H"""
    <p :if={msg = Phoenix.HTML.FormData.to_form(@field, []).errors} class="error">
      <%= msg %>
    </p>
    """
  end
end