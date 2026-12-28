"""Chooses the model from the settings. The agent never knows which one it got."""
import json
import time

from langchain.chat_models import init_chat_model
from langchain_core.language_models.chat_models import BaseChatModel
from langchain_core.messages import AIMessage, AIMessageChunk
from langchain_core.outputs import ChatGeneration, ChatGenerationChunk, ChatResult


def make_model(settings):
    """Give the practice model, a local model or a cloud model. Never print the result: it can hold the key."""
    if settings.model == "practice":
        return PracticeModel()
    local = not settings.model_key
    return init_chat_model(
        settings.model, base_url=settings.model_url, temperature=0, reasoning=False,
        **({"num_ctx": 8192} if local else {}),
        client_kwargs={"timeout": 120, "headers": {} if local else {"Authorization": f"Bearer {settings.model_key}"}},
    )


class PracticeModel(BaseChatModel):
    """Follows fixed rules and has no intelligence. It is for trying out everything around a model, free and offline."""
    tool_names: list[str] = []
    pause: float = 0.03

    @property
    def _llm_type(self):
        return "practice"

    def bind_tools(self, tools, **kwargs):
        return self.model_copy(update={"tool_names": [t.name for t in tools]})

    def _reply(self, messages):
        last = messages[-1]
        asked = [m.text for m in messages if m.type == "human"]
        if last.type == "tool":
            return f"I looked it up. {last.text}", []
        text = last.text.lower()
        for word, name, args in (("my order", "my_orders", {}), ("return", "shop_rules", {"topic": "returns"}), ("open", "shop_rules", {"topic": "hours"})):
            if word in text and name in self.tool_names:
                return "", [{"name": name, "args": args, "id": f"call_{len(messages)}", "type": "tool_call"}]
        if len(asked) > 1:
            return f"This is practice, no AI. You said: {asked[-1]} Before that you said: {asked[-2]}", []
        return f"This is practice, no AI. You said: {asked[-1]}", []

    def _generate(self, messages, stop=None, run_manager=None, **kwargs):
        text, calls = self._reply(messages)
        return ChatResult(generations=[ChatGeneration(message=AIMessage(content=text, tool_calls=calls))])

    def _stream(self, messages, stop=None, run_manager=None, **kwargs):
        text, calls = self._reply(messages)
        if calls:
            pieces = [{"name": c["name"], "args": json.dumps(c["args"]), "id": c["id"], "index": i, "type": "tool_call_chunk"} for i, c in enumerate(calls)]
            yield ChatGenerationChunk(message=AIMessageChunk(content="", tool_call_chunks=pieces))
            return
        for number, word in enumerate(text.split(" ")):
            time.sleep(self.pause)
            piece = ChatGenerationChunk(message=AIMessageChunk(content=word if number == 0 else " " + word))
            if run_manager:
                run_manager.on_llm_new_token(piece.text, chunk=piece)
            yield piece
