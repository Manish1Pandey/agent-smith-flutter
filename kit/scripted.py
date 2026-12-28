"""A chat model that replies from a script, so lessons repeat exactly and need no AI."""
from typing import Any

from langchain_core.language_models.chat_models import BaseChatModel
from langchain_core.messages import AIMessage
from langchain_core.outputs import ChatGeneration, ChatResult
from pydantic import PrivateAttr


def call_tool(name: str, call_id: str = "call_1", **args: Any) -> AIMessage:
    """A scripted reply that asks for a tool to be run."""
    return AIMessage(content="", tool_calls=[{"name": name, "args": args, "id": call_id}])


class ScriptedModel(BaseChatModel):
    replies: list[Any]
    _next: int = PrivateAttr(default=0)
    _seen: list[Any] = PrivateAttr(default_factory=list)

    @property
    def _llm_type(self) -> str:
        return "scripted"

    @property
    def seen(self) -> list[Any]:
        """Every list of messages this model was given."""
        return self._seen

    def bind_tools(self, tools: Any, **kwargs: Any) -> "ScriptedModel":
        return self

    def _generate(self, messages, stop=None, run_manager=None, **kwargs) -> ChatResult:
        self._seen.append(list(messages))
        if self._next >= len(self.replies):
            raise RuntimeError(f"The script has only {len(self.replies)} replies, but the model was called again.")
        reply = self.replies[self._next]
        self._next += 1
        if isinstance(reply, str):
            reply = AIMessage(content=reply)
        return ChatResult(generations=[ChatGeneration(message=reply.model_copy())])
