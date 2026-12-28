<div align="center">

<img src="docs/pictures/banner.png" alt="AgentMaster. From no Python to your own AI agent. 126 lessons in LangChain and LangGraph where your code really runs, on your own computer, with a tutor beside you. The page is built with Flutter, its state is kept by Lucia, without setState." width="100%">

<br><br>

macOS &nbsp;·&nbsp; Windows &nbsp;·&nbsp; Linux &nbsp;&nbsp;—&nbsp;&nbsp; no account, no API key, no cost

**To learn:** &nbsp; [Start](#start) &nbsp;·&nbsp; [A lesson](#a-lesson-has-six-steps) &nbsp;·&nbsp; [The tutor](#a-tutor-that-explains-and-does-not-do-it-for-you) &nbsp;·&nbsp; [The route](#the-route) &nbsp;·&nbsp; [Good to know](#good-to-know)

**To see how it is made:** &nbsp; [Flutter and Lucia](#how-the-page-is-built) &nbsp;·&nbsp; [The Mac app](#as-a-mac-app) &nbsp;·&nbsp; [Change the page](#change-the-page-yourself) &nbsp;·&nbsp; [Built with](#built-with) &nbsp;·&nbsp; [Guide](docs/GUIDE.md)

</div>

<br>

You have never written a line of code, and you want to build AI agents. This course starts there. The first lesson is your first program. Later you build a refund desk that waits for a person's approval, a research assistant that shows its sources, an app you can put online, and a tiny language model that you train yourself.

Everything runs on your computer. You write real code, it really runs, and you see what happened.

The whole page is a **Flutter** app: the code editor with its colours, the moving graphs, the tutor and the course map. [Lucia](https://pub.dev/packages/flutter_lucia) keeps all of its state, and there is not one `setState` in it.

<br>

<img src="docs/pictures/run.gif" alt="A learner presses Run. The program prints: It costs 900 rupees. Below, the graph of the agent plays step by step: ask_model, use_tools, ask_model again, end." width="100%">

<p align="center"><sub>Your code builds an agent. Press play and watch it think: every step, and what it knew at that moment.</sub></p>

## Start

> [!NOTE]
> This is the Flutter version. The [original](https://github.com/Manish1Pandey/agent-smith) has the same lessons with a page in JavaScript. You can keep both: each has its own folder and its own progress. **You do not need Flutter to learn here.** The finished page is included.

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

Next time, open the folder `AgentMaster-Flutter` (on Windows, the one you extracted) and double-click `start.command` on a Mac or `start.cmd` on Windows, or run `./start.sh` on Linux. On a Mac, the course can also be [an app](#as-a-mac-app).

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

<img src="docs/pictures/tutor.png" alt="The learner asks: Why does my code not work? It says None. The tutor answers that the code checks for the words but does not return the result, and points to line 4." width="100%">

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

## How the page is built

```mermaid
flowchart LR
    subgraph page [The page, in Flutter]
        W[Widgets<br/>only draw] -->|a tap| S[Stores<br/>Lucia]
        S -->|what changed| W
        S --> A[Api<br/>lucia_net]
    end
    A <--> P[Course server<br/>FastAPI]
    P --> R[Runs your code]
    P --> T[Tutor<br/>Ollama]
    P --> D[(Your progress<br/>SQLite)]
```

**Stores know, widgets draw.** Every widget is a `StatelessWidget`. What can change lives in a store. This is the review page, shortened:

```dart
/// Today's review, one card at a time. The state is the number of the card.
class ReviewStore extends Store<int> {
  ReviewStore(this.due) : super(0);
  final List<Due> due;

  /// True when the open card is answered and the next one can come.
  late final answered = cell(false);

  bool get over => state >= due.length;

  void next() {
    answered.value = false;
    set(peek + 1);
  }
}

// In the page: Watch draws again when something that it read has changed.
Watch((context) => Column(children: [
      Text('Question ${store.state + 1} of ${store.due.length}'),
      if (store.answered.value) Btn('Next question', store.next),
    ]))
```

| In `flutter_app/lib` | What is there |
|:--|:--|
| [`stores/`](flutter_app/lib/stores) | All state: the open page, lessons, the code, the graph player, the tutor, review and the skill check |
| [`pages/`](flutter_app/lib/pages) | The pages, and the frame around them |
| [`parts/`](flutter_app/lib/parts) | What the pages share. The [code editor](flutter_app/lib/parts/editor.dart), the [graph](flutter_app/lib/parts/graph.dart) and columns that [stay in view](flutter_app/lib/parts/sticky.dart) are drawn here, with no package for them |
| [`look.dart`](flutter_app/lib/look.dart) | Colours, letters and sizes, in one place |

### It fits a phone, too

<img src="docs/pictures/phone.png" alt="Three iPhone screens: the course map, code being typed above the keyboard, and the graph of an agent after a run." width="100%">

<p align="center"><sub>Safari in the iPhone simulator. The line that you type stays above the keyboard.</sub></p>

## As a Mac app

<img src="docs/pictures/mac.png" alt="AgentMaster in its own window on a Mac. On the left the code of a refund agent, on the right what it printed and its graph: start, check, pay, end." width="100%">

<p align="center"><sub>The same course in its own window. It needs no browser and no Terminal.</sub></p>

The app starts the course when you open it and stops it when you quit. It is built on your own Mac, so you need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or newer and Xcode.

1. Set up the course as in [Start](#start).
2. In Terminal, go to the course folder and build the app:

   ```sh
   cd ~/AgentMaster-Flutter
   tools/install_mac_app.sh
   ```

3. Open **AgentMaster** from Applications, Launchpad or Spotlight.

- **Keep the course folder where it is.** The app runs the course from there. If you move the folder, run the script again.
- **macOS may ask** whether the app can use the folder, for example when it is on your Desktop. Choose *Allow*. It can ask again after you build the app again.
- **Your progress is shared.** A lesson that you pass in the app is also passed in the browser. Code that you have not finished stays where you typed it.
- **To update the app,** quit it and run the script again.

| Keys | |
|:--|:--|
| <kbd>⌘</kbd> <kbd>[</kbd> and <kbd>⌘</kbd> <kbd>]</kbd> | Back and forward |
| <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>M</kbd> | Course map |
| <kbd>⌘</kbd> <kbd>R</kbd> | Reload |

## Change the page yourself

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or newer. Set up the course first, then:

```sh
cd flutter_app
flutter test              # 32 tests, also for a phone with its keyboard open
cd ..
tools/build_page.sh       # builds flutter_app/ into web/
```

Reload the page in the browser, and your change is there. The server can keep running.

The tests need no server: they use answers that the real one gave, from [`test/data`](flutter_app/test/data). One of them fails as soon as somebody writes `setState`.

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
| **Course page** | [Flutter](https://flutter.dev) for the web and for the Mac app, [Lucia](https://pub.dev/packages/flutter_lucia) for its state, [lucia_net](https://pub.dev/packages/lucia_net) for talking to the server |
| **The app you put online** | FastAPI, PostgreSQL 17, Docker Compose |
| **Setup** | uv, shell scripts, PowerShell with WSL on Windows |
| **Tests** | pytest, flutter_test |

## Good to know

- **Space:** About 17 GB with all models.
- **Memory:** The tutor needs 11 GB or more. With less, the setup says so, and lessons that need no large model still work.
- **The page:** About 40 MB, because Flutter's drawing engine and letters for many languages are included. So it needs no internet. It is tested in Chrome and in Safari of the iPhone simulator, not yet in Firefox or on a real phone.
- **Only on this computer:** The course runs the code that you type, so it answers only the computer it runs on. Do not put it on the internet.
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
