// The chat page. Every text from a person or a model goes in with textContent, never as HTML.
const at = id => document.getElementById(id);
let token = sessionStorage.getItem("token") || "";   // forgotten when this tab is closed

const status = text => { at("status").textContent = text; };
const pause = seconds => new Promise(done => setTimeout(done, seconds * 1000));

async function call(path, options = {}) {
  const response = await fetch(path, { ...options, headers: { "Authorization": "Bearer " + token, "Content-Type": "application/json" } });
  if (response.ok) return response;
  const told = await response.json().catch(() => ({}));
  const error = new Error(typeof told.detail === "string" ? told.detail : "This did not work (" + response.status + ").");
  error.code = response.status;
  throw error;
}

function add(who, text) {
  const line = document.createElement("li");
  line.className = who;
  line.textContent = text;
  at("messages").append(line);
  line.scrollIntoView({ block: "nearest" });
  return line;
}

const path = () => "/chats/" + encodeURIComponent(at("chat").value);

async function open() {
  // Also used after a lost connection: the server finishes the answer, and we fetch it when it is ready.
  for (;;) {
    let saved;
    try { saved = await (await call(path())).json(); }
    catch (error) { if (error.code !== 404) throw error; saved = { messages: [], working: false }; }
    at("messages").replaceChildren();
    for (const message of saved.messages) add(message.who, message.text);
    if (!saved.working) return status("");
    status("The answer is still being written.");
    await pause(2);
  }
}

async function* events(response) {
  const reader = response.body.pipeThrough(new TextDecoderStream()).getReader();
  let rest = "";
  for (;;) {
    const { done, value } = await reader.read();
    if (done) return;
    const blocks = (rest + value).split("\n\n");
    rest = blocks.pop();                                // the last block may not be complete yet
    for (const block of blocks) {
      if (block.startsWith(":")) continue;              // a heartbeat
      const [first, second] = block.split("\n");
      yield { name: first.slice(7), data: JSON.parse(second.slice(6)) };
    }
  }
}

async function send(text) {
  const response = await call(path(), { method: "POST", body: JSON.stringify({ text }) });
  add("you", text);
  at("text").value = "";
  status("Working on it.");
  const line = add("assistant", "");
  let finished = false;
  try {
    for await (const { name, data } of events(response)) {
      if (name === "piece") line.textContent += data.text;
      if (name === "done") line.textContent = data.answer;
      if (name === "problem") { line.remove(); status(data.text); }
      if (name === "done") status("");
      finished = name !== "piece";
    }
  } catch { /* the connection was lost. The next lines take care of it */ }
  if (!finished) { status("The connection was lost. Looking for the answer."); await pause(1); await open(); }
}

async function enter() {
  const me = await (await call("/me")).json();
  sessionStorage.setItem("token", token);
  at("about").textContent = "Logged in as " + me.user + ". Model: " + me.model + (me.model === "practice" ? " (fixed rules, no AI)" : "") + ". Memory: " + me.memory + ".";
  at("login").hidden = true;
  at("room").hidden = false;
  await open();
}

function leave() {
  token = "";
  sessionStorage.removeItem("token");
  at("token").value = "";
  at("messages").replaceChildren();
  at("room").hidden = true;
  at("login").hidden = false;
}

async function attempt(work) {
  const buttons = document.querySelectorAll("button");
  buttons.forEach(b => { b.disabled = true; });
  try { await work(); }
  catch (error) { status(error.message || "The server cannot be reached."); if (error.code === 401) leave(); }
  finally { buttons.forEach(b => { b.disabled = false; }); }
}

at("login").onsubmit = e => { e.preventDefault(); token = at("token").value.trim(); attempt(enter); };
at("ask").onsubmit = e => { e.preventDefault(); if (at("text").value.trim()) attempt(() => send(at("text").value)); };
at("text").onkeydown = e => { if (e.key === "Enter" && !e.shiftKey && !e.isComposing) { e.preventDefault(); at("ask").requestSubmit(); } };
at("open").onclick = () => attempt(open);
at("delete").onclick = () => { if (confirm("Delete this conversation?")) attempt(async () => { await call(path(), { method: "DELETE" }); await open(); }); };
at("leave").onclick = () => { leave(); status(""); };
if (token) attempt(enter);
