"""A stand-in for the address of LangSmith. It keeps what the real langsmith client would send, and nothing leaves the computer."""
import json
import os

AWAY = "https://stand-in.invalid"             # an address that cannot exist
os.environ["LANGSMITH_ENDPOINT"] = AWAY       # so a Client that was made without these settings reaches nobody either


class Reply:
    status_code, headers, text, content = 200, {}, "{}", b"{}"

    def json(self):
        return {}

    def raise_for_status(self):
        pass


class TraceBox:
    def __init__(self):
        self.runs, self.headers = {}, {}

    @property
    def settings(self):
        """For Client(**box.settings): everything goes into this box, one piece at a time."""
        return {"api_url": AWAY, "api_key": "not a key", "session": self, "auto_batch_tracing": False}

    def request(self, method, url, data=None, **more):  # the client calls this where it would use the network
        if data:
            part = json.loads(data)
            if "ScriptedModel" in str(part.get("serialized")):
                part["serialized"] = None  # the description of a scripted model holds its whole script, and a real model has none
            run = self.runs.setdefault(part.get("id") or url.split("/")[-1], {})
            run.update({k: v for k, v in part.items() if v is not None})
        return Reply()

    def mount(self, *more):
        pass

    def close(self):
        pass

    @property
    def text(self):
        """Everything that was sent, as one text."""
        return json.dumps(list(self.runs.values()), ensure_ascii=False)

    def where(self, words):
        """The parts of the sent runs in which these words can be read."""
        found = set()
        for run in self.runs.values():
            extra = dict(run.get("extra") or {})
            parts = {**run, "metadata": extra.pop("metadata", None), "extra": extra}
            found |= {name for name, value in parts.items() if words in json.dumps(value, ensure_ascii=False)}
        return sorted(found)
