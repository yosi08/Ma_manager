// 졸라맨 그리기, 그림 캐릭터 걷기, 끌기와 돌아다니기
import { settings, saveSettings } from "./store.js";

export const character = { mood: "idle", walking: false, facing: 1, paused: () => false, onTap: () => {}, onMove: () => {} };
const canvas = document.getElementById("character");
const ctx = canvas.getContext("2d");
let pos = { x: 0, y: 0 }, goal = null, restUntil = 0, happyUntil = 0;
let image = null, shape = null, animated = false;
const gif = document.createElement("img");
gif.style.cssText = "position:fixed;pointer-events:none;object-fit:contain;z-index:1";
document.body.append(gif);

export const size = () => ({ w: 120 * settings.size, h: 170 * settings.size });
export const rect = () => ({ ...pos, ...size() });
export function happy() { happyUntil = performance.now() + 2000; }

// 불투명한 부분의 위치를 재서 다리를 어디서 나눌지 정한다
function measure(img) {
  const side = 160, c = document.createElement("canvas");
  c.width = c.height = side;
  const g = c.getContext("2d", { willReadFrequently: true });
  g.drawImage(img, 0, 0, side, side);
  const alpha = g.getImageData(0, 0, side, side).data;
  const solid = (x, y) => alpha[(y * side + x) * 4 + 3] > 127;
  const all = [...Array(side).keys()];
  const rows = all.filter((y) => all.some((x) => solid(x, y)));
  if (rows.length < 2) return { bottom: 1, height: 1, middle: 0.5, width: 1 };
  const top = rows[0], bottom = rows.at(-1);
  const band = Math.max(top, bottom - Math.floor((bottom - top) / 8));
  const xs = [];
  for (let y = band; y <= bottom; y++) for (const x of all) if (solid(x, y)) xs.push(x);
  xs.sort((a, b) => a - b);
  return { bottom: (bottom + 1) / side, height: (bottom - top + 1) / side,
    middle: (xs[xs.length >> 1] + 0.5) / side, width: all.filter((x) => rows.some((y) => solid(x, y))).length / side };
}

export function loadImage() {
  image = shape = null;
  animated = settings.image.startsWith("data:image/gif");
  gif.hidden = !animated;
  if (!settings.image) return;
  if (animated) { gif.src = settings.image; return; }
  const img = new Image();
  // 그사이에 다른 그림으로 바뀌었으면 버린다
  const src = settings.image;
  img.onload = () => { if (src !== settings.image) return; image = img; shape = measure(img); };
  img.src = settings.image;
}

export async function setImage(file) {
  if (!file?.type.startsWith("image/")) return "이미지 파일을 골라 주세요.";
  const url = await new Promise((resolve) => { const r = new FileReader(); r.onload = () => resolve(r.result); r.readAsDataURL(file); });
  let data = url;
  if (file.type !== "image/gif") {
    const img = new Image();
    img.src = url;
    try { await img.decode(); } catch { return "이 이미지는 열 수 없어요."; }
    const k = Math.min(1, 700 / Math.max(img.naturalWidth || 700, img.naturalHeight || 700));
    const c = document.createElement("canvas");
    c.width = Math.round((img.naturalWidth || 700) * k);
    c.height = Math.round((img.naturalHeight || 700) * k);
    c.getContext("2d").drawImage(img, 0, 0, c.width, c.height);
    data = c.toDataURL("image/png");
  }
  const before = settings.image;
  try { saveSettings({ image: data }); } catch { settings.image = before; return "이미지가 너무 커서 저장하지 못했어요."; }
  loadImage();
  happy();
  return null;
}
export function resetImage() { saveSettings({ image: "" }); loadImage(); }

function stickman(t, mood, walking) {
  const s = Math.min(size().w / 120, size().h / 170);
  ctx.scale(s, s);
  const jump = mood === "happy" ? -Math.abs(Math.sin(t * 8)) * 10 : 0;
  const swing = mood === "dragging" ? Math.sin(t * 9) * 9 : 0;
  const head = [60, 32 + jump], neck = [60, 52 + jump], hip = [60, 104 + jump];
  let arms = [[[42, 72 + jump], [33, 96 + jump]], [[78, 72 + jump], [87, 96 + jump]]];
  if (mood === "listening") arms[1] = [[90, 58], [80, 34]];
  if (mood === "thinking") arms[1] = [[80, 76], [66, 50 + Math.sin(t * 6) * 2]];
  if (mood === "talking") { arms[0][1] = [26, 66 + Math.sin(t * 8) * 8]; arms[1][1] = [94, 66 - Math.sin(t * 8) * 8]; }
  if (mood === "dragging") arms = [[[30, 58], [22, 24]], [[90, 58], [98, 24]]];
  if (mood === "happy") arms = [[[36, 60 + jump], [24, 30 + jump]], [[84, 60 + jump], [96, 30 + jump]]];
  const step = Math.sin(t * 9);
  if (walking) arms = [[[46 - 4 * step, 76], [36 - 10 * step, 92]], [[74 + 4 * step, 76], [84 + 10 * step, 92]]];

  const body = new Path2D();
  body.arc(head[0], head[1], 20, 0, Math.PI * 2);
  body.moveTo(...neck); body.lineTo(...hip);
  for (const [elbow, hand] of arms) { body.moveTo(60, neck[1] + 8); body.lineTo(...elbow); body.lineTo(...hand); }
  for (const side of [-1, 1]) {
    body.moveTo(...hip);
    if (walking) {
      const lift = Math.max(0, Math.cos(t * 9) * side) * 12;
      body.lineTo(60 + side * 5 + step * side * 14 + character.facing * lift * 0.6, 132 - lift * 0.5);
      body.lineTo(60 + side * 8 + step * side * 24, 160 - lift);
    } else {
      body.lineTo(60 + side * 14 + swing, 132 + jump);
      body.lineTo(60 + side * 22 + swing * 1.8, 160 + jump);
    }
  }
  ctx.lineCap = ctx.lineJoin = "round";
  ctx.strokeStyle = "#fff"; ctx.lineWidth = 10; ctx.stroke(body);
  ctx.fillStyle = "#fff"; ctx.beginPath(); ctx.arc(head[0], head[1], 20, 0, Math.PI * 2); ctx.fill();
  ctx.strokeStyle = "#000"; ctx.lineWidth = 5; ctx.stroke(body);
  ctx.fillStyle = "#000";
  const blink = t % 4 < 0.15;
  for (const dx of [-7, 7]) { ctx.beginPath(); ctx.ellipse(head[0] + dx, head[1] - 3, 2.5, blink ? 0.8 : 3, 0, 0, Math.PI * 2); ctx.fill(); }
  ctx.beginPath();
  if (mood === "talking" || mood === "dragging") {
    const open = mood === "dragging" ? 4 : 1.5 + Math.abs(Math.sin(t * 14)) * 3;
    ctx.ellipse(head[0], head[1] + 5 + open, 4, open, 0, 0, Math.PI * 2); ctx.fill();
  } else {
    ctx.lineWidth = 2.5; ctx.moveTo(head[0] - 7, head[1] + 7); ctx.quadraticCurveTo(head[0], head[1] + 14, head[0] + 7, head[1] + 7); ctx.stroke();
  }
}

// 그림을 자르지 않고 다리 쪽을 세로줄로 나눠 발을 번갈아 당겨 올린다
function picture(t, mood, walking) {
  const { w, h } = size(), pad = 8;
  const k = Math.min((w - pad * 2) / image.width, (h - pad * 2) / image.height);
  const iw = image.width * k, ih = image.height * k;
  const step = Math.sin(t * 9);
  let angle = 0, lift = 0;
  if (walking) { angle = step * 4; lift = -Math.abs(step) * 2; }
  else if (mood === "dragging") angle = Math.sin(t * 9) * 10;
  else if (mood === "listening") angle = 6;
  else if (mood === "talking") angle = Math.sin(t * 10) * 3;
  else if (mood === "thinking") angle = Math.sin(t * 3) * 5;
  else if (mood === "happy") lift = -Math.abs(Math.sin(t * 8)) * 8;

  ctx.translate((w - iw) / 2, (h - ih) / 2 + lift);
  const px = iw * shape.middle, py = ih * (mood === "dragging" ? 0 : shape.bottom);
  ctx.translate(px, py); ctx.rotate(angle * Math.PI / 180); ctx.translate(-px, -py);
  if (!walking || settings.legs <= 0) { ctx.drawImage(image, 0, 0, iw, ih); return; }

  const cut = ih * (shape.bottom - shape.height * settings.legs);
  const sc = image.height / ih;
  const strip = (from, to, squeeze) => {
    if (to - from <= 0) return;
    ctx.drawImage(image, from * sc, cut * sc, (to - from) * sc, image.height - cut * sc, from, cut, to - from + 0.3, (ih - cut) * squeeze);
  };
  ctx.drawImage(image, 0, 0, image.width, cut * sc, 0, 0, iw, cut + 0.5);
  const reach = shape.width * 0.22;
  const start = Math.max(0, (shape.middle - reach) * iw), end = Math.min(iw, (shape.middle + reach) * iw);
  strip(0, start, 1);
  strip(end, iw, 1);
  const count = Math.max(1, Math.floor((end - start) / 0.8)), column = (end - start) / count;
  for (let i = 0; i < count; i++) {
    const x = start + i * column, offset = (x + column / 2) / iw - shape.middle;
    const edge = Math.min(1, Math.max(0, Math.sin(Math.PI * Math.abs(offset) / reach) * 1.6));
    const weight = edge * edge * (3 - 2 * edge);
    const phase = offset < 0 ? step : -step;
    strip(x, x + column, 1 - 0.38 * Math.max(0, phase) * weight);
  }
}

function clamp() {
  const { w, h } = size();
  pos.x = Math.min(Math.max(0, pos.x), Math.max(0, innerWidth - w));
  pos.y = Math.min(Math.max(0, pos.y), Math.max(0, innerHeight - h));
}
export function resetPosition() {
  pos = { x: innerWidth - size().w - 24, y: innerHeight - size().h - 12 };
  clamp();
  saveSettings({ pos });
}

let last = performance.now(), hovering = false, drag = null;
function wander(now, dt) {
  const free = settings.roam && !drag && !hovering && character.mood === "idle" && now > happyUntil && !character.paused();
  if (!free || now < restUntil) return stop();
  const { w, h } = size();
  goal ??= { x: Math.random() * Math.max(0, innerWidth - w),
    y: settings.roam === 1 ? innerHeight - h : Math.random() * Math.max(0, innerHeight - h) };
  const dx = goal.x - pos.x, dy = goal.y - pos.y, d = Math.hypot(dx, dy), stride = 70 * settings.size * dt;
  if (d <= stride) { pos = { ...goal }; goal = null; restUntil = now + 500 + Math.random() * 2000; return stop(); }
  pos.x += dx / d * stride;
  pos.y += dy / d * stride;
  if (Math.abs(dx) > 1) character.facing = dx > 0 ? 1 : -1;
  character.walking = true;
  character.onMove();
}
function stop() {
  if (character.walking) { character.walking = false; saveSettings({ pos }); }
}

function frame(now) {
  wander(now, Math.min(0.1, (now - last) / 1000));
  last = now;
  clamp();
  const { w, h } = size(), dpr = devicePixelRatio || 1;
  if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) {
    canvas.width = Math.round(w * dpr); canvas.height = Math.round(h * dpr);
    canvas.style.width = w + "px"; canvas.style.height = h + "px";
  }
  canvas.style.transform = `translate(${pos.x}px, ${pos.y}px)`;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  ctx.clearRect(0, 0, w, h);
  const t = now / 1000;
  const mood = drag?.moved ? "dragging" : character.mood === "idle" && now < happyUntil ? "happy" : character.mood;
  const walking = character.walking && mood === "idle";
  if (animated) {
    Object.assign(gif.style, { left: pos.x + "px", top: pos.y + (walking ? -Math.abs(Math.sin(t * 9)) * 3 : 0) + "px", width: w + "px", height: h + "px" });
  } else if (image) {
    ctx.save(); picture(t, mood, walking); ctx.restore();
  } else if (!settings.image) {
    ctx.save(); stickman(t, mood, walking); ctx.restore();
  }
  const badge = mood === "listening" ? "🎙️" : mood === "thinking" ? "···".slice(0, 1 + Math.floor(t * 3) % 3) : "";
  if (badge) { ctx.fillStyle = "#fff"; ctx.beginPath(); ctx.roundRect(w - 34, 0, 34, 26, 13); ctx.fill(); ctx.fillStyle = "#000"; ctx.font = "bold 16px sans-serif"; ctx.textAlign = "center"; ctx.fillText(badge, w - 17, 18); }
  requestAnimationFrame(frame);
}

export function start() {
  pos = settings.pos ?? { x: innerWidth - size().w - 24, y: innerHeight - size().h - 12 };
  loadImage();
  canvas.addEventListener("pointerenter", () => (hovering = true));
  canvas.addEventListener("pointerleave", () => (hovering = false));
  canvas.addEventListener("pointerdown", (e) => {
    if (e.button) return;
    canvas.setPointerCapture(e.pointerId);
    drag = { x: e.clientX, y: e.clientY, from: { ...pos }, moved: false };
    goal = null;
  });
  canvas.addEventListener("pointermove", (e) => {
    if (!drag) return;
    const dx = e.clientX - drag.x, dy = e.clientY - drag.y;
    if (!drag.moved && Math.hypot(dx, dy) < 6) return;
    drag.moved = true;
    pos = { x: drag.from.x + dx, y: drag.from.y + dy };
    clamp();
    character.onMove();
  });
  const release = (e) => {
    if (!drag) return;
    const { moved } = drag;
    drag = null;
    if (e.pointerType !== "mouse") hovering = false;
    restUntil = performance.now() + 3000;
    if (moved) saveSettings({ pos }); else if (e.type === "pointerup") character.onTap();
  };
  canvas.addEventListener("pointerup", release);
  canvas.addEventListener("pointercancel", release);
  addEventListener("dragover", (e) => e.preventDefault());
  addEventListener("drop", async (e) => { e.preventDefault(); const file = e.dataTransfer.files[0]; if (file) await setImage(file); });
  requestAnimationFrame(frame);
}
