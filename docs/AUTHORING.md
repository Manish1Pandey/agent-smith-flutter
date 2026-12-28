# Writing AgentMaster lessons

Read docs/SPEC.md first, then lessons/s0-06-loops.toml and lessons/s3-01-first-graph.toml as models of tone and format.

## Reader
Someone who learned Python from Stage 0 of this course and nothing else. They are clever and new.
Read the Stage 0 lessons' `terms` and code to see which Python they know. If a lesson needs Python they have not
met (Literal, Annotated, lambda, decorators, generators, with, comprehensions, pytest), explain it there in a sentence or two.

## Rules
1. One lesson teaches one idea. The problem comes first: a real situation where the idea is needed.
2. Plain, short sentences. One everyday comparison that truly matches, never several. No hype, no "simply", no jokes.
3. Explain a word before using it. `terms` lists words introduced by this lesson. A term may not appear in the reading
   text of any earlier lesson, so list only distinctive words (reducer, checkpointer), never everyday ones (state, tool).
4. Every statement about LangChain or LangGraph must be checked against the INSTALLED package source or by running code.
   Memory of older versions is not evidence. Never teach something deprecated (for example create_react_agent from langgraph.prebuilt,
   LLMChain, AgentExecutor, ConversationBufferMemory).
5. `run` shows the idea with useful printed output. `change` gives one specific experiment and what to notice.
6. `predict` tests understanding of what the code will do. Wrong options are real misunderstandings, not silly ones.
7. `break` shows the mistake people really make. If Python raises an error, `expect` is its class name. If it gives a quietly wrong
   result, use expect = "WrongResult" and shows = "the wrong text printed". Prefer the quiet mistakes when they are the common ones.
8. `exercise` asks for something new, not a copy of the example. It must be solvable from this lesson and earlier ones.
   Tests check behaviour with several inputs, including edge cases, never exact code layout. Every assert has a message that tells
   a beginner what was expected and what they got. A hard-coded answer or a wrong approach must not pass. A different correct
   approach must pass. Say every name, argument and rule the tests rely on in the task.
   The message says what was seen, and a cause only when the test has established it. When several causes are possible it says less,
   never a guess: the learner and the tutor both believe it. Try each message with two other mistakes that end in the same check.
9. Three hints: the direction, then the piece needed, then nearly the answer. Never paste the solution.
10. `recall`: two or three questions about the idea, not about spelling.
11. Honest limits: say what a technique does not do. Never call a check or prompt a security guarantee.

## Models
- needs = "nothing": no model. needs = "scripted": `from scripted import ScriptedModel, call_tool` (kit/scripted.py).
- needs = "model": the live local model in `run` only: `ChatOllama(model="qwen3:8b", reasoning=False, temperature=0)`.
  Only where real intelligence is the point. The page allows 120 seconds; keep it to a few short calls.
- `[real]` (optional) is the step Real: the learner's code with the live model, after Build is passed. It has `task`, `starter` (leave it out to
  start from the learner's own Build code), `solution`, `cases`, `goal`, `why`, `score`,
  `hidden`, `hidden_cases` and `hidden_goal`. `score` is code that gets `ns`, `model` and
  `case(name, ask, good, show)`: ask() returns an answer, good(answer) returns True or words that say what was wrong.
  For free text use `says`, `has`, `unsure` and `invented` from kit/judge.py: they match whole words and notice contradictions.
  `hidden` runs after `score`, with the same names, once the goal is reached. Each of its cases needs `about`: the page shows only that.
  Add good and bad answers for every case to tests/test_judges.py. A solution must reach both goals.
  Use it where a real model behaves in a way a script cannot show. The starter should pass Build and still miss the goal.
  Measure both with `tools.check --model`, and measure again after a change of model: the scores belong to qwen3:8b.
- `break` and `exercise` must NEVER need the live model. Let the learner's function take `model` as an argument and test it with
  ScriptedModel. `ScriptedModel.seen` holds every message list it received, so tests can check what was really sent.
- Search lessons: `from wordvectors import WordVectors` (kit/wordvectors.py). Say that it matches words, not meaning.
- No network, no API keys, no packages beyond pyproject.toml. Each run gets a fresh empty folder and has 20 seconds.

## Training lessons (Stage 8)
- needs = "training": `run` may use up to 120 seconds, 6 GB of memory and files of 700 MB. `files = ["SmolLM2-135M-Instruct"]` names the folders in models/ it opens.
  `from smallmodels import where, own, device, CHAT, RERANK` (kit/smallmodels.py). `own("name")` is a folder that stays after the run.
  If `run` needs under 20 seconds, 3 GB and no file from models/, use needs = "nothing" also with torch.
- `break` and `exercise` never open a file from models/ and never import transformers or peft: they have 20 seconds, 3 GB, and the first import is slow. torch and numpy are fine.
- Set the seed. Teach on the CPU where it takes seconds: results there repeat. On the graphics chip they can differ a little, so never promise an exact number from it.
- Measured on the M2 Pro: a tiny GPT (2 blocks, width 64, letters) reaches loss 0.23 in 300 steps, 3 seconds. LoRA (r=8, q_proj and v_proj, lr 1e-3, batch 8, 4 rounds, 120 examples)
  takes SmolLM2-135M from 0 of 8 to 8 of 8 on new things in 12 seconds, 2.5 GB. Merged and given to Ollama 0.40 (`ollama create`, FROM <folder>), it forgets the job unless the Modelfile has
  the same chat TEMPLATE, with its default system text. With it, 3 of the 4 questions asked again were right, so test again after moving. `-q` takes int4, int8, nvfp4, mxfp4, mxfp8 there.

## Format
TOML, as in the two model lessons. Put code in ''' ''' and prose in """ """. Inline code uses backticks. No other markdown: the page shows
paragraphs and backticks only. A project has gate = true.
File name: lessons/s<stage>-<two digits>-<short-name>.toml, id = "s<stage>-<two digits>".

`models = ["embeddinggemma"]` beside `needs = "model"` names every Ollama model that `run` uses, when it is not only qwen3:8b.
The same line inside `[real]` names what the practice needs besides qwen3:8b.
Helpers in kit/: recorded.py (real embeddings recorded for fixed texts), recorded_chat.py (real chat replies), shopnotes.py (12 notes with 22 labelled questions), make_pdf.py, pictures.py (words as a PNG),
practice_postgres.py (stand-in for Postgres), tracebox.py (stand-in for the LangSmith website), online_app.py (opens the app of online/). A PNG that a program saves beside it is shown on the page.
The exercise must pass without any live model, because it is checked often: give it a stand-in with fixed results.

## Checking
`uv run python -m tools.check lessons/<file>` runs the example, the broken code, the solution and the starter.
Passing it is necessary, not enough: also try a wrong answer or two against your own tests.

`tests/test_changes.py` makes the experiment in `change` for every lesson and checks its claim. Add an entry with each new lesson.

## Syllabus
Stage 1, How language models work
 01 predicting the next word, built by hand from word counts (nothing) | 02 asking a real model with ChatOllama (model)
 03 messages and roles; the model remembers nothing between calls (scripted) | 04 tokens and the context limit; trimming a chat (nothing)
 05 temperature and choosing between likely words, computed by hand (nothing) | 06 confident wrong answers; giving the facts and allowing "I do not know" (scripted)
 07 answers a program can use: structured output with a Pydantic class, and handling an answer that does not fit (scripted)
 08 PROJECT message sorter: sorts support messages into kinds, survives bad model answers (scripted)
Stage 2, LangChain
 01 one interface for every model: invoke, batch, swapping models | 02 reusable prompts: ChatPromptTemplate, MessagesPlaceholder
 03 tools: @tool, what the model sees, bad arguments | 04 the tool loop by hand: tool_calls, ToolMessage, ids, a step limit
 05 create_agent: the same loop, ready made | 06 checked final answers: response_format
 07 streaming: stream modes, showing progress | 08 ready-made middleware: call limits, retries, summaries, personal data
 09 your own middleware: before_model, wrap_tool_call, dynamic_prompt | 10 chat memory: checkpointer and thread_id
 11 cutting documents into pieces, with sources kept | 12 finding the right piece: embeddings and vector search
 13 an agent that searches, cites and admits when nothing is found | 14 PROJECT document helper that cites its source
Stage 3, LangGraph
 01 first graph (exists) | 02 state and partial updates; input and output shapes | 03 reducers: joining instead of replacing; add_messages
 04 routing with conditional edges | 05 loops and recursion limit | 06 the agent loop as a graph, by hand | 07 ToolNode, tools_condition, Command
 08 checkpoints and threads | 09 surviving a restart with SQLite | 10 pausing for a person: interrupt and resume, and code before interrupt running again
 11 time travel: history, update_state, replay and fork | 12 parallel steps and why reducers matter there | 13 Send: one worker per item
 14 subgraphs | 15 long-term memory with a store, separate per user | 16 streaming a graph, including custom progress
 17 several agents: supervisor and handoff, and when one agent is better | 18 failures: RetryPolicy, timeouts, error handling
 19 the functional API: entrypoint and task | 20 PROJECT refund desk with human approval, limits and restart safety
Stage 4, Real-world practice
 01 testing agents without a model | 02 measuring quality: test sets, scoring, comparing versions, judging traps | 03 tracing: seeing what happened, by callbacks, kept local
 04 retries, timeouts and fallbacks | 05 cost: counting tokens, budgets, limits | 06 prompt injection: instructions hidden in data
 07 permissions: least power, checks in code, approval | 08 doing it once: repeated runs and idempotent actions
 09 serving an agent with FastAPI: users, threads, ownership | 10 changing a live graph without breaking saved threads
 11 finding faults: a method for debugging an agent | 12 PROJECT break and repair: ten faulty agents in one file, each fixed and tested
Stage 5, Search, models and tools (new; the learner has done Stages 0 to 4)
 01 meaning as numbers from a real embedding model: OllamaEmbeddings with embeddinggemma, against the word vectors of s2-12 (model)
 02 a store that survives a restart: Chroma, ids, metadata filters (one owner never sees another's text), text from a PDF with pypdf (model)
 03 words and meaning together: BM25 and vectors joined by reciprocal rank fusion, and MMR against near copies (model or scripted)
 04 measuring search: labelled questions, hit rate and rank, and finding out if cutting or searching is at fault (nothing)
 05 a model for each job: the same small test on two models, memory and speed, choose by numbers (model)
 06 the size of the context: num_ctx, the silent cut, noticing it from the token counts (model)
 07 questions about a picture: content blocks with base64, a checked answer (model)
 08 MCP: tools from an outside server with langchain.mcp MCPAdapter, async with and await (scripted, in-memory server)
 09 your own MCP server with FastMCP, in memory and over stdio (scripted)
 10 MCP safety: an allow list, approval before a risky tool, tool text is data (scripted)
 11 questions to a database: a read-only SQLite connection and an authorizer, limits, repairs after an SQL error (scripted, with [real])
 12 judging the path: did the agent call the right tools in the right order (scripted)
 13 PROJECT research assistant over the learner's own documents: stored, joined search, sources, filters, measured (scripted, with [real])
Stage 6, Put it online (one app, folder online/, the same files here and hosted)
 01 settings and secrets: environment, .env, a key never in code, git or a message | 02 the model by configuration: init_chat_model, a local or a cloud model, errors and limits of a paid service
 03 memory in Postgres: PostgresSaver, setup(), what changes against SQLite | 04 streaming over HTTP: server-sent events, heartbeat, a client that comes back
 05 login and limits: tokens, one user's threads, requests per minute, a daily cap | 06 a small chat page, and text that is never put in as HTML
 07 containers: a Dockerfile and Compose with Postgres, on this computer | 08 going online, logs, cost, restart, going back, taking it down
 09 PROJECT the learner's own agent in that app, proved by one smoke test on any address
Stage 7, Mastery
 01 LangChain, LangGraph or neither: choosing | 02 reading the library's source to answer your own question | 03 design review: finding weak points before building
 04 PROJECT research helper | 05 PROJECT order operations team with approvals and recovery | 06 PROJECT long-running document pipeline
 Stage 7 projects state requirements only, with no step-by-step help. Hints there point to earlier lessons.
Stage 8, Build and train your own model (torch, transformers, peft; the learner has done Stages 0 to 7)
 01 learning from mistakes: a guess, a loss, a small correction; gradient descent on one number by hand, learning rate (nothing)
 02 a small neural network by hand: weights, bias, activation, why one straight line is not enough, corrections passed backwards (nothing, numpy)
 03 the same with PyTorch: tensors, backward(), an optimizer, a training loop, zero_grad (nothing)
 04 learned or memorised: training, validation and test data, overfitting, stopping early (nothing)
 05 cutting text into tokens: byte pair encoding by hand, and why spelling, numbers and Hindi cost what they cost (nothing)
 06 guessing the next token with a network: an embedding table that is learned, cross-entropy, perplexity (nothing)
 07 attention by hand: query, key, value, softmax, the mask that hides the future (nothing)
 08 the transformer block: several heads, positions, residual, norm, feed-forward (nothing)
 09 your own tiny GPT: train it from zero, write text with it, save and load it; what it can never do (nothing or training)
 10 what a big model is made of: pre-training, instruction training, preferences, reasoning; counting parameters, memory and cost; what one person can really do (nothing)
 11 training data: chat format, duplicates, a split without leaks, private data, rights, balance (nothing)
 12 fine-tuning a ready model with LoRA: before and after on questions it never saw (training)
 13 is it really better: a fixed test, an old-skills test against forgetting, several seeds, when to stop (training or nothing)
 14 learning from preferences: chosen and rejected answers, the DPO loss, what a reward can teach wrongly (nothing or training)
 15 a big model as teacher: distillation, made-up examples, filtering, licence terms (scripted, with [real])
 16 smaller and into Ollama: quantization by hand, merge, Modelfile, the chat template, test again after moving (training)
 17 prompt, RAG or training: choosing by what is missing, facts, format or skill; measured (nothing or scripted)
 18 better questions for a search: rewriting with the talk before, several versions, a made-up answer (HyDE) (scripted)
 19 reranking: a cheap search finds many, a careful model orders them; cross-encoder (training, exercise with a stand-in)
 20 small pieces to find, large pieces to read: parent pieces, and context added to a piece (nothing or model)
 21 RAG that checks itself: grade the pieces, search again, say that nothing was found, with a limit; as a LangGraph graph (scripted, with [real])
 22 linked facts: a knowledge graph, questions over several steps, when it is worth the work (scripted)
 23 judging a RAG answer: was the right text found, is every claim in it, does it answer the question; a judge that is judged (scripted, with [real])
 24 PROJECT your own assistant: a model that the learner trained decides the kind of message, RAG answers with sources, refusals, a fixed test that compares versions (gate; exercise with stand-ins, and `run` trains and uses the real small model)
 Every lesson in this stage says what the technique does not do. No lesson promises something like ChatGPT.
Stage 9, What teams add (the learner has done Stages 0 to 8; ids s9-01 to s9-07)
 01 treating people fairly: count the mistakes for each group of people, not only in all; change only the name or the way of writing and compare; where unfairness enters (examples, labels, what is measured); repairs and what they cost; two ideas of fair can disagree; a good number is not a proof (nothing)
 02 training a model to reason: written steps before the answer, a reward from a check by program, several tries for each question, more of what worked; what a reward can teach wrongly; a small real training with before and after, honest about what does not improve (training or nothing)
 03 mixture of experts: a router sends each token to a few of many small networks; all numbers need memory, only some are used for each token; experts that are never chosen; reading such a model's description (nothing)
 04 serving many people quickly: keep what is already computed (the KV cache), answer several people in one batch, a fixed beginning of the prompt that is used again, waiting time against answers per second, Ollama's settings for this, servers such as vLLM, and working out when a rented graphics card is worth it (training)
 05 voice: speech to text with a small model on this computer, the agent in the middle, text to speech; mistakes in names and numbers, asking back before an action, silence, waiting time, consent to record (training; exercise with stand-ins)
 06 LangSmith, Studio and LangGraph's own server: what each is for, langgraph.json, threads and runs over HTTP, traces with private words hidden before they leave, what is free, what needs an account and what leaves the computer; everything with an account is optional (nothing or scripted)
 07 PROJECT a long job with a deep agent: deepagents create_deep_agent, a written plan, files as working memory, helpers with their own context, approval before a risky tool, limits; when create_agent or an own graph is better (gate, scripted)
 Stage 9 names every cost and every thing that leaves the computer. No lesson needs an account or a payment to be passed.

## Pictures
`picture` is drawn as boxes from top to bottom, joined by arrows. Two alternatives go in one entry with ` | ` between them, and are drawn as a fork: `"small: pay | large: manager"`. If the entries are not a sequence, add `picture_kind = "list"`, and no arrows are drawn.
