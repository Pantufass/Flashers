"use strict";

const $ = (s) => document.querySelector(s);

// ---------- networking ----------
const SERVER = (location.protocol === "https:" ? "wss://" : "ws://") + (location.host || "localhost:8080");
const ws = new WebSocket(SERVER);

function send(msg) {
  if (ws.readyState === WebSocket.OPEN) ws.send(JSON.stringify(msg));
}

ws.onmessage = (ev) => {
  const m = JSON.parse(ev.data);
  if (m.t === "error") $("#join-error").textContent = m.msg || "Something went wrong";
};

function show(name) {
  document.querySelectorAll(".screen").forEach((s) => s.classList.toggle("active", s.id === "s-" + name));
  if (name === "draw") fit();
}

// ---------- start screen ----------
$("#join-btn").onclick = () => {
  const name = $("#name-input").value.trim();
  if (!name) return ($("#join-error").textContent = "Pick a name");
  $("#join-error").textContent = "";
  send({ t: "join", name });
  show("draw");
};

// ---------- drawing ----------
// Strokes are stored in a fixed 1000x750 space so the host can scale them to any size.
const LW = 1000, LH = 750;
const canvas = $("#canvas");
const ctx = canvas.getContext("2d");
let strokes = [];
let current = null;
let color = "#000000";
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
  ctx.fillStyle = "#fff";
  ctx.fillRect(0, 0, canvas.width, canvas.height);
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
};
