defmodule LlmChat.LLMClient do
  @moduledoc false

  @openrouter_endpoint "https://openrouter.ai/api/v1/chat/completions"
  @openrouter_model "anthropic/claude-sonnet-4.6"

  alias LangChain.Chains.LLMChain
  alias LangChain.ChatModels.ChatOpenAI
  alias LangChain.Message
  alias LangChain.Message.ContentPart

  @spec new_chain!() :: LLMChain.t()
  def new_chain! do
    system =
      Message.new_system!(
        "You are a helpful assistant. Keep answers concise unless asked to expand."
      )

    llm =
      chat_openai_module().new!(%{
        endpoint: @openrouter_endpoint,
        model: @openrouter_model,
        stream: true,
        api_key: System.fetch_env!("OPENROUTER_API_KEY")
      })

    LLMChain.new!(%{llm: llm, messages: [system]})
  end

  @spec add_user_message(LLMChain.t(), String.t()) :: LLMChain.t()
  def add_user_message(%LLMChain{} = chain, content) when is_binary(content) do
    LLMChain.add_message(chain, Message.new_user!(content))
  end

  @spec run(LLMChain.t(), (String.t() -> any())) ::
          {:ok, LLMChain.t()} | {:error, term()} | {:error, LLMChain.t(), term()}
  def run(%LLMChain{} = chain, on_delta_fun) when is_function(on_delta_fun, 1) do
    handler = %{
      on_llm_new_delta: fn _ctx, deltas ->
        Enum.each(deltas, fn delta ->
          delta_text = ContentPart.content_to_string(delta.content)

          if is_binary(delta_text) and delta_text != "" do
            on_delta_fun.(delta_text)
          end
        end)
      end
    }

    chain
    |> LLMChain.add_callback(handler)
    |> LLMChain.run()
    |> normalize_run_result()
  end

  @spec assistant_text(LLMChain.t()) :: String.t()
  def assistant_text(%LLMChain{} = chain) do
    chain.last_message
    |> Map.fetch!(:content)
    |> ContentPart.content_to_string()
  end

  @spec cleanup_chain(LLMChain.t()) :: LLMChain.t()
  def cleanup_chain(%LLMChain{} = chain) do
    %LLMChain{chain | callbacks: []}
  end

  @spec chat_openai_module() :: module()
  def chat_openai_module do
    Application.get_env(:llm_chat, :chat_openai_module, ChatOpenAI)
  end

  defp normalize_run_result({:ok, %LLMChain{} = chain}), do: {:ok, chain}
  defp normalize_run_result({:ok, %LLMChain{} = chain, _extra}), do: {:ok, chain}
  defp normalize_run_result({:error, %LLMChain{} = chain, error}), do: {:error, chain, error}
  defp normalize_run_result({:pause, %LLMChain{} = chain}), do: {:error, chain, :paused}
  defp normalize_run_result({:interrupt, %LLMChain{} = chain, extra}), do: {:error, chain, {:interrupt, extra}}
  defp normalize_run_result(other), do: {:error, other}
end
