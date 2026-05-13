ExUnit.start()

# Mox-defined mock for the ChatModel behaviour — used by ChatApp.LLM
# tests so we never make real network calls. The mock is wired in via
# `config :chat_app, :chat_model, ChatApp.LLM.ChatModelMock` in
# `config/test.exs`.
Mox.defmock(ChatApp.LLM.ChatModelMock, for: LangChain.ChatModels.ChatModel)
