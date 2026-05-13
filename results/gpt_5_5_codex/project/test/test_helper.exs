ExUnit.start()

Mox.defmock(LlmChat.LLM.ChatOpenAIMock, for: LlmChat.LLM.ChatOpenAIBehaviour)
Application.put_env(:llm_chat, :chat_openai_module, LlmChat.LLM.ChatOpenAIMock)

# Ensure tests never depend on a real OpenRouter key being present in the environment.
System.delete_env("OPENROUTER_API_KEY")
