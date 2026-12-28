"""Every "Now change it" really does what the lesson says. Each entry makes the change and names what must appear."""
import pytest

from app import lessons, runner

LESSONS = {x["id"]: x for x in lessons.load()}
# The lessons that need embeddinggemma run here with its recorded vectors, so no model is needed.
RECORDED = ("from langchain_ollama import OllamaEmbeddings", "from recorded import RecordedEmbeddings as OllamaEmbeddings")
# Lessons with a chat model run here with its recorded replies. After a change to such a lesson, record them again (kit/recorded_chat.py).
CHAT = ("from langchain_ollama import ChatOllama", "from recorded_chat import RecordedChat as ChatOllama")
# id: ([(old code, new code), ...], [text that must appear in the output or the error], [text that must not])
CHANGES = {
    "s0-01": ([("price = 15", "price = 20")], ["60"], []),
    "s0-02": ([('print(f"', 'print("')], ["Hello {clean}, you owe {amount}"], []),
    "s0-03": ([("total > 500", "total >= 500")], ["Delivery fee: 0"], []),
    "s0-04": ([("print(chat[1])", 'chat.append("bye")\nprint(chat[1])')], ["hello\nbye\n4"], []),
    "s0-05": ([('order.get("phone", "no phone given")', 'order.get("phone")')], ["None"], []),
    "s0-06": ([("\nprint(total)", "\n    print(total)")], ["100\n100\n150"], []),
    "s0-07": ([("print(answer)", "print(answer + fee(100))")], ["40"], []),
    "s0-08": ([('"three"', '"3"')], ["You ordered 3"], ["Please type"]),
    "s0-09": ([('print(again["price"])', "print(file.read_text())")], ['"paid": true'], []),
    "s0-10": ([("print(a.total()", 'b.add("lamp", 900)\nprint(a.total()')], ["350 900"], []),
    "s0-11": ([("price=900", 'price="900"')], ["price=900"], []),
    "s0-12": ([('ask("C")', 'ask("C"), ask("D"), ask("E")')], ["0.3 seconds"], []),
    "s0-13": ([("print(len(expenses)", 'expenses.append({"person": "Ravi", "amount": 60, "what": "taxi"})\nprint(expenses)\nprint(len(expenses)')], ["Ravi", "2 expense"], []),
    "s1-01": ([('good night asha"', 'good night asha . good night . good night . good night"')], ["good night"], []),
    "s1-03": ([("chat.append(reply)\n", "")], ["call 2 received ['system', 'human', 'human']"], []),
    "s1-04": ([("limit = 10", "limit = 20")], ["4411"], []),
    "s1-05": ([("(0.5, 1.0, 2.0)", "(0.2, 1.0, 5.0)")], ["0.2 {'tea': 0.99, 'coffee': 0.01, 'zebra': 0.0}", "'zebra': 0.23"], []),
    "s1-06": ([('["Lamps can be returned within 7 days.", "Returns need the receipt."]', "[]")], ["I do not know. Let me ask"], ["given"]),
    "s1-07": ([(', "urgent": true', "")], ["urgent", "ValidationError"], []),
    "s1-08": ([('"kind": "refund"', '"kind": "angry"')], ["ValidationError"], []),
    "s2-01": ([("describe(first", "describe(TEMP"), ("describe(second", "describe(first"), ("describe(TEMP", "describe(second")], ["Desk lamp. 40 W. Black.\nA warm light"], []),
    "s2-02": ([('("ai", "Hello!")]', '("ai", "Hello!"), ("human", "Are you open?"), ("ai", "Yes.")]')], ["human | Are you open?\nai | Yes."], []),
    "s2-03": ([("order_id", "x"), ('"""Look up where an order is now. Use it when a customer asks about a delivery.\n\n    x is the 4-digit number on the receipt."""', '"""Gets it."""')], ["description: Gets it.", "'x'"], ["Error"]),
    "s2-04": ([('    "Together they', '    call_tool("price", call_id="c", item="lamp"),\n    "Together they')], ["Together they cost"], []),
    "s2-05": ([('call_tool("price", item="lamp")', 'call_tool("price", item="sofa")')], ["We do not sell sofa."], ["Error"]),
    "s2-06": ([('print("the model', 'print(result["messages"])\nprint("the model')], ["about 900", "Error"], []),
    "s2-07": ([('stream_mode="updates"', 'stream_mode="values"'), ('    for name, added in step.items():\n        last = added["messages"][-1]\n        print(name, "|", last.content or last.tool_calls[0]["name"])', '    print(len(step["messages"]))')], ["1\n2\n3\n4"], []),
    "s2-08": ([("run_limit=3", "run_limit=1")], ["model calls: 1"], []),
    "s2-09": ([("amount=5000", "amount=500")], ["paid: [500]"], []),
    "s2-10": ([('send("ravi", "Hi")', 'send("asha", "Hi")')], ["(the model received 5)"], []),
    "s2-11": ([("chunk_size=60", "chunk_size=30")], ["returns.txt"], ["Lamps can be returned within 7 days"]),
    "s2-13": ([("7 days [returns.txt]", "7 days [rules.txt]")], ["every source is real: False"], []),
    "s2-14": ([('"lamps returned"', '"sofas"')], ["[repairs.txt]"], ["[returns.txt]"]),
    "s3-01": ([("BROKEN", "BLUE")], ["'urgent': False"], []),
    "s3-02": ([(", output_schema=Bill", "")], ["'discount': 100", "'count': 3"], []),
    "s3-03": ([("Annotated[list, operator.add] ", "list ")], ["'notes': ['send a new one']"], []),
    "s3-04": ([('{"amount": 200}', '{"amount": 1000}')], ["paid 1000"], []),
    "s3-05": ([('"limit": 28', '"limit": 5')], ["'tries': 3", "fits: False"], []),
    "s3-06": ([('    return "use_tools" if', '    print("router")\n    return "use_tools" if')], ["router\nrouter\n"], []),
    "s3-07": ([("5000", "300")], ["small amount", "'result': 'paid'"], []),
    "s3-08": ([('print("steps that', 'print("then:", graph.get_state(settings).next)\nprint("steps that')], ["still to run: ('send',)", "then: ()"], []),
    "s3-09": ([("get_state(settings)", 'get_state({"configurable": {"thread_id": "order-2"}})')], ["restart\n{}"], []),
    "s3-10": ([('resume="approve"', 'resume="yes please"')], ["refused"], ["paid"]),
    "s3-11": ([('before_decide.config, {"amount": 200}', 'before_decide.config, {"amount": 7000}')], ["after the fork: {'amount': 7000, 'result': 'manager'}"], []),
    "s3-12": ([("Annotated[list, operator.add]", "list")], ["InvalidUpdateError"], []),
    "s3-13": ([('["lamp", "cup"]', '["lamp", "cup", "cup"]')], ["working on cup\nworking on cup", "'total': 1200"], []),
    "s3-14": ([("    fee: int", "    fee: int\n    city: str"), ('found["city"] == "Pune" else 90}', 'found["city"] == "Pune" else 90, "city": found["city"]}')], ["'fee': 40, 'city': 'Pune'"], []),
    "s3-15": ([('print(graph.invoke({"text": "when do I want it?"}, context={"user": "ravi"})', 'print(graph.store.search(("likes", "ravi")))\nprint(graph.invoke({"text": "when do I want it?"}, context={"user": "ravi"})')], ["[]"], []),
    "s3-16": ([('["custom", "updates"]', '["updates"]')], ["'words': 7"], ["done"]),
    "s3-17": ([('"billing", "delivery", "done"', '"repairs"')], ["[]"], ["Error"]),
    "s3-18": ([('"left": 2', '"left": 5')], ["asking the delivery company\n" * 3 + "customer hears: We cannot check now"], []),
    "s3-19": ([('    print("asking the supplier about", item)\n', ""), ("def buy(item: str):\n", 'def buy(item: str):\n    print("asking the supplier about", item)\n')], ["asking"], []),
    "s3-20": ([('"amount": 900}}', '"amount": 900}, "8": {"customer": "ravi", "amount": 400}}'), ("9000 for order 7", "9000 for order 8")], ["our records say 400"], []),
    "s4-01": ([('        if item != "lamp":\n            return f"{item} is not sold"\n', "")], ["AssertionError"], ["test passed"]),
    "s4-02": ([('"Within a month."', '"Within 7 days."')], ["new 3"], ["got worse"]),
    "s4-03": ([("    def on_tool_start", "    def on_chat_model_start(self, serialized, messages, **more):\n        print(\"model received\", len(messages[0]))\n\n    def on_tool_start")], ["model received 1", "model received 3"], []),
    "s4-04": ([('on_failure="error"', 'on_failure="continue"')], ["down"], ["spare"]),
    "s4-05": ([("range(1, 11):\n    history = round_size * (number - 1)\n", "range(1, 21):\n    history = round_size * (number - 1)\n")], ["each time: 21000"], []),
    "s4-06": ([("middleware=[close_after_reading]", "middleware=[]")], ["paid: [5000]"], []),
    "s4-07": ([('context={"user": "ravi"}', 'context={"user": "asha"}')], ["tool said: lamp"], []),
    "s4-08": ([('service.pay("refund-7", 900))      #', 'service.pay("refund-8", 900))      #')], ["balance: 8200"], []),
    "s4-09": ([('"token-a", "token-r")', '"token-a", "wrong")')], ["401", "calls so far: 1"], ["calls so far: 2"]),
    "s4-10": ([("    return plan.compile(", '    if step_name != "ask":\n        plan.add_node("ask", ask)\n    return plan.compile(')], ["new version waits at: ('ask',)", "'result': 'approved'"], []),
    "s4-11": ([('state["price"] * 10}', 'state["price"] // 10}')], ["'total': 810"], []),
    "s4-12": ([("[900, 150]", '[900, "150"]')], ["0"], ["1050"]),
    "s5-01": ([RECORDED, ('"Do you sell bread?"]', '"Do you sell bread?", "मुझे लैंप वापस करना है"]')], ["0.62  मुझे लैंप वापस करना है  ->  A lamp can be returned", "0.44  Do you sell bread?"], []),
    "s5-02": ([RECORDED, (', filter={"owner": owner}', "")], ["ravi asks: Can I have a pet?\n  distance 0.33  asha.pdf"], []),
    "s5-03": ([RECORDED, ("lambda_mult=0.7", "lambda_mult=0.5")], ["different:\n   A lamp can be returned within 7 days with the receipt.\n   The shop opens at 10"], []),
    "s5-04": ([("(80, 200)", "(120, 200)")], ["at most 120", "hits 21 of 22"], ["cutting 12"]),
    "s5-05": ([CHAT, ("import ollama\n", "import recorded_chat as ollama\n"), ("Reply with JSON.", 'Example: "One cup is not in the box." is delivery. Example: "Take it back and pay me." is return.\nReply with JSON.')], ["qwen3:8b: 6 of 6 right", "lfm2.5:8b: 6 of 6 right"], ["wrong:"]),
    "s5-06": ([CHAT, ("1024", "2048")], ["window 4096 | tokens read: 1489\nanswer: Shelf 1 ", "window 2048 | tokens read: 1489\nanswer: Shelf 1 "], ["WARNING"]),
    "s5-07": ([CHAT, ('draw("LAMP 900", "RUPEES")', 'draw("LAMP 900")')], ["price=999", "fits our price list: False"], []),
    "s5-08": ([('item="lamp"', 'item="sofa"')], ["status: error", "the agent said: I have asked"], []),
    "s5-09": ([('"item": "lamp"', '"item": "sofa"')], ["stock says: There is no sofa. We have: lamp, cup."], []),
    "s5-10": ([('"type": "reject"', '"type": "approve"')], ["paid so far: []", "after the decision, paid: [5000]"], []),
    "s5-11": ([('ALLOWED = {"orders"} ', 'ALLOWED = {"orders", "staff"} ')], ["SELECT salary FROM staff -> [(52000,)]", "DELETE FROM orders -> SQL error: not authorized", "ATTACH 'new.db' AS other -> SQL error: not authorized"], ["prohibited"]),
    "s5-12": ([('call_tool("refund", call_id="1", order="7", amount=900), call_tool("get_order", call_id="2", order="7")', 'call_tool("get_order", call_id="2", order="7"), call_tool("refund", call_id="1", order="7", amount=900)')], ["run 2 | answer is good: True | path: get_order -> refund"], ["False"]),
    "s5-13": ([('only("asha", source=None)', 'only("asha", source="rent.txt")')], ["best place: rent.txt"], ["best place: lamp"]),
    "s6-01": ([("import os\n", 'import os\nos.environ["PER_DAY"] = "5"\n')], ["questions in a day: 5\n"], []),
    "s6-02": ([('make_model("ollama:gemma4:31b", "https://ollama.com"', 'make_model("ollama:gemma4:31b", "http://localhost:11434"')], ["ChatOllama | gemma4:31b | http://localhost:11434"], ["https://ollama.com"]),
    "s6-03": ([('talk("postgresql://shop", "Who am I?")', 'talk("postgresql://other", "Who am I?")')], ["messages sent to the model: 1\nmessages sent to the model: 1"], ["model: 3"]),
    "s6-04": ([("quiet=0.2)", "quiet=5)")], ["A lamp", "event: done"], ["still working"]),
    "s6-05": ([("30, 61, 70", "30, 59, 70")], ["second 59: 429", "second 70: allowed", "second 75: allowed"], []),
    "s6-06": ([("Hello <img src=x onerror=steal()>", "2 < 3 & 5 > 4")], ["html.escape:\n   a tag, the browser obeys: li {}\n   a text, the browser shows: 2 < 3 & 5 > 4"], ["img"]),
    "s6-07": ([('build(changed="app.py")', 'build(changed="requirements.txt")')], ["run again  RUN pip install", "seconds: 92"], []),
    "s6-08": ([("questions = 20 ", "questions = 200 ")], ["server: 2.00", "model: 3.00"], []),
    "s6-09": ([('saved = web.get("/chats/main", headers=login("asha"))', 'saved = web.get("/chats/main", headers=login("ravi"))')], ["reading it again: 404"], []),
    "s7-01": ([("advise(False, True, False)", "advise(False, True, True)")], ["add up receipts: graph"], []),
    "s7-02": ([("KeyError()", "ValueError(), OSError()")], ["ValueError is retried: False", "OSError is retried: False"], []),
    "s7-03": ([('"acts": True, "key": False', '"acts": True, "key": True')], [""], ["pay: what if"]),
    "s7-04": ([('if words == "delivery":', "if words:")], ["[[], []]"], []),
    "s7-05": ([('("lamp", "sofa")', '("sofa", "lamp")')], ["releasing []", "{'lamp': 1, 'sofa': 0}"], []),
    "s7-06": ([("        progress.write_text(json.dumps(done))\n", "")], ["working on a\nstopped at b\nworking on a"], []),
    "s8-01": ([("rate = 0.05", "rate = 0.2")], ["round 2: guess 9.33", "round 3: guess 1.24", "after 8 corrections: 3.41"], []),
    "s8-02": ([("NEURONS = 8", "NEURONS = 2")], ["by hand: [0, 1, 2, 1, 0]", "learned: [0.0, 0.98, 0.98, 0.98, 0.98]"], []),
    "s8-03": ([("torch.optim.SGD(", "torch.optim.Adam(")], ["round 200: loss 0.0000", "learned: [0.0, 1.0, 2.0, 1.0, 0.0]"], []),
    "s8-04": ([("PEOPLE = 12", "PEOPLE = 200")], ["round   50: training 0.15  validation 0.16", "round 1000: training 0.14  validation 0.17", "last round: 0.17", "round 39: 0.17"], []),
    "s8-05": ([("text = ENGLISH\n", "text = ENGLISH + HINDI\n")], ["the lamp: 8 bytes, 2 tokens", "lampshade: 13 bytes, 7 tokens", "लैंप: 12 bytes, 5 tokens"], []),
    "s8-06": ([("ROUNDS = 300", "ROUNDS = 0")], ["perplexity 10.69", "asha and ravi: 0.73", "asha and lamp: 0.75"], ["round 100"]),
    "s8-07": ([("[0, 0], [3, 0], [2, 0]]", "[0, 0], [0, 3], [2, 0]]")], ["it          0.99", "it gets: [0.0, 8.9]"], ["[8.9, 0.0]"]),
    "s8-08": ([("WIDTH, HEADS, KEEP = 32, 4, True", "WIDTH, HEADS, KEEP = 32, 4, False")], ["difference for the last word: 0.0\n", "step 60: loss 0.69"], ["step 60: loss 0.00"]),
    "s8-09": ([("WIDTH, HEADS, WINDOW = 64, 4, 64", "WIDTH, HEADS, WINDOW = 64, 4, 6")], ["lines written: 43 | same thing in both sentences: 1 |"], []),
    "s8-10": ([('"read": 2e12', '"read": 2e9')], ["This Mac: 0.04 years"], ["37.92 years"]),
    "s8-11": ([('"my lamp is BROKEN!!", "repair"', '"my lamp is BROKEN!!", "refund"')], ["['my lamp is broken', 'please hurry with my kettle']", "without copies: 6"], ["without copies: 7"]),
    "s8-12": ([("train = examples(PATTERNS)\n", "train = examples(PATTERNS) + examples(MORE)\n")], ["new things: 8 of 8 | new words: 8 of 8"], []),
    "s8-13": ([("SEEDS, ROUNDS = (1, 2), 4", "SEEDS, ROUNDS = (1, 2), 3")], ["job 9 of 9, old skills 8 of 8\n  worked before, fails now: nothing"], ["round 4"]),
    "s8-14": ([("ROUNDS = 3", "ROUNDS = 5")], ["round 5: 13 pairs, loss 0.00", "3 of 8 right", "Bees make a beehive."], []),
    "s8-15": ([("if second == kind:", 'if second in (kind, "unclear"):')], ["kept: 24 {'repair': 8, 'money': 8, 'delivery': 8}", "318 numbers, 9 of 12 right"], ["but says unclear"]),
    "s8-16": ([("BITS = (8, 4, 3)", "BITS = (6, 5)")], ["6 bits: [-0.079, 0.095, 0.253, -0.095] | 12 of 12", "5 bits: [-0.098, 0.098, 0.261, -0.098] | 12 of 12"], ["3 bits"]),
    "s8-17": ([("return reply == want", "return want in reply")], ["1 of 4  small model, instructions only"], []),
    "s8-18": ([("[question, *versions]])", "[question, *versions[1:]]])")], ["joined -> []"], []),
    "s8-19": ([("MANY = 10", "MANY = 3")], ["help page: right text first by words 10 of 14, after reranking 13", "logbook: right text first by words 13 of 22, after reranking 12"], ["reranking 14"]),
    "s8-20": ([RECORDED, ("PER_PAGE = 3", "PER_PAGE = 1")], ["12 pieces, right page first for 17 of 22", "36 pieces, right page first for 13 of 22", "36 pieces, right page first for 19 of 22"], []),
    "s8-21": ([("TRIES = 2", "TRIES = 1")], ["give_up -> {'answer': 'I could not find that in our pages.'}", "calls of the model: 0"], ["write ->", "rewrite ->"]),
    "s8-22": ([('around("Asha", 3)', 'around("Asha", 2)')], ["step 2: Luna has a shade made by Rao Glass  [luna.txt]\n\nRao Glass closes"], ["step 3"]),
    "s8-23": ([('"pieces": DELIVERY, "answer": "Within 14 days."', '"pieces": RETURNS, "answer": "Within 14 days."')], ["Within 14 days.                          repair: the writing, it invented: ['within 14 days']"], ["the search"]),
    "s8-24": ([("def answer(message, lowest=0):", "def answer(message, lowest=-20):")], ["rule: 11 of 16 right", "trained model: 14 of 16 right"], []),
    "s9-01": ([("HIDE = []", 'HIDE = ["Norr", "Sude"]')], ["model from the old decisions: 90% right\n   Norr: 6 of 95 urgent homes missed, 0 of 105 others visited for nothing\n   Sude: 20 of 25 urgent homes missed, 0 of 25 others visited for nothing\n   only the name of the town exchanged: 0 of 250 decisions change"], ["exchanged: 20 of 250"]),
    "s9-02": ([("FIRST, UPDATES, TRIES = 400,", "FIRST, UPDATES, TRIES = 200,")], ["+ practice, reward  :   9% right", "+ practice, reward  :  13% right"], ["+ only with steps   :  9", "+ practice, reward  :  9", "+ practice, reward  :  4", "+ practice, reward  :  5"]),
    "s9-03": ([("EXPERTS, TOP, WIDTH = 8, 2, 16", "EXPERTS, TOP, WIDTH = 8, 8, 16")], ["extra loss 0: mistake 0.027\n   tokens for each expert: [2000, 2000, 2000, 2000, 2000, 2000, 2000, 2000]", "this layer: 8,704 numbers, used for one token: 8,704"], ["used for one token: 2,272"]),
    "s9-04": ([("NAME_FIRST = False", "NAME_FIRST = True")], ["the first 6 are the same", "same answers: 8 of 8", "same answers: 4 of 4"], ["the first 650"]),
    "s9-05": ([("QUIET = 0.01", "QUIET = 0")], ["said:  (nothing)\n   heard: you\n", "heard: My order is for 5-0-17", "heard: Refunde Oderb 709"], ["nobody spoke"]),
    "s9-06": ([('TAG = "web"', 'TAG = "asha@example.com"')], ["with hiding, the address can be read in: ['tags']"], []),
    "s9-07": ([("LIMIT = 10", "LIMIT = 4")], ["bought: []", "'/comparison.txt'", "('order', 'pending')", "Model call limits exceeded"], ["a person must decide"]),
}


def test_every_lesson_is_covered():
    # s1-02 needs the live model, and s2-12 compares two scores below.
    assert set(LESSONS) - set(CHANGES) == {"s1-02", "s2-12"}


@pytest.mark.parametrize("lesson", CHANGES)
def test_the_change_does_what_the_lesson_says(lesson):
    edits, expected, absent = CHANGES[lesson]
    code = LESSONS[lesson]["run"]["code"]
    for old, new in edits:
        assert old in code, f"{old!r} is not in the example any more"
        code = code.replace(old, new)
    result = runner.run(code, timeout=300, limits=runner.HEAVY) if LESSONS[lesson]["needs"] == "training" else runner.run(code)
    seen = result["output"] + (f"{result['error']['type']}: {result['error']['message']}" if result["error"] else "")
    assert all(text in seen for text in expected) and not any(text in seen for text in absent), seen


def test_other_words_lower_the_search_score():
    code = LESSONS["s2-12"]["run"]["code"]
    first, other = (float(runner.run(c)["output"].split()[0]) for c in (code, code.replace("Can a lamp be returned?", "How do I send back a lamp?")))
    assert other < first
