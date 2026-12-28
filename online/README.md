# The online app

One agent as a web app: login by token, separate conversations, answers in pieces, limits, and memory in Postgres.
The same files run on this computer and on a server. Only the settings differ.

**What was tried.** Everything under "On this computer" was run by the makers of this course on a Mac, in containers, with 512 MB of memory for the app. It used about 110 MB of them, and its image is 334 MB large. The test passed with the practice model and with qwen3:8b.
**The app was not yet tried at a public address by the makers of this course.** The steps for Railway, Render and Neon were compared with their official pages on 26 December 2026, and nobody has carried them out. No cloud model was called either. If their page says something else, their page is right.

| File | What it does |
|---|---|
| `agent.py` | The agent. Replace this one with your own |
| `settings.py` | Reads and checks the settings |
| `models.py` | Chooses the model |
| `memory.py`, `limits.py` | Conversations and counts, in Postgres or in the program's memory |
| `app.py`, `page/` | The web app and its page |
| `smoke.py` | The test for any address |
| `test_app.py` | Checks of the parts that cannot be seen from outside |

Write all commands in Terminal, in this folder: `cd ~/Desktop/AgentMaster/online` (or wherever your copy is).
Finder does not show files whose names begin with a dot, such as `.env`. To open one in TextEdit, write `open -e .env`.

## On this computer

### 1. Make the secrets
```
uv run python make_env.py
```
This makes the file `.env` with new random tokens for the users asha and ravi, and shows none of them. Never send this file to anyone, and never paste from it into a chat.

### 2. Try it without containers
```
MODEL_URL=http://localhost:11434 uv run uvicorn app:create --factory --env-file .env
```
Open http://localhost:8000. Your token is in `.env`, in the line USER_TOKENS: the part between `asha:` and the comma. Press Control and C to stop.
Conversations are lost when it stops, because there is no database yet.

### 3. Install the containers, once
If you already have Docker Desktop, open it and skip this step. Then leave out the line `colima start` in step 4 and the line `colima stop` in step 7.

The commands use Homebrew, a free program that installs other programs. `brew --version` shows whether you have it. If the answer is `command not found`, install it from https://brew.sh, and carry out the lines that it shows at the end under Next steps.
```
brew install colima docker docker-compose docker-buildx
mkdir -p ~/.docker/cli-plugins
ln -sf $(brew --prefix)/lib/docker/cli-plugins/docker-* ~/.docker/cli-plugins/
```
The last two lines let docker find its two helpers, compose and buildx. The first start in step 4 also downloads a small Linux system of about 320 MB, which can take long on a slow line.

### 4. Start
```
colima start --cpu 2 --memory 3
docker compose up --build --detach
docker compose ps
```
The first time takes some minutes. Wait until both show `healthy`.

### 5. Test
```
uv run python smoke.py http://localhost:8000
```
The last line gives you a conversation name. Restart everything, wait until it is ready (the second line does that), and look whether that conversation is still there:
```
docker compose restart
docker compose up --detach --wait
uv run python smoke.py http://localhost:8000 --again smoke-1234abcd
```

### 6. A real model
In `.env`, change `MODEL=practice` to `MODEL=ollama:qwen3:8b`. Ollama must be open. Then `docker compose up --detach --wait`, and run the smoke test again. It is slower now.

### 7. Stop
```
docker compose down
colima stop
```
The conversations stay. `docker compose down --volumes` deletes them too.

## Before you go online

- **Memory.** A server with 0.5 GB cannot hold qwen3:8b, which needs more than 5 GB. Online you need a cloud model, or `MODEL=practice` for a first try. Start with practice: it is free, and it shows whether everything around the model works.
- **Privacy.** With a cloud model, every question, the old messages and the results of the tools leave your server and go to that company. Tell your users.
- **Money.** The hosting service and the cloud model both cost money. Before you invite anybody, set a spending limit at the hosting service. At Ollama, pay-as-you-go uses credits that you buy, and we found no spending limit there for a single person: buy a small amount, and look in your account whether anything is bought again by itself. `ALL_PER_DAY` limits the questions, not the dollars.
- **Structured output** does not work with the cloud models of Ollama. This app does not use it.
- **Users.** Tokens that you hand out suit a few people whom you know. For the public, use a real login service.
- Run **one** copy of the app. The limit per minute, and the rule of one question at a time, are kept in its memory.

Make separate secrets for the server:
```
uv run python make_env.py .env.hosted
```
For the cloud model, make a key at https://ollama.com/settings/keys. Open the file with `open -e .env.hosted` and set these lines there. The key goes only into this file:
```
MODEL=ollama:gemma4:31b
MODEL_URL=https://ollama.com
OLLAMA_API_KEY=
```

## Railway (our first choice: no git needed)

New accounts get a trial of 30 days with 5 dollars. When it ends, the app stops until you choose a plan, and 30 days later the database is deleted. In the trial, some connections to the outside can be blocked until you confirm your account through GitHub or pay for Hobby. After the trial there is a free plan with 5 dollars of use in a month and up to 0.5 GB of memory, or Hobby for 5 dollars in a month. An app with an open database connection does not go to sleep, so it uses this up all the time.

1. Install the tool with Homebrew (see step 3 above) and log in. The browser opens.
   ```
   brew install railway
   railway login
   ```
2. Make a project, the database, and an empty service for the app.
   ```
   railway init --name agent-online
   railway add --database postgres
   railway add --service app
   railway service app
   ```
3. Give it the settings. These lines take the secrets from your file without showing them.
   ```
   for name in USER_TOKENS OLLAMA_API_KEY; do
     value=$(grep "^$name=" .env.hosted | cut -d= -f2-)
     [ -n "$value" ] && printf %s "$value" | railway variable set $name --stdin --service app --skip-deploys
   done
   railway variable set 'DATABASE_URL=${{Postgres.DATABASE_URL}}' MODEL=practice PER_MINUTE=10 PER_DAY=50 ALL_PER_DAY=200 --service app --skip-deploys
   ```
   Keep the single quotes around DATABASE_URL. Railway puts in the address of the service called Postgres. If your database has another name there, write that name. Do not set PORT: Railway does that.
4. Send the files. Railway finds the Dockerfile and builds the image. `.gitignore` keeps your `.env` files out.
   ```
   railway up --service app
   railway domain --service app
   ```
   The second line gives you the address.
5. On the Railway website, open the service, then Settings, and enter `/health` as the healthcheck path. A new version then gets visitors only when it answers. (The file `railway.json` for this is being retired, so we do not use it.)
6. Test it.
   ```
   uv run python smoke.py https://YOUR-ADDRESS --env .env.hosted
   ```
7. Now the cloud model:
   ```
   railway variable set MODEL=ollama:gemma4:31b MODEL_URL=https://ollama.com --service app
   ```
   Wait for the new deployment, and run the smoke test again.

**Log:** `railway logs --service app`. **Restart:** `railway restart --service app`, then the smoke test with `--again`.
**Going back:** on the website, open the service, then Deployments, the three dots beside the earlier one, and Rollback. It also brings back the old variables.
**Spending limit:** https://railway.com/workspace/usage, Set Usage Limits. At the hard limit everything is switched off.
**Taking it down:** `railway down --service app` stops the app. The database stays, runs on and costs money. `railway delete` deletes the whole project with all conversations, for ever. Afterwards delete the key at Ollama.

## Render with Neon (the other choice)

Render builds from a git repository, so you need an account at GitHub, GitLab or Bitbucket. Put this folder into a **private** repository, and check before you send it that no `.env` file is in the list except `.env.example`. A free service at Render sleeps after 15 minutes without a visitor and takes about a minute to wake. The free database of Render stops working after 30 days, and is deleted 14 days later. That is why we use Neon for the data.

1. At https://neon.com make a project. Press Connect and copy the connection string. Paste it only into `.env.hosted`, in a new line that begins with `DATABASE_URL=`.
2. At https://dashboard.render.com choose New, then Web Service, and choose your repository.
3. Set Language to Docker. If this folder is not the top of the repository, enter it as Root Directory. Choose the compute plan. Both the free one and the smallest paid one have 512 MB.
4. Under Advanced, enter `/health` as the health check path.
5. Add the environment variables USER_TOKENS, DATABASE_URL, MODEL, and for a cloud model MODEL_URL and OLLAMA_API_KEY. Copy each value from `.env.hosted` straight into the form. Do not import the whole file: it also holds DB_PASSWORD, which the server does not need. Do not set PORT: Render does that.
6. Press Deploy web service, wait, and test:
   ```
   uv run python smoke.py https://YOUR-NAME.onrender.com --env .env.hosted
   ```

**Log, settings and restart:** in the menu of the service. **Going back:** Deploys, then Rollback beside an earlier one. This also switches off automatic deployments until you turn them on again.
**Taking it down:** delete the service at Render and the project at Neon. Afterwards delete the key at Ollama.

`/health` does not ask the database, on purpose. Render asks it every few seconds. A question to the database each time would keep Neon awake day and night and use up its free hours.

## Your own agent

Replace `agent.py`. The app needs one function in it: `build_agent(model, saver)`. Give `saver` to create_agent as the checkpointer, and `context_schema` with the label user. Tools that read private data take the user from `runtime.context["user"]`. Start with tools that only read. The name Shop helper on the page is in `page/index.html`. A tool that changes something needs an approval, as in Stages 3 and 4, and this page has no button for that yet.

Then: `uv run python -m pytest -q -c /dev/null test_app.py`, `docker compose up --build --detach --wait`, and the smoke test.

## Packages

`requirements.in` names what the app uses, and `requirements.txt` fixes every version. To make it again: `uv pip compile requirements.in --python-version 3.13 --python-platform linux -o requirements.txt`.
