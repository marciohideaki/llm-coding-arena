defmodule ChatApp.LLM do
  @moduledoc """
  Thin wrapper around the canonical LangChain.ex pipeline for OpenRouter.

  Uses:
  - `LangChain.ChatModels.ChatOpenAI.new!/1` configured with the OpenRouter base URL
  - `LangChain.Chains.LLMChain.new!/1` to hold the conversation
  - `LangChain.Message.new_user!/1` and `LangChain.Message.new_system!/1` for messages
  - `LLMChain.add_message/2` and `LLMChain.run/1` for execution
  - Response read off `chain.last_message.content`

  Streaming is enabled via the `:on_llm_new_delta` chain callback.
  Each `MessageDelta` token is forwarded to the caller via the `on_delta` function.

  The chat model is configurable via `config :chat_app, :chat_model` so the test
  suite can swap in a Mox mock that implements `LangChain.ChatModels.ChatModel`.
  """

  require Logger

  alias LangChain.Chains.LLMChain
  alias LangChain.Message
  alias LangChain.MessageDelta

  @type message :: %{role: :user | :assistant | :system, content: String.t()}

  @default_system_prompt "You are a helpful AI assistant."
  @openrouter_endpoint "https://openrouter.ai/api/v1/chat/completions"
  @model "anthropic/claude-sonnet-4.6"

  @doc """
  Build a configured chat-model struct.

  Reads `OPENROUTER_API_KEY` from the environment at call time. In tests,
  `:chat_model_override` can be set to a pre-built struct (e.g. a Mox mock
  struct implementing `LangChain.ChatModels.ChatModel`) to skip HTTP calls.
  """
  @spec build_chat_model(keyword()) :: struct()
  def build_chat_model(opts \\ []) do
    case Application.get_env(:chat_app, :chat_model_override) do
      nil ->
        chat_model_module = Application.get_env(:chat_app, :chat_model, LangChain.ChatModels.ChatOpenAI)

        endpoint =
          Application.get_env(:chat_app, :openrouter_endpoint, @openrouter_endpoint)

        model = Application.get_env(:chat_app, :openrouter_model, @model)
        api_key = System.get_env("OPENROUTER_API_KEY") || ""

        attrs = %{
          endpoint: endpoint,
          model: model,
          api_key: api_key,
          stream: Keyword.get(opts, :stream, true),
          receive_timeout: 120_000
        }

        chat_model_module.new!(attrs)

      builder when is_function(builder, 1) ->
        builder.(opts)

      %_{} = struct ->
        struct
    end
  end

  @doc """
  Run a conversation through the LangChain pipeline.

  ## Parameters

    * `messages` — list of `%{role: ..., content: ...}` maps. A system message is
      prepended if none is present.
    * `opts`:
      * `:on_delta` — `(String.t() -> any())` called for each streamed token fragment.
      * `:on_complete` — `(String.t() -> any())` called with the final assembled text.
      * `:system_prompt` — overrides the default system message.

  Returns `{:ok, full_text}` on success or `{:error, reason}` on failure.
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
        |> Enum.each(fn
          %MessageDelta{content: content} when is_binary(content) and content != "" ->
            on_delta.(content)

          _ ->
            :ok
        end)
      end
    }

    chain =
      LLMChain.new!(%{llm: chat_model, verbose: false})
      |> LLMChain.add_callback(handlers)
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
        {:error, inspect(reason)}
    end
  end

  # Build LangChain Message structs from our internal message map format.
  # Prepend a system message unless one is already present.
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

  # Collapse string or list-of-ContentPart content to a plain string.
  defp stringify_content(content) when is_binary(content), do: content

  defp stringify_content(parts) when is_list(parts) do
    Enum.map_join(parts, fn
      %{type: :text, content: text} when is_binary(text) -> text
      %{content: text} when is_binary(text) -> text
      _ -> ""
    end)
  end

  defp stringify_content(nil), do: ""
end
