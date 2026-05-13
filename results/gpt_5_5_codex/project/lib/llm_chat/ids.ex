defmodule LlmChat.Ids do
  @moduledoc false

  @spec new() :: String.t()
  def new do
    :crypto.strong_rand_bytes(16)
    |> Base.url_encode64(padding: false)
  end
end

