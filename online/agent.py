"""The agent. This is the one file you replace to put your own agent online."""
from typing import TypedDict

from langchain.agents import create_agent
from langchain.agents.middleware import ModelCallLimitMiddleware
from langchain.tools import ToolRuntime, tool

RULES = {
    "returns": "A lamp can be returned within 7 days with the receipt. A sofa cannot be returned.",
    "hours": "The shop is open from 10 to 6. It is closed on Sunday.",
    "delivery": "Delivery in Pune costs 40 rupees.",
}
ORDERS = {"asha": ["lamp, sent on Monday"], "ravi": ["sofa, being made"]}


class Who(TypedDict):
    user: str


@tool
def shop_rules(topic: str) -> str:
    """The rules of the shop. topic is one of: returns, hours, delivery."""
    return RULES.get(topic.strip().lower(), "There is no such topic. Use returns, hours or delivery.")


@tool
def my_orders(runtime: ToolRuntime[Who]) -> str:
    """The orders of the customer who is asking now."""
    return "; ".join(ORDERS.get(runtime.context["user"], [])) or "There are no orders."


def build_agent(model, saver):
    """Both tools only read. my_orders gets the user from the login, so the model cannot ask for someone else's."""
    return create_agent(
        model, tools=[shop_rules, my_orders], checkpointer=saver, context_schema=Who,
        system_prompt="You help the customers of a small furniture shop. Use the tools for facts about the shop and about orders. "
                      "If the tools do not give the answer, say that you do not know. Answer in one or two short sentences.",
        middleware=[ModelCallLimitMiddleware(run_limit=5)],
    )
