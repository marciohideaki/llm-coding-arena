defmodule ChatAppWeb.Layouts do
  @moduledoc """
  This module holds different layouts used by your application.

  See the `layouts` directory for all templates available.
  The "root" layout is rendered as part of the application
  router and provides the basic browser shell — html/head/body.
  The "app" layout is rendered as part of every Phoenix LiveView
  and is wrapped around the LiveView's own template.
  """
  use ChatAppWeb, :html

  embed_templates "layouts/*"
end
