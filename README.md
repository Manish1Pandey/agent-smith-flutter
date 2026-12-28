<div align="center">

<img src="docs/pictures/banner.png" alt="AgentMaster. From no Python to your own AI agent. 126 lessons in LangChain and LangGraph where your code really runs, on your own computer, with a tutor beside you." width="100%">

<br><br>

macOS &nbsp;·&nbsp; Windows &nbsp;·&nbsp; Linux &nbsp;&nbsp;—&nbsp;&nbsp; no account, no API key, no cost

**[Start](#start)** &nbsp;·&nbsp; **[A lesson](#a-lesson-has-six-steps)** &nbsp;·&nbsp; **[The tutor](#a-tutor-that-explains-and-does-not-do-it-for-you)** &nbsp;·&nbsp; **[The route](#the-route)** &nbsp;·&nbsp; **[Built with](#built-with)** &nbsp;·&nbsp; **[Good to know](#good-to-know)** &nbsp;·&nbsp; **[Guide](docs/GUIDE.md)**

</div>

<br>

You have never written a line of code, and you want to build AI agents. This course starts there. The first lesson is your first program. Later you build a refund desk that waits for a person's approval, a research assistant that shows its sources, an app you can put online, and a tiny language model that you train yourself.

Everything runs on your computer. You write real code, it really runs, and you see what happened.

<br>

<img src="docs/pictures/run.gif" alt="A learner presses Run. The program prints: It costs 900 rupees. Below, the graph of the agent plays step by step: ask_model, use_tools, ask_model again, end." width="100%">

<p align="center"><sub>Your code builds an agent. Press play and watch it think: every step, and what it knew at that moment.</sub></p>

## Start

> **This is the Flutter version of AgentMaster.** Its page is built with Flutter and [Lucia](https://pub.dev/packages/flutter_lucia). The [original](https://github.com/Manish1Pandey/agent-smith) has the same lessons with a page in JavaScript. Both can run at the same time, each with its own progress. You need Flutter only if you want to change the page: `tools/build_page.sh` builds it again.

One file sets up everything. It downloads what is missing, tests every part by using it, and repairs what goes wrong.

### Mac and Linux

Open Terminal, paste this line and press Enter:

```sh
curl -fsSL https://raw.githubusercontent.com/Manish1Pandey/agent-smith-flutter/main/setup.sh | sh
```

<sub>A Mac with an M processor and macOS 14 or newer. Ubuntu 20.04, Debian 10, Fedora 29 or anything newer.</sub>

### Windows

1. [**Download the ZIP**](https://github.com/Manish1Pandey/agent-smith-flutter/archive/refs/heads/main.zip)
2. Right-click it and choose *Extract All*.
3. In the new folder, double-click `setup.cmd`.

<sub>Windows 11, or Windows 10 version 2004 or newer. Windows asks for your permission and may have to restart once. The setup then goes on by itself.</sub>

### Then

The page opens by itself. **You can begin while the rest still downloads.**

Next time, open the folder `AgentMaster-Flutter` (on Windows, the one you extracted) and double-click `start.command` on a Mac or `start.cmd` on Windows, or run `./start.sh` on Linux.

> [!TIP]
> Something does not work any more? Run the setup again. It finds the broken part and repairs it. Your progress stays.

## A lesson has six steps

| | Step | What you do |
|:-:|:--|:--|
| 1 | **Read** | One problem, one idea, in plain words. |
| 2 | **Guess** | Say what the code will do, before you see it. |
| 3 | **Run** | Run it. Change it. Run it again. |
| 4 | **Break** | Meet the mistake that everybody makes once, and repair it. |
| 5 | **Build** | Write it yourself. Checks show at once whether it works. |
| 6 | **Remember** | Questions come back after 1, 3, 7 and 21 days. |

Some lessons add a seventh, **Real**: your code works with a live model and gets a score, also on questions you never saw.

## A tutor that explains, and does not do it for you

<img src="docs/pictures/tutor.png" alt="The learner asks: Why does my code not work? It says None. The tutor answers that line 4 does the check but does not send the answer back." width="100%">

The tutor sees your code and what happened when it ran. It names a cause only after a repair made from it has passed the checks. When it cannot find the cause, it says so. It is a language model on your own computer, so it can still be wrong, and nothing you write to it leaves your computer.

## The route

<img src="docs/pictures/map.png" alt="The course map: every stage is a row of lessons that ends with a project." width="100%">

Each stage ends with a project. Pass it, and the next stage opens. If you know a stage already, go straight to its project.

| | Stage | Lessons | You finish by building |
|:-:|:--|:-:|:--|
| 0 | **Python from zero** | 13 | an expense tracker |
| 1 | **How language models work** | 8 | a message sorter |
| 2 | **LangChain** | 14 | a helper that answers from documents |
| 3 | **LangGraph** | 20 | a refund desk that waits for a person |
| 4 | **Real-world practice** | 12 | nothing new: you find and repair faults |
| 5 | **Search, models and tools** | 13 | a research assistant |
| 6 | **Put it online** | 9 | your own agent, ready for the internet |
| 7 | **Mastery** | 6 | three systems, with no steps given |
| 8 | **Build and train your own model** | 24 | an assistant on a model you trained |
| 9 | **What teams add** | 7 | a deep agent with a long job |

A **skill check** before, after Stage 4 and two weeks later shows what you can write without any help.

## Built with

You need to know none of this to begin. The lessons explain what you use, when you use it.

| Part | Technology |
|:--|:--|
| **Agents** | [LangChain](https://github.com/langchain-ai/langchain) 1.7, [LangGraph](https://github.com/langchain-ai/langgraph) 1.3, [Deep Agents](https://github.com/langchain-ai/deepagents), MCP |
| **Models on your computer** | [Ollama](https://ollama.com). The tutor is `qwen3:8b` |
| **Answers from documents** | Chroma (search by meaning), BM25 (search by words), a MiniLM model that sorts the results, pypdf |
| **Training your own model** | PyTorch, Transformers, PEFT (LoRA), starting from SmolLM2-135M |
| **Speech** | Whisper tiny |
| **Course server** | Python, FastAPI, Uvicorn, SQLite |
| **Course page** | Flutter for the web, with [Lucia](https://pub.dev/packages/flutter_lucia) for its state |
| **The app you put online** | FastAPI, PostgreSQL 17, Docker Compose |
| **Setup** | uv, shell scripts, PowerShell with WSL on Windows |
| **Tests** | pytest |

## Good to know

- **Space:** About 17 GB with all models.
- **Memory:** The tutor needs 11 GB or more. With less, the setup says so, and lessons that need no large model still work.
- **Does not run on:** Macs with an Intel processor, and Alpine Linux.
- **Internet:** For the setup, the videos and the optional online parts. Everything else works without it.
- **Your data:** Your code, your progress and your talk with the tutor stay on your computer.
- **Costs:** None. What needs an account or money, such as hosting, is marked as optional.
- **Licence:** [MIT](LICENSE). You may use, change and share the course, also in your own work, if you keep the licence text. The [fonts](flutter_app/fonts) inside it keep their own free licences.

<details>
<summary><b>What does the setup do when something fails?</b></summary>
<br>

```mermaid
flowchart LR
    A([Try the real thing]) -->|works| N([Next part])
    A -->|fails| B[Do this step]
    B --> C{Try it again}
    C -->|works| N
    C -->|fails| D[Read the message,<br/>choose the repair]
    D --> B
    D -->|nothing left to try| E([Say plainly what<br/>a person can do])
```

It waits when the internet is gone and goes on where a download broke. It replaces damaged libraries and models, finds another address when the usual one is taken, and uses your company's certificates when the network needs them. It never deletes your progress, a model you trained, or a healthy model of yours.

</details>

<details>
<summary><b>How honest are the lessons?</b></summary>
<br>

Every mistake, every answer, and every example that needs no live model is run by the tests, with the exact library versions in this folder. Where a model's replies are scripted, so that everybody sees the same result, the lesson says so.

What is still missing: the course has been tried by AI students, but not yet by real beginners. If you are one, you are exactly the person whose opinion counts. The setup for Windows was tested only with a stand-in for Windows, not yet on a real Windows computer.

</details>

<br>

<div align="center">
<sub>Updating, moving your progress, and changing lessons: see the <a href="docs/GUIDE.md">guide</a>.</sub>
</div>
