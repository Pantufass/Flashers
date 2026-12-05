"use strict";

const $ = (s) => document.querySelector(s);

// ---------- networking ----------
const WS_URL = `ws://${location.hostname}:9080`;

// crypto.randomUUID() only exists in secure contexts (https/localhost),
// so build the id from getRandomValues, which works on plain http://LAN-IP.
function makeId() {
  const b = crypto.getRandomValues(new Uint8Array(16));
  return Array.from(b, (x) => x.toString(16).padStart(2, "0")).join("");
}

let myId = localStorage.getItem("playerId");
if (!myId) { myId = makeId(); localStorage.setItem("playerId", myId); }

let ws = null;
let myName = "";
let gameClosed = false;
let sessionId = null; // the game run we joined; set by the first "hello"
const CLOSE_CODE_GAME_CLOSED = 4000;
const RECONNECT_DELAY_MS = 1000;
const GIVE_UP_AFTER_MS = 10000;
let retryTimer = null;
let giveUpTimer = null;

function connect() {
  gameClosed = false;
  startGiveUpTimer();
  ws = new WebSocket(WS_URL);
  ws.onopen = () => {
    clearTimeout(giveUpTimer);
    giveUpTimer = null;
    // "join" is sent once the server's "hello" confirms it is the same game.
  };
  ws.onmessage = (ev) => {
    let m;
    try { m = JSON.parse(ev.data); } catch { return; }
    handle(m);
  };
  ws.onclose = (ev) => {
    // The host closed the game on purpose: stop reconnecting and go back to the join screen.
    if (gameClosed || ev.code === CLOSE_CODE_GAME_CLOSED) {
      disconnect("The game has ended.");
      return;
    }
    startGiveUpTimer();
    retryTimer = setTimeout(connect, RECONNECT_DELAY_MS);
  };
}

// Starts the 10s countdown on the first failure; later retries don't restart it.
function startGiveUpTimer() {
  if (giveUpTimer) return;
  giveUpTimer = setTimeout(() => disconnect("Could not connect to the game."), GIVE_UP_AFTER_MS);
}

function disconnect(message) {
  clearTimeout(retryTimer);
  clearTimeout(giveUpTimer);
  retryTimer = giveUpTimer = null;
  if (ws) {
    ws.onclose = null;
    ws.close();
    ws = null;
  }
  // Drop any unsent drawing so the next join starts with a blank canvas.
  strokes = [];
  current = null;
  redraw();
  show("join");
  $("#join-error").textContent = message;
}

function send(msg) {
  if (ws && ws.readyState === WebSocket.OPEN) {
    ws.send(JSON.stringify(msg));
    return true;
  }
  return false;
}

function handle(m) {
  if (m.type === "error") $("#join-error").textContent = m.msg || "Something went wrong";
  if (m.type === "game_closed") gameClosed = true;
  if (m.type === "hello") {
    // Reconnected to a different run of the game: the old one is over.
    if (sessionId && m.session !== sessionId) return disconnect("The game has ended.");
    sessionId = m.session;
    send({ type: "join", playerId: myId, name: myName });
  }
  if (m.type === "round_start") startDrawing(m);
}

function showWait(text) {
  $("#wait-name").textContent = myName;
  $("#wait-text").textContent = text;
  show("wait");
}

// Drawing phase: show this player's colour, role and prompt on a blank canvas.
function startDrawing(m) {
  color = PLAYER_COLORS[m.color] || "#ffffff";
  const role = $("#role");
  role.style.borderColor = color;
  role.classList.toggle("imposter", !!m.is_imposter);
  role.textContent = m.is_imposter ? "You are the imposter!" : "You are " + (m.color || "a player");
  $("#prompt").textContent = m.prompt ? "Draw: " + m.prompt : "";
  strokes = [];
  current = null;
  show("draw");
}

function show(name) {
  document.querySelectorAll(".screen").forEach((s) => s.classList.toggle("active", s.id === "s-" + name));
  if (name === "draw") fit();
}

// ---------- start screen ----------
$("#join-btn").onclick = () => {
  const name = $("#name-input").value.trim();
  if (!name) return ($("#join-error").textContent = "Pick a name");
  $("#join-error").textContent = "";
  myName = name;
  sessionId = null;
  connect();
  showWait("Waiting for the game to start…");
};

// ---------- drawing ----------
// Strokes are stored in a fixed 1000x750 space so the host can scale them to any size.
const LW = 1000, LH = 750;
const canvas = $("#canvas");
const ctx = canvas.getContext("2d");
let strokes = [];
let current = null;
// Brush colour; set to the player's colour when a round starts.
let color = "#ffffff";
// Player colour names from Godot -> bright shades that stand out on the dark canvas.
const PLAYER_COLORS = {
  red: "#e53935",
  green: "#43a047",
  blue: "#1e88e5",
  purple: "#ab47bc",
  orange: "#fb8c00",
  pink: "#ec407a",
};
const WIDTH = 10;

function fit() {
  const r = canvas.parentElement.getBoundingClientRect();
  let w = r.width, h = w * LH / LW;
  if (h > r.height) { h = r.height; w = h * LW / LH; }
  canvas.style.width = w + "px";
  canvas.style.height = h + "px";
  canvas.width = w * devicePixelRatio;
  canvas.height = h * devicePixelRatio;
  redraw();
}
window.addEventListener("resize", fit);

function drawStroke(s) {
  const p = s.p;
  ctx.strokeStyle = s.c;
  ctx.lineWidth = s.w;
  ctx.beginPath();
  ctx.moveTo(p[0], p[1]);
  for (let i = 2; i < p.length; i += 2) ctx.lineTo(p[i], p[i + 1]);
  if (p.length === 2) ctx.lineTo(p[0] + 0.1, p[1]); 
  ctx.stroke();
}

function redraw() {
  const scale = canvas.width / LW;
  ctx.setTransform(1, 0, 0, 1, 0, 0);
  // Clear to transparent so the canvas background from the CSS shows through.
  ctx.clearRect(0, 0, canvas.width, canvas.height);
  ctx.setTransform(scale, 0, 0, scale, 0, 0);
  ctx.lineCap = ctx.lineJoin = "round";
  strokes.forEach(drawStroke);
}

function toLogical(e) {
  const r = canvas.getBoundingClientRect();
  return [
    Math.round((e.clientX - r.left) / r.width * LW),
    Math.round((e.clientY - r.top) / r.height * LH),
  ];
}

canvas.addEventListener("pointerdown", (e) => {
  canvas.setPointerCapture(e.pointerId);
  current = { c: color, w: WIDTH, p: toLogical(e) };
  strokes.push(current);
  redraw();
});

canvas.addEventListener("pointermove", (e) => {
  if (!current) return;
  current.p.push(...toLogical(e));
  redraw();
});

canvas.addEventListener("pointerup", () => (current = null));
canvas.addEventListener("pointercancel", () => (current = null));

// ---------- tools ----------
const COLORS = ["#000000", "#ffffff", "#e53935", "#fb8c00", "#fdd835", "#43a047", "#1e88e5", "#8e24aa"];

$("#undo-btn").onclick = () => { strokes.pop(); redraw(); };
$("#clear-btn").onclick = () => { strokes = []; redraw(); };

$("#send-btn").onclick = () => {
  if (!strokes.length) return;
  send({ t: "submit", kind: "drawing", strokes });
  strokes = [];
  redraw();
  showWait("Drawing sent! Waiting for the others…");
};
