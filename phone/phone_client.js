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
  clearInterval(voteTimer);
  setSuspect(false);
  inRound = false;
  drawing = false;
  clearTimeout(retryTimer);
  clearTimeout(giveUpTimer);
  retryTimer = giveUpTimer = null;
  if (ws) {
    ws.onclose = null;
    ws.close();
    ws = null;
  }
  // Drop any unsent drawing so the next join starts with a blank canvas.
  base = [];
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
  if (m.type === "round_start") startReveal(m);
  if (m.type === "draw_start" && inRound) startDrawing(m);
  if (m.type === "draw_end") endDrawing();
  if (m.type === "flash") flash(m.duration);
  if (m.type === "suspect") setSuspect(!!m.on);
  if (m.type === "lobby") backToLobby();
  if (m.type === "vote_start") startVote(m);
  if (m.type === "vote_end") endVote();
}

// Voting: one button per other player (the game leaves this phone's own player out).
// The picked one is highlighted; tapping another changes the vote until time runs out.
let voteTimer = null;

// While this player has 2+ votes the game keeps their screen white; the vote buttons stay
// visible and usable on top of it.
function setSuspect(on) {
  document.body.classList.toggle("suspect", on);
}

function startVote(m) {
  setSuspect(false);
  const candidates = Array.isArray(m.players) ? m.players : [];
  if (!candidates.length) return showWait("Voting…");
  const list = $("#vote-list");
  list.replaceChildren();
  candidates.forEach((p) => {
    const btn = document.createElement("button");
    btn.className = "vote-btn";
    btn.textContent = p.name;
    btn.onclick = () => {
      if (!send({ type: "vote", target: p.id })) return;
      list.querySelectorAll(".vote-btn").forEach((b) => b.classList.toggle("sel", b === btn));
    };
    list.appendChild(btn);
  });
  startVoteCountdown(Number(m.seconds) || 0);
  show("vote");
}

// Counts down on the vote screen; the game sends "vote_end" when the time is really up.
function startVoteCountdown(seconds) {
  clearInterval(voteTimer);
  const label = $("#vote-time");
  if (!(seconds > 0)) return (label.textContent = "");
  const endsAt = Date.now() + seconds * 1000;
  const tick = () => {
    label.textContent = Math.max(0, Math.ceil((endsAt - Date.now()) / 1000)) + "s";
  };
  tick();
  voteTimer = setInterval(tick, 250);
}

function endVote() {
  clearInterval(voteTimer);
  setSuspect(false);
  const picked = $("#vote-list .vote-btn.sel");
  showWait(picked ? `Voting over! You voted for ${picked.textContent}.` : "Voting over!");
}

// The game went back to its lobby: wait there for the next game to start.
function backToLobby() {
  clearInterval(voteTimer);
  setSuspect(false);
  inRound = false;
  drawing = false;
  showWait("Waiting for the game to start…");
}

// Covers the whole screen with the flash animation for `seconds` (Godot sends "duration"
// in seconds), looping its frames at a slow pace.
// A new flash while one is showing restarts the timer with the new duration.
// Touches go through the overlay, so drawing still works underneath.
const FLASH_FRAME_MS = 300;
let flashTimer = null;
let flashFrameTimer = null;
function flash(seconds) {
  const ms = Number(seconds) * 1000;
  if (!(ms > 0)) return;
  const overlay = $("#flash");
  const frames = overlay.querySelectorAll("img");
  let frame = 0;
  const showFrame = () => frames.forEach((img, i) => img.classList.toggle("show", i === frame));
  showFrame();
  overlay.classList.add("on");
  clearInterval(flashFrameTimer);
  flashFrameTimer = setInterval(() => {
    frame = (frame + 1) % frames.length;
    showFrame();
  }, FLASH_FRAME_MS);
  clearTimeout(flashTimer);
  flashTimer = setTimeout(() => {
    overlay.classList.remove("on");
    clearInterval(flashFrameTimer);
  }, ms);
}

// Time's up: send whatever is on the canvas (even if empty) and go to the wait screen,
// the same as pressing Done. A phone that already sent its drawing just updates the text.
function endDrawing() {
  inRound = false;
  if (drawing) return submitDrawing("Time's up! Drawing sent.");
  showWait("Time's up! Waiting for the others…");
}

// True once this phone has had a round_start, so a "draw_start" without one is ignored.
let inRound = false;
// True while the canvas is open and this round's drawing hasn't been sent yet.
let drawing = false;
// Set by round_start; imposters get the Flash button while drawing.
let isImposter = false;

// Shows the prompt (or that this player is the imposter) until the game says to draw.
function startReveal(m) {
  // The colour changes every round; it's only used for the brush, never shown as text.
  color = PLAYER_COLORS[m.color] || "#ffffff";
  const imposter = !!m.is_imposter;

  // Everyone sees the same layout; the imposter just gets this text in place of the prompt.
  const promptText = imposter ? "You are the imposter!" : m.prompt || "";
  $("#reveal-prompt").textContent = promptText;

  // Same text, smaller, stays visible above the canvas while drawing.
  $("#prompt").textContent = imposter ? promptText : promptText ? "Draw: " + promptText : "";

  isImposter = imposter;

  // The game shows the countdown on the main screen and sends "draw_start" when it ends.
  inRound = true;
  drawing = false;
  show("reveal");
}

function showWait(text) {
  $("#wait-name").textContent = myName;
  $("#wait-text").textContent = text;
  show("wait");
}

// Drawing phase: the canvas starts with what other players already drew on the drawing this
// phone got (empty in round 1); the prompt was filled in by startReveal.
function startDrawing(m) {
  base = Array.isArray(m.base) ? m.base : [];
  strokes = [];
  current = null;
  drawing = true;
  // One flash per round: shown again (and usable) at the start of each drawing stage.
  const flashBtn = $("#flash-btn");
  flashBtn.hidden = !isImposter;
  flashBtn.disabled = false;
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
// This player's own strokes this round: the only ones undo/clear touch and the only ones sent.
let strokes = [];
// Strokes earlier players drew on this drawing, shown underneath and never sent back.
let base = [];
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
  yellow: "#fdd835",
  cyan: "#00bcd4",
};
// Brush thickness in logical units (the canvas is 1000 wide); picked with the size buttons.
let width = 8;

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
  base.forEach(drawStroke);
  strokes.forEach(drawStroke);
}

function toLogical(e) {
  const r = canvas.getBoundingClientRect();
  return [
    Math.round((e.clientX - r.left) / r.width * LW),
    Math.round((e.clientY - r.top) / r.height * LH),
  ];
}

// Only drawing inside the canvas counts: when the finger leaves it the stroke ends at the
// edge, and a new stroke starts where the finger comes back in.
const inside = ([x, y]) => x >= 0 && x <= LW && y >= 0 && y <= LH;

// Where the line from `a` (inside the canvas) to `b` (outside it) crosses the canvas edge.
function edgePoint(a, b) {
  let t = 1;
  [LW, LH].forEach((max, i) => {
    if (b[i] < 0) t = Math.min(t, -a[i] / (b[i] - a[i]));
    if (b[i] > max) t = Math.min(t, (max - a[i]) / (b[i] - a[i]));
  });
  return [Math.round(a[0] + (b[0] - a[0]) * t), Math.round(a[1] + (b[1] - a[1]) * t)];
}

// Last finger position while it's down (null when it isn't), in canvas units.
let last = null;

function startStroke(p) {
  current = { c: color, w: width, p: [...p] };
  strokes.push(current);
}

canvas.addEventListener("pointerdown", (e) => {
  canvas.setPointerCapture(e.pointerId);
  last = toLogical(e);
  if (inside(last)) startStroke(last);
  redraw();
});

canvas.addEventListener("pointermove", (e) => {
  if (!last) return;
  const p = toLogical(e);
  if (inside(p)) {
    // Coming back in: the new stroke starts on the edge it crossed.
    if (!current) startStroke(inside(last) ? last : edgePoint(p, last));
    current.p.push(...p);
  } else if (current) {
    // Leaving: finish the stroke on the edge.
    current.p.push(...edgePoint(last, p));
    current = null;
  }
  last = p;
  redraw();
});

function endPointer() {
  current = null;
  last = null;
}
canvas.addEventListener("pointerup", endPointer);
canvas.addEventListener("pointercancel", endPointer);

// ---------- tools ----------
const SIZES = [4, 8, 16];

// One button per thickness, showing a dot of that size; the selected one is outlined.
const palette = $("#palette");
SIZES.forEach((size) => {
  const btn = document.createElement("button");
  btn.className = "swatch" + (size === width ? " sel" : "");
  const dot = document.createElement("span");
  dot.className = "dot";
  dot.style.width = dot.style.height = size * 1.5 + "px";
  btn.appendChild(dot);
  btn.onclick = () => {
    width = size;
    palette.querySelectorAll(".swatch").forEach((b) => b.classList.toggle("sel", b === btn));
  };
  palette.appendChild(btn);
});

$("#undo-btn").onclick = () => { strokes.pop(); redraw(); };
$("#clear-btn").onclick = () => { strokes = []; redraw(); };

// Imposter's Flash: the game turns every other phone white for a moment.
$("#flash-btn").onclick = () => {
  if (send({ type: "flash" })) $("#flash-btn").disabled = true;
};

$("#send-btn").onclick = () => {
  if (!strokes.length) return;
  submitDrawing("Drawing sent! Waiting for the others…");
};

// Sends the drawing once per round, either from Done or when the game says time is up.
function submitDrawing(waitText) {
  if (!drawing) return;
  drawing = false;
  send({ t: "submit", kind: "drawing", strokes });
  base = [];
  strokes = [];
  current = null;
  redraw();
  showWait(waitText);
}
