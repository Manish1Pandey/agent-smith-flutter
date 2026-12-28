# Guide

The details behind the [front page](../README.md). All commands run in the AgentMaster folder.

**The first time**, run the setup once. It downloads what is missing, tests every part, repairs what goes wrong and tries again. Then it starts the course.

- **Mac** (M processor, macOS 14 or newer): double-click `setup.command`. If macOS refuses, open System Settings, Privacy & Security, and press Open Anyway.
- **Windows** (10 version 2004 or newer, or 11): double-click `setup.cmd`. It makes a small Linux inside Windows, only for the course. Windows asks for your permission and may have to restart once; the setup then goes on by itself.
- **Linux** (Ubuntu 20.04, Debian 10, Fedora 29 or anything newer): open a terminal in this folder and run `./setup.sh`.

You can begin with the lessons after the first part, while the models still download. Everything together is about 17 GB, most of it the models for Ollama. If the setup is stopped, or the internet breaks, run it again: it goes on where it was. The tutor needs a computer with at least 11 GB of memory. With less, the setup says so, and the lessons work without it.
What the setup brings is in the hidden folder `.setup` and in `.venv`. Ollama keeps its models in your home folder. On Windows everything is in the small Linux: `wsl --unregister AgentMaster` removes it, together with your progress.

**Start:** double-click `start.command` on a Mac or `start.cmd` on Windows, or run `./start.sh` on Linux. The page opens by itself, usually at http://127.0.0.1:8765. Close the window to stop it.
**When something does not work any more:** run the setup again. It finds and repairs the part that is broken, and your progress stays.

**Order:** ten stages, 126 lessons. Each stage ends with a project, and passing it opens the next stage. If you already know a stage, go straight to its project. Do the reviews on the days they appear.

**Each lesson** has six steps: read, guess, run, break, build, remember. When your code builds a graph or an agent, press play to watch it run, with the state at every step.

**Tutor:** press *Ask the tutor* in any lesson. It runs on this computer, sees your code and what happened when it ran, and explains. It does not write the finished answer. It can be wrong, so run your code to be sure.

**Skill check:** ten small programs without help, before the course, after Stage 4 and two weeks later. It shows what you really learned. Nothing is sent anywhere.

**Videos:** made by other people and played inside the page. They need the internet, and no lesson needs them.

**Going online:** Stage 6 builds an app that runs on your computer and on a hosting account from the same files. See [online/README.md](../online/README.md). The makers of this course have not yet put it at a public address.

**Training your own model:** Stage 8 builds a tiny language model from zero, teaches a small ready-made one a new job, and joins it with a search in your own documents. Stage 9 also uses a small model that writes down speech. These lessons need three small open models, about 510 MB, which the setup downloads. They are kept in `models/`, and what you train is kept in `models/mine/`. This stage does not make something like ChatGPT, and it says why.

**Real model:** some lessons and practices use a real model through Ollama, free and offline. Most use `qwen3:8b`. A lesson that needs another one says so, and the page *Models* shows what fits this computer. The practices are the step called Real, which opens after Build. There your code answers several cases and gets a score. When it reaches the goal, a second set of hidden questions shows whether it also works on questions you never saw. The practices are not needed to open a stage.

**Your progress** is in `data/progress.db`. Copy that file to keep it. On Windows it is in the small Linux: open `\\wsl.localhost\AgentMaster\home\learner\AgentMaster\data` in the Explorer. To begin again, stop AgentMaster first, and then delete it. Code that you have not checked yet is kept in the browser.

**Updating to a new version:** stop AgentMaster and close its page. Give the old folder another name, put the new folder in its place, and copy the folder `data` from the old one into it, the folder `models` if you have one, and `online/.env` if you made one. Your progress, code and reviews come along. Do not copy the new files over the old ones: lessons that were removed would stay, and the course would not start. Keep the old folder until you have seen your progress in the new one.

**After changing a lesson** (when the program `uv` is not found, use `.setup/bin/uv`): `uv run python -m tools.check lessons/<file>`. Everything at once: `uv run pytest -q -n 4`.
The rules for lessons are in [AUTHORING.md](AUTHORING.md). To try the course with real beginners, read [PILOT.md](PILOT.md).

**Keeping it true:** `uv run python -m tools.upgrade` tries the newest library versions in a separate copy and names the lessons that break. `uv run python -m tools.video_check` finds videos that are gone. `uv run python -m tools.model_check` tests your models for the page Models. `tools/students.py` lets weak AI students take the course and an examiner question them.

The lessons describe the library versions in `uv.lock`. After an upgrade, run all the checks: a lesson that is no longer true will usually fail.

The page is written in Flutter, in `flutter_app/`, and its state is kept by the package Lucia, without `setState`. The finished page is in `web/`, with its fonts and its drawing engine included, so nothing is loaded from the internet, except a video after you press play. After a change in `flutter_app/`, build it again with `tools/build_page.sh`. That needs Flutter 3.50 or newer. Its tests run with `flutter test` in `flutter_app/`.
