defmodule ChatApp.LLM do
  @moduledoc """
  Thin wrapper around the canonical `LangChain.ex` pipeline:

      ChatOpenAI.new!/1   -- configured for OpenRouter
        |> LLMChain.new!/1
        |> LLMChain.add_message/2
        |> LLMChain.run/1

  Streaming is enabled through the `:on_llm_new_delta` chain callback.
  Each `MessageDelta` is forwarded to the caller via the `notify/1`
  function passed in the options. The completed reply is returned from
  `LLMChain.run/1` and read off `chain.last_message.content`.

  The chat-model module is configurable (`config :chat_app, :chat_model`)
  so the test suite can swap in a Mox-defined mock that implements the
  `LangChain.ChatModels.ChatModel` behaviour.
  """

  require Logger

  alias LangChain.Chains.LLMChain
  alias LangChain.Message
  alias LangChain.MessageDelta

  @type message :: %{role: :user | :assistant | :system, content: String.t()}
  @type delta_callback :: (String.t() -> any())
  @type final_callback :: (String.t() -> any())

  @default_system_prompt "You are a concise, helpful assistant. Answer in plain prose."

  @doc """
  Build a configured chat-model struct.

  Reads the endpoint, model name and API key from application config.
  Streaming is enabled by default; the caller wires up `on_llm_new_delta`
  via `run/3`.

  In tests this can be short-circuited via the `:chat_model_override`
  application env — set it to a pre-built struct (e.g. one whose
  module is the Mox mock for `LangChain.ChatModels.ChatModel`) and
  the configured `new!/1` will not be called.
  """
  @spec build_chat_model(keyword()) :: struct()
  def build_chat_model(opts \\ []) do
    case Application.get_env(:chat_app, :chat_model_override) do
      nil ->
        chat_model_module = Application.fetch_env!(:chat_app, :chat_model)
        endpoint = Application.fetch_env!(:chat_app, :openrouter_endpoint)
        model = Application.fetch_env!(:chat_app, :openrouter_model)
        api_key = Application.get_env(:chat_app, :openrouter_api_key)

        attrs = %{
          endpoint: endpoint,
          model: model,
          api_key: api_key,
          stream: Keyword.get(opts, :stream, true),
          stream_options: %{include_usage: true},
          # OpenRouter's API surface is OpenAI-compatible, so ChatOpenAI is
          # the right adapter — we just point its endpoint at openrouter.ai.
          receive_timeout: 60_000
        }

        chat_model_module.new!(attrs)

      builder when is_function(builder, 1) ->
        builder.(opts)

      %_{} = struct ->
        struct
    end
  end

  @doc """
  Run a conversation through the chain.

  ## Parameters

    * `messages` — a list of `%{role: ..., content: ...}` maps. They are
      converted to LangChain `Message` structs in order. A system prompt
      is prepended if none is present.
    * `opts` — keyword list:
      * `:on_delta` — `(String.t() -> any())` callback fired for each
        streamed text fragment.
      * `:on_complete` — `(String.t() -> any())` fired with the final
        assembled assistant text on success.
      * `:system_prompt` — overrides the default system message.

  Returns `{:ok, full_text}` on success, `{:error, reason}` otherwise.
  """
  @spec run([message()], keyword()) :: {:ok, String.t()} | {:error, term()}
  def run(messages, opts \\ []) do
    on_delta = Keyword.get(opts, :on_delta, fn _ -> :ok end)
    on_complete = Keyword.get(opts, :on_complete, fn _ -> :ok end)
    system_prompt = Keyword.get(opts, :system_prompt, @default_system_prompt)

    chat_model = build_chat_model(stream: true)

    chain_messages = build_messages(messages, system_prompt)

    handlers = %{
      on_llm_new_delta: fn _chain, delta_or_deltas ->
        delta_or_deltas
        |> List.wrap()
        |> Enum.each(fn %MessageDelta{content: content} ->
          if is_binary(content) and content != "" do
            on_delta.(content)
          end
        end)
      end
    }

    chain =
      LLMChain.new!(%{
        llm: chat_model,
        callbacks: [handlers],
        verbose: false
      })
      |> LLMChain.add_messages(chain_messages)

    case LLMChain.run(chain) do
      {:ok, %LLMChain{last_message: %Message{content: content}}} ->
        full_text = stringify_content(content)
        on_complete.(full_text)
        {:ok, full_text}

      {:error, _chain, %{message: reason}} ->
        Logger.warning("LLM chain run failed: #{inspect(reason)}")
        {:error, reason}

      {:error, _chain, reason} ->
        Logger.warning("LLM chain run failed: #{inspect(reason)}")
        {:error, reason}
    end
  end

  # `messages` is the in-app shape (maps with :role/:content). Convert to
  # the `LangChain.Message` structs that `LLMChain.add_messages/2` expects.
  defp build_messages(messages, system_prompt) do
    has_system? = Enum.any?(messages, fn m -> m[:role] == :system end)

    base =
      if has_system? do
        []
      else
        [Message.new_system!(system_prompt)]
      end

    converted =
      Enum.map(messages, fn
        %{role: :user, content: content} -> Message.new_user!(content)
        %{role: :assistant, content: content} -> Message.new_assistant!(%{content: content})
        %{role: :system, content: content} -> Message.new_system!(content)
      end)

    base ++ converted
  end

  # Message.content can be a binary or a list of ContentParts. For our
  # text-only chat we collapse to a string.
  defp stringify_content(content) when is_binary(content), do: content

  defp stringify_content(parts) when is_list(parts) do
    parts
    |> Enum.map(fn
      %{type: :text, content: text} when is_binary(text) -> text
      %{content: text} when is_binary(text) -> text
      _ -> ""
    end)
    |> Enum.join()
  end

  defp stringify_content(nil), do: ""
end
