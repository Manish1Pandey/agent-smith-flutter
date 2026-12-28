# AgentMaster: functional specification

## 1. What it is
A course that runs on the learner's own computer and takes a person who has never
programmed to designing, building, testing and running LangChain and LangGraph systems.
The learner reads a little, predicts, runs real code, breaks it, fixes it, and is checked.

## 2. Who uses it
| User | Starts at | Needs |
|---|---|---|
| Complete beginner | Stage 0 | No Python, no jargon |
| Programmer new to Python | Stage 0 check, then Stage 1 | Can skip by passing a check |
| Python developer | Stage 1 check, then Stage 2 | LangChain and LangGraph in depth |

## 3. Can do / cannot do
| Can | Cannot |
|---|---|
| Run the learner's real Python in the browser page | Run without the local Python setup |
| Use free local models, with no API key, and larger Ollama cloud models by choice | Use a cloud model without an account, or keep that text on this computer |
| Ask a built-in tutor about the lesson and the own code | Get the finished answer from the tutor before passing |
| Measure what was learned, before and after | Prove that this course is better than another one without comparing learners |
| Train a tiny model from zero, and teach a small ready-made model one narrow job, on this computer | Make a model like the large ones. That needs far more data, computers and people |
| Run the final app on this computer and on a hosting account | Host it without the learner's own account |
| Check answers by running tests on the learner's code | Prove skill by quiz score alone |
| Save progress on this computer | Sync between computers |
| Run code the learner wrote or pasted | Safely run untrusted code: it is not a security sandbox |

## 4. Curriculum
Each stage ends in a gate project that must pass its tests before the next opens.

| Stage | Lessons | Gate project |
|---|---|---|
| 0 Python from zero | values, text, decisions, lists, dictionaries, loops, functions, errors, files and JSON, classes, types, async | Expense tracker |
| 1 How language models work | tokens, messages, context limits, temperature, wrong answers, structured output | Message sorter |
| 2 LangChain | models, messages, prompts, tools, create_agent, structured output, streaming, middleware, short-term memory, retrieval | Document helper that cites its source |
| 3 LangGraph | why graphs, state, nodes, edges, reducers, routing, loops, tool loop by hand, checkpoints, threads, interrupts, time travel, parallel work, subgraphs, long-term store, multi-agent | Refund desk with human approval |
| 4 Real-world practice | testing without a model, evaluation, tracing, retries and timeouts, cost limits, prompt injection, permissions, serving an API | Break-and-repair: ten faulty agents |
| 5 Search, models and tools | real embeddings, vector store, better search, measuring search; a model for each job, context size, pictures; MCP client, own server, safety; private data, SQL, agent evaluation | Research assistant over own documents |
| 6 Put it online | settings and secrets, model by configuration, Postgres memory, streaming over HTTP, login and limits, chat page, containers, going online and back | One app that passes the smoke test on this computer. The same test can be pointed at a public address |
| 7 Mastery | design reviews, reading library source, choosing LangChain, LangGraph or neither | Three capstones without step-by-step help |
| 8 Build and train your own model | how a network learns, tokens, attention, a tiny language model from zero; LoRA fine-tuning, training data, preferences, distillation, smaller models in Ollama; RAG or training, better questions, reranking, parent pieces, self-checking RAG, knowledge graphs, judging answers | Own assistant: a trained small model and RAG, measured |
| 9 What teams add | treating people fairly, training a small model to reason, mixture of experts, serving many people quickly, voice, LangSmith with Studio and LangGraph's own server | A long job with a deep agent: plan, files, helpers, approval, limits |

## 5. Functional requirements
| ID | Requirement | Accepted when |
|---|---|---|
| FR-01 | Every lesson follows: problem, plain explanation, picture, predict, run, change it, break it, exercise, recall | A lesson file missing any part fails validation |
| FR-02 | New words are explained before use | Validation fails on a listed term used before its lesson |
| FR-03 | Code runs in a separate process with a time limit | An endless loop stops and the page stays usable |
| FR-04 | Python errors get a plain-language explanation beside the original message | Covered for the 12 commonest beginner errors |
| FR-05 | Exercises are checked by running tests | Reference answer passes and starter code fails, for every exercise |
| FR-06 | Hints come in three steps; the answer opens only after an attempt | Verified by test |
| FR-07 | LangGraph lessons draw the learner's actual graph and show state after each step | Drawing comes from the running graph |
| FR-08 | Lessons needing no intelligence use a scripted model, so results repeat | Tests pass with the model server off |
| FR-09 | Lessons needing a real model use the local model | Works with no API key |
| FR-13 | Chosen lessons let the learner's code work with the real model and score it on known and then hidden cases | Weak starter misses the goal and the solution reaches both goals, measured live; every judge is tested on good and bad answers; hidden questions never reach the page; progress never depends on it |
| FR-10 | Missed ideas return for review after 1, 3, 7 and 21 days | Verified by test |
| FR-11 | Progress survives a restart | Verified by test |
| FR-12 | A stage can be skipped only by passing its gate | Verified by test |
| FR-14 | A tutor beside every lesson explains with the learner's real code and real error | A fixed set of questions for every lesson is asked on the live model; no reply that passes the exercise is shown; a cause is named only when a repair made from it passes the checks, otherwise the tutor says that it is not certain; the search for the fault begins when the tutor is opened, or after a failed check when the model is loaded; when the quick search does not find the fault, the result of the check and a hint are shown at once and the full answer takes their place later; asked straight away about 18 wrong attempts, something certain stood on the page after 3 seconds for half of them and after 8 at the latest; on 36 wrong attempts half of the full answers came within 23 seconds, and the longest took 38; for 12 of these 36 the tutor could not find the cause and said so |
| FR-15 | The tutor is off during a skill check | The server refuses, not only the page |
| FR-16 | A skill check measures writing code without help: one form before, the other after, the first again after 14 days; which form is first is drawn | Both forms test the same skills with different tasks; every reference answer passes; typical wrong answers fail |
| FR-17 | The learner can save the skill check results as a file and share it by choice | The file has no name, email, code or path; nothing is ever sent by the course |
| FR-18 | A page shows a model for each kind of job, with what is installed and what fits this computer | A model marked as tested has a stored run on a named computer; a model that does not fit is never suggested |
| FR-19 | Each lesson lists up to three genuine videos on its exact topic, or says that none was found | Every address answers; old code is marked; the page says how the videos were judged |
| FR-20 | One command reruns every lesson; another tries the newest library versions in a separate copy | A lesson broken on purpose is named |
| FR-21 | The final app runs locally and hosted from the same files | Restart keeps the talk, user B cannot read user A, no key is in the image, and one smoke test runs against any address |
| FR-22 | A training lesson really trains or opens a small model on this computer | It ends within two minutes and 6 GB on the M2 Pro; only one runs at a time; without the files the page says how to get them |
| FR-23 | No lesson needs an account or a payment to be passed | What needs an account is marked as optional, with its cost and with what leaves the computer |
| FR-24 | One file sets up everything on macOS, Windows (in its Linux, WSL) and Linux, and repairs what fails | Every part is tested by using it; damaged libraries, damaged or missing models, a broken connection and a used address are repaired without a question; progress and trained models are never touched; a healthy model is never deleted; what no repair can change is said in plain words before the downloads |

## 6. Business rules
- BR-01 No fake results: output shown as a run is always from a real run.
- BR-02 Scripted-model lessons are labelled as scripted.
- BR-03 Library versions are pinned; every lesson is re-run before a version changes.
- BR-04 The course never claims to make someone "the best". It shows what they have proved they can build.

- BR-05 A cloud model is never used unless the learner chose it on that screen, and the page says before that the text leaves the computer and may cost money.
- BR-06 Nothing is called tested that was not run. The hosted lesson says so until someone has really put it online.
- BR-07 Numbers from few learners are shown as counts, never as percentages.

## 7. Data flow
Level 0: Learner <-> AgentMaster <-> local model server.

Level 1:
1. Lesson files -> Lesson service -> page.
2. Learner code -> Runner (separate process, time limit) -> output, error, graph, state steps -> page.
3. Exercise code -> Checker -> pass or fail with reason -> Progress store.
4. Progress store -> Review scheduler -> today's review list.

## 8. Non-functional requirements
- NFR-01 Listens on 127.0.0.1 only.
- NFR-02 All files stay in the AgentMaster folder, except the models that Ollama stores itself.
- NFR-03 Code without a model call starts within 3 seconds on the M2 Pro.
- NFR-04 Usable by keyboard, with readable contrast.
- NFR-05 One command starts everything.

## 9. Architecture
FastAPI server, Flutter page with Lucia (built into `web/`), SQLite progress store, lessons as files,
Python 3.13, langchain 1.7.1, langgraph 1.3.6, Ollama with qwen3:8b.

## 10. Build order
1. Runner, checker and lesson validator, with tests.
2. Page and progress store, with one full lesson from Stage 0 and one from Stage 3.
3. Stages 0 to 9 in order; each stage's exercises must pass FR-05 before the next begins.
