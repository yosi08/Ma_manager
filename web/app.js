import * as store from "./store.js";
import * as brain from "./brain.js";
import { character, start, rect, happy, setImage, resetImage, resetPosition, loadImage } from "./character.js";

const native = window.native;
const { settings, saveSettings } = store;
const $ = (id) => document.getElementById(id);
if (native) document.body.classList.add("desktop");

// 글자는 항상 textContent로 넣는다 (입력과 Claude 응답이 HTML로 해석되지 않게)
function el(tag, props = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (key.startsWith("on")) node.addEventListener(key.slice(2), value);
    else if (key in node) node[key] = value;
    else node.setAttribute(key, value);
  }
  node.append(...children.filter((c) => c != null && c !== false));
  return node;
}
const button = (text, onclick, cls = "pill") => el("button", { type: "button", className: cls, onclick }, text);

const canCode = () => Boolean(native) && settings.developer;
const tabs = () => [["today", "☀️", "오늘"], ["upcoming", "📅", "예정"], ["chat", "✨", "자비스"],
  ...(canCode() ? [["code", "💻", "코드"]] : []), ["settings", "⚙️", "설정"]];
const ui = { tab: "today", chat: [], busy: false, picking: false, notice: "" };
const code = { log: [], running: false, session: false, last: "" };
const drafts = {};

// ── 말풍선과 소리 ──
let bubbleTimer;
function say(text, { speak = false, seconds } = {}) {
  const bubble = $("bubble");
  bubble.textContent = text;
  bubble.hidden = false;
  placeBubble();
  clearTimeout(bubbleTimer);
  bubbleTimer = setTimeout(() => (bubble.hidden = true), (seconds ?? Math.min(20, 4 + text.length * 0.12)) * 1000);
  if (speak) speakOut(text);
}
function placeBubble() {
  const bubble = $("bubble");
  if (bubble.hidden) return;
  const c = rect();
  const x = Math.min(Math.max(4, c.x + c.w / 2 - bubble.offsetWidth / 2), innerWidth - bubble.offsetWidth - 4);
  let y = c.y - bubble.offsetHeight - 4;
  if (y < 4) y = c.y + c.h + 4;
  bubble.style.left = x + "px";
  bubble.style.top = y + "px";
}
// 음성으로 시작한 대화 중인지. 대답이 끝나면 다시 듣는다.
let conversing = false, speech = 0, player = null;
function stopSpeaking() {
  speech++;
  window.speechSynthesis?.cancel();
  player?.pause();
  player = null;
}
function speechEnded() {
  if (character.mood === "talking") character.mood = "idle";
  if (conversing && settings.conversation) setTimeout(() => { if (conversing && !recognition && !ui.busy) listen(true); }, 350);
}
async function speakOut(text) {
  stopSpeaking();
  if (!settings.speak) return;
  const current = speech;
  // 윈도우 앱은 마이크로소프트 뉴럴 음성을 먼저 쓴다
  if (native && settings.voice !== "system") {
    const mp3 = await native.tts({ text, voice: settings.voice });
    if (current !== speech) return;
    if (mp3) {
      const url = URL.createObjectURL(new Blob([mp3], { type: "audio/mpeg" }));
      player = new Audio(url);
      player.onended = () => { URL.revokeObjectURL(url); speechEnded(); };
      character.mood = "talking";
      player.play().catch(speechEnded);
      return;
    }
  }
  if (!window.speechSynthesis) return;
  const utterance = new SpeechSynthesisUtterance(text);
  utterance.lang = "ko-KR";
  // 기기에 자연스러운 한국어 음성이 있으면 그것을 고른다
  const voices = speechSynthesis.getVoices().filter((v) => v.lang.replace("_", "-").startsWith("ko"));
  utterance.voice = voices.find((v) => /natural|neural|premium|enhanced|고품질/i.test(v.name)) ?? voices[0] ?? null;
  utterance.onstart = () => (character.mood = "talking");
  utterance.onend = () => { if (current === speech) speechEnded(); };
  utterance.onerror = () => { if (character.mood === "talking") character.mood = "idle"; };
  speechSynthesis.speak(utterance);
}
let audio;
function chime() {
  try {
    audio ??= new AudioContext();
    const osc = audio.createOscillator(), gain = audio.createGain();
    osc.frequency.value = 880;
    gain.gain.setValueAtTime(0.2, audio.currentTime);
    gain.gain.exponentialRampToValueAtTime(0.001, audio.currentTime + 0.6);
    osc.connect(gain).connect(audio.destination);
    osc.start();
    osc.stop(audio.currentTime + 0.6);
  } catch {}
}

// ── 패널 ──
function open(tab = ui.tab) {
  ui.tab = tab;
  const wasHidden = $("panel").hidden;
  $("panel").hidden = false;
  $("bubble").hidden = true;
  if (wasHidden) placePanel();
  render();
}
// 자리가 있으면 캐릭터 옆에 연다. 캐릭터를 2배로 키워도 가려지지 않게 여유를 둔다.
function placePanel() {
  const panel = $("panel"), c = rect(), center = c.x + c.w / 2, gap = 128;
  sizePanel(settings.panelW, settings.panelH);
  const width = panel.offsetWidth;
  // 캐릭터 쪽 가장자리를 고정해서, 끌면 바깥쪽으로 늘어나게 한다
  const onLeft = center - gap - width >= 8, onRight = !onLeft && center + gap + width <= innerWidth - 8;
  panel.style.left = onRight ? center + gap + "px" : onLeft ? "auto" : "";
  panel.style.right = onLeft ? innerWidth - (center - gap) + "px" : onRight ? "auto" : "";
  panel.classList.toggle("on-right", onRight);
}
// 화면보다 커지지는 않는다
function sizePanel(w, h) {
  $("panel").style.width = `min(${w}px, calc(100vw - 24px))`;
  $("panel").style.height = `min(${h}px, calc(100dvh - 24px))`;
}
$("grip").onpointerdown = (e) => {
  e.preventDefault();
  const grip = e.currentTarget, panel = $("panel");
  const x = e.clientX, y = e.clientY, w = panel.offsetWidth, h = panel.offsetHeight;
  const side = panel.classList.contains("on-right") ? 1 : -1;
  grip.setPointerCapture(e.pointerId);
  grip.onpointermove = (m) => {
    saveSettings({ panelW: Math.max(320, w + side * (m.clientX - x)), panelH: Math.max(420, h + y - m.clientY) });
    sizePanel(settings.panelW, settings.panelH);
  };
  grip.onlostpointercapture = () => (grip.onpointermove = null);
};
function close() { $("panel").hidden = true; ui.picking = false; }

function render() {
  renderHome();
  if ($("panel").hidden) return;
  // 다시 그려도 쓰던 글과 커서가 남게 한다
  const active = document.activeElement?.dataset?.draft;
  const scroller = document.querySelector("#content .scroll");
  const offset = scroller?.scrollTop ?? 0;
  const today = store.todayTasks(), done = today.filter((t) => t.done).length;
  const titles = {
    today: [store.label(store.today()), today.length === 0 ? "할 일을 적어 보세요" : done === today.length ? "오늘 할 일을 모두 끝냈어요 🎉" : `${today.length - done}개 남았어요`],
    upcoming: ["예정", `${store.upcomingTasks().length}개의 일이 기다려요`],
    chat: ["자비스", native ? "Ctrl + Alt + Space 로 부를 수 있어요" : "말하거나 적어 주세요"],
    code: ["Claude Code", "파일 읽기와 수정까지 할 수 있어요"],
    settings: ["설정", "내 비서 꾸미기"],
  };
  [$("title").textContent, $("subtitle").textContent] = titles[ui.tab];
  $("content").replaceChildren(...views[ui.tab]());
  $("tabs").replaceChildren(...tabs().map(([id, icon, name]) =>
    el("button", { type: "button", className: ui.tab === id ? "active" : "", onclick: () => { ui.picking = false; open(id); } }, el("b", {}, icon), name)));
  if (active) document.querySelector(`[data-draft="${active}"]`)?.focus();
  const next = document.querySelector("#content .scroll");
  if (next) next.scrollTop = ui.tab === "chat" || (ui.tab === "code" && !ui.picking) ? next.scrollHeight : offset;
}

function renderHome() {
  const now = new Date();
  $("clock").textContent = store.timeOf(now);
  $("date").textContent = store.label(store.today());
  const left = store.todayTasks().filter((t) => !t.done).length;
  $("summary").textContent = left ? `오늘 할 일 ${left}개` : "";
}

function input(name, props, onEnter) {
  const node = el(props.rows ? "textarea" : "input", { ...(props.rows ? {} : { type: "text" }), ...props });
  node.dataset.draft = name;
  node.value = drafts[name] ?? "";
  node.addEventListener("input", () => (drafts[name] = node.value));
  // 한글 조합 중의 Enter는 무시한다
  node.addEventListener("keydown", (e) => { if (e.key === "Enter" && !e.shiftKey && !e.isComposing) { e.preventDefault(); onEnter?.(); } });
  return node;
}
const empty = (text) => el("div", { className: "empty" }, text);

function taskRow(task, showDay) {
  const overdue = !task.done && task.day < store.today();
  const detail = [overdue ? "밀림 · " + store.label(task.day) : showDay ? store.label(task.day) : "", task.time ? "🔔 " + task.time : ""].join(" ").trim();
  return el("div", { className: "card row" },
    button(task.done ? "✓" : "", () => { if (store.setDone(task.id, !task.done) && task.done) happy(); }, "check" + (task.done ? " on" : "")),
    el("div", { className: "grow" }, el("div", { className: task.done ? "done" : "" }, task.title),
      detail && el("div", { className: overdue ? "warn" : "dim" }, detail)),
    button("✕", () => store.remove(task.id), "dim"));
}

function addBar(upcoming) {
  const key = upcoming ? "later" : "now";
  const submit = () => {
    const title = drafts[key];
    if (!title?.trim()) return;
    drafts[key] = "";
    const tomorrow = new Date(Date.now() + 86400000);
    store.add(title, upcoming ? drafts.day || store.dayOf(tomorrow) : store.today(), drafts[key + "Time"]);
    drafts[key + "Time"] = "";
  };
  const picker = (type, name, fallback) => el("input", { type, value: drafts[name] || fallback, onchange: (e) => (drafts[name] = e.target.value), "aria-label": type === "date" ? "날짜" : "알림 시간" });
  return el("div", { className: "card" },
    el("div", { className: "row" }, input(key, { placeholder: upcoming ? "나중에 할 일" : "오늘 할 일" }, submit), button("+", submit, "round")),
    el("div", { className: "row" }, upcoming && picker("date", "day", store.dayOf(new Date(Date.now() + 86400000))),
      el("span", { className: "dim" }, "🔔 알림"), picker("time", key + "Time", "")));
}

const views = {
  today: () => [addBar(false), store.todayTasks().length
    ? el("div", { className: "scroll" }, ...store.todayTasks().map((t) => taskRow(t))) : empty("오늘 할 일이 없어요")],
  upcoming: () => [addBar(true), store.upcomingTasks().length
    ? el("div", { className: "scroll" }, ...store.upcomingTasks().map((t) => taskRow(t, true))) : empty("예정된 일이 없어요")],
  chat: () => [
    ui.chat.length
      ? el("div", { className: "scroll" }, ...ui.chat.map((c) => el("div", { className: "msg " + (c.user ? "user" : "bot") }, c.text)), ui.busy && el("div", { className: "dim" }, "생각 중…"))
      : empty(brain.canAsk() ? "이렇게 말해 보세요\n\n“내일 3시에 치과 추가해 줘”\n“보고서 다 했어”"
        : "설정에 Claude API 키를 넣으면\n자유롭게 대화할 수 있어요\n\n키 없이도 “내일 치과”처럼 적으면\n할 일로 추가해요"),
    el("div", { className: "card row" }, button("🎙", () => listen(), "round ghost"),
      input("chat", { placeholder: "자비스에게 말하기" }, sendDraft), button("↑", sendDraft, "round")),
  ],
  code: () => (ui.picking ? folderView() : codeView()),
  settings: settingsView,
};

// ── 자비스 ──
function sendDraft() {
  const text = drafts.chat?.trim();
  if (!text || ui.busy) return;
  drafts.chat = "";
  conversing = false;
  handle(text);
}

// API 키가 없을 때: "오늘/내일/모레 ..." 만 알아듣고 할 일로 넣는다
function quickAdd(message) {
  const offset = message.startsWith("내일") ? 1 : message.startsWith("모레") ? 2 : 0;
  const title = message.replace(/^(오늘|내일|모레)\s*/, "").replace(/\s*(추가해\s*줘|추가|넣어\s*줘)\s*$/, "");
  if (!title) return "무엇을 추가할지 말해 주세요.";
  store.add(title, store.dayOf(new Date(Date.now() + offset * 86400000)));
  return `${["오늘", "내일", "모레"][offset]} 할 일에 ${title}, 추가했어요.`;
}

async function handle(message) {
  if (ui.busy) return;
  const prompt = brain.context(message, ui.chat, code);
  ui.chat.push({ user: true, text: message });
  ui.busy = true;
  character.mood = "thinking";
  if ($("panel").hidden) say(`“${message}”`, { seconds: 60 });
  render();
  let reply;
  try {
    if (brain.canAsk()) {
      const answer = await brain.ask(prompt);
      reply = (await apply(answer.actions ?? [])) ?? answer.reply;
    } else {
      reply = quickAdd(message);
    }
  } catch (error) {
    reply = String(error.message ?? error).replace(/^Error invoking remote method '[^']+': (Error: )?/, "");
  }
  ui.busy = false;
  character.mood = "idle";
  ui.chat.push({ user: false, text: reply });
  render();
  if ($("panel").hidden) say(reply, { speak: true }); else speakOut(reply);
}

// 말한 대로 하지 못한 일이 있으면 대답 대신 보여 줄 이유를 돌려준다
async function apply(actions) {
  let problem = null;
  if (actions.some((a) => a.type.endsWith("_task"))) store.remember();
  for (const a of actions) {
    if (a.type === "add_task") store.add(a.title, a.date, a.time);
    else if (a.type === "complete_task") { if (store.setDone(a.id, true)) happy(); }
    else if (a.type === "delete_task") store.remove(a.id);
    else if (a.type === "update_task") store.update(a.id, a);
    else if (a.type === "undo") store.undo();
    else if (a.type === "open_url" && /^https?:\/\//.test(a.url ?? "")) {
      if (native) native.openURL(a.url);
      else if (!window.open(a.url, "_blank", "noopener")) ui.chat.push({ user: false, text: a.url });
    } else if (a.type === "open_app" && native) problem = await native.openApp(a.name ?? "");
    else if (a.type === "claude_code" && canCode()) problem = await runCode(a.prompt ?? "");
    else if (a.type === "stop_code" && canCode()) native.stopCode();
  }
  return problem;
}

// ── 음성 ──
let recognition;
function typeInstead(hint) {
  open("chat");
  document.querySelector('[data-draft="chat"]')?.focus();
  say(hint, { seconds: 8 });
}
function listen(followUp = false) {
  // 윈도우 앱 안에서는 브라우저 음성인식이 동작하지 않아 윈도우 음성 입력을 쓴다
  if (native) return typeInstead("Win + H 를 누르고 말한 뒤 Enter를 눌러 주세요");
  const Recognition = window.SpeechRecognition ?? window.webkitSpeechRecognition;
  if (!Recognition) return typeInstead("키보드의 마이크 버튼을 눌러 말해 주세요");
  if (recognition) return recognition.stop();
  stopSpeaking();
  conversing = true;
  recognition = new Recognition();
  recognition.lang = "ko-KR";
  recognition.interimResults = true;
  let heard = "", failed = "";
  recognition.onresult = (e) => { heard = [...e.results].map((r) => r[0].transcript).join(""); say(heard, { seconds: 30 }); };
  recognition.onerror = (e) => (failed = e.error);
  recognition.onend = () => {
    recognition = null;
    character.mood = "idle";
    if (/^(그만|그만해|됐어|이제 ?됐어|끝|대화 ?끝|그만하자)[.!]?$/.test(heard.trim())) {
      conversing = false;
      say("네, 필요하면 또 불러 주세요.", { speak: true });
    } else if (heard) handle(heard);
    else {
      conversing = false;
      // 이어 말하기에서 아무 말이 없으면 조용히 끝낸다
      if (followUp) $("bubble").hidden = true;
      else if (failed && failed !== "no-speech" && failed !== "aborted") typeInstead("음성 인식을 쓸 수 없어요. 키보드의 마이크 버튼을 눌러 주세요");
      else say("잘 못 들었어요. 다시 눌러 주세요.");
    }
  };
  close();
  character.mood = "listening";
  say(followUp ? "이어서 말해 주세요…" : "듣고 있어요…", { seconds: 30 });
  try { recognition.start(); } catch { recognition.onend(); }
}

// ── 코딩 (윈도우 앱) ──
async function runCode(prompt) {
  const result = await native.runCode({ prompt, folder: settings.folder });
  if (result.problem) return result.problem;
  code.running = code.session = true;
  code.last = prompt;
  if (result.fresh) code.log = [];
  code.log.push({ kind: "user", text: prompt });
  render();
  return null;
}
native?.onCode((event) => {
  if (event.kind === "end") {
    code.running = false;
    if (!event.ok) code.session = false;
    happy();
    chime();
    if ($("panel").hidden) say(event.message, { speak: true });
  } else code.log.push(event);
  render();
});

function codeView() {
  const submit = async () => {
    const prompt = drafts.code?.trim();
    if (!prompt || code.running) return;
    ui.notice = (await runCode(prompt)) ?? "";
    if (!ui.notice) drafts.code = "";
    render();
  };
  return [
    el("div", { className: "card row" }, "📁", el("div", { className: "grow ellipsis" }, settings.folder || "폴더를 골라 주세요"),
      button("바꾸기", () => { ui.picking = true; ui.path = null; render(); })),
    code.log.length
      ? el("div", { className: "scroll" }, ...code.log.map((l) => el("div", { className: { user: "msg user", text: "msg bot", tool: "tool", error: "warn" }[l.kind] }, l.text)))
      : empty("맡길 일을 적어 주세요\n\n명령 실행은 하지 않고\n고른 폴더의 파일만 고쳐요"),
    el("div", { className: "row" }, code.running && el("span", { className: "dim" }, "작업 중…"),
      !code.running && code.log.length > 0 && button("새 대화", () => { native.resetCode(); code.log = []; code.session = false; render(); }),
      el("span", { className: "grow" }), button("터미널", async () => { ui.notice = (await native.terminal(settings.folder)) ?? ""; render(); })),
    ui.notice && el("div", { className: "warn" }, ui.notice),
    el("div", { className: "card row" }, input("code", { rows: 1, placeholder: code.session ? "이어서 시키기" : "맡길 일" }, submit),
      code.running ? button("■", () => native.stopCode(), "round") : button("↑", submit, "round")),
  ];
}

// 탐색기 창 없이 패널 안에서 작업 폴더를 고른다
function folderView() {
  const list = el("div", { className: "scroll" }, el("div", { className: "dim" }, "불러오는 중…"));
  const header = el("div", { className: "row" });
  const choose = el("button", { type: "button", className: "pill filled wide", disabled: true }, "이 폴더 선택");
  const pick = (path) => {
    saveSettings({ folder: path, recent: [settings.folder, ...settings.recent].filter((p, i, all) => p && p !== path && all.indexOf(p) === i).slice(0, 4) });
    ui.picking = false;
    ui.notice = "";
    render();
  };
  const row = (dir, icon) => el("div", { className: "card row" },
    button(`${icon} ${dir.name}`, () => show(dir.path), "grow ellipsis"), dir.allowed && button("선택", () => pick(dir.path)));
  async function show(path) {
    const info = await native.listDirs({ path, current: settings.folder, recent: settings.recent });
    ui.path = info.path;
    header.replaceChildren(button("‹", () => show(info.parent), "round ghost"),
      el("input", { type: "text", value: info.path, "aria-label": "폴더 경로", onchange: (e) => show(e.target.value) }),
      button("취소", () => { ui.picking = false; render(); }));
    list.replaceChildren(...info.recent.map((d) => row(d, "🕘")), ...info.dirs.map((d) => row(d, "📁")));
    if (info.error || (!info.dirs.length && !info.recent.length)) list.append(el("div", { className: "dim" }, info.error ?? "하위 폴더가 없어요"));
    choose.disabled = !info.allowed;
    choose.onclick = () => pick(info.path);
  }
  show(ui.path);
  return [header, list, choose];
}

// ── 설정 ──
function voicePicker() {
  const voices = [["ko-KR-SunHiNeural", "선희 (여성)"], ["ko-KR-InJoonNeural", "인준 (남성)"], ["ko-KR-HyunsuMultilingualNeural", "현수 (남성)"], ["system", "시스템 음성"]];
  const select = el("select", { onchange: (e) => { saveSettings({ voice: e.target.value }); speakOut("이 목소리로 말할게요."); } },
    ...voices.map(([value, name]) => el("option", { value }, name)));
  select.value = settings.voice;
  return el("div", {}, el("label", { className: "row" }, el("span", { className: "grow" }, "목소리"), select),
    el("div", { className: "dim" }, "edge-tts를 설치하면 뉴럴 음성을 쓰고, 대답 문장이 마이크로소프트로 전송돼요."));
}
function settingsView() {
  const fileInput = el("input", { type: "file", accept: "image/*", hidden: true, onchange: async (e) => { const problem = await setImage(e.target.files[0]); if (problem) say(problem); render(); } });
  const toggle = (text, checked, onchange) => el("label", { className: "row" }, el("span", { className: "grow" }, text), el("input", { type: "checkbox", checked, onchange: (e) => onchange(e.target.checked) }));
  const range = (min, max, value, onchange) => el("input", { type: "range", min, max, step: 0.01, value, oninput: (e) => onchange(Number(e.target.value)) });
  const startup = toggle("윈도우 시작 때 자동 실행", false, (on) => native.setStartup(on));
  native?.getStartup().then((on) => (startup.querySelector("input").checked = on));
  return [el("div", { className: "scroll" },
    native && el("div", { className: "card" },
      toggle("코드 기능 (개발자용)", settings.developer, (on) => { saveSettings({ developer: on }); if (!on) native.stopCode(); render(); }),
      el("div", { className: "dim" }, "끄면 코드 탭을 숨기고, 자비스도 코딩 작업을 하지 않아요.")),
    el("div", { className: "card" }, el("b", {}, "화면 크기"),
      el("div", { className: "dim" }, "창 위쪽 모서리의 화살표를 끌면 늘어나요."),
      button("기본 크기로", () => { saveSettings({ panelW: 380, panelH: 560 }); placePanel(); })),
    el("div", { className: "card" }, el("b", {}, "캐릭터"), fileInput,
      el("div", { className: "row" }, button("이미지로 바꾸기", () => fileInput.click(), "pill filled"), button("졸라맨으로", () => { resetImage(); render(); })),
      el("div", { className: "dim" }, "크기"), range(0.6, 2, settings.size, (v) => saveSettings({ size: v }))),
    el("div", { className: "card" }, el("b", {}, "돌아다니기"),
      el("div", { className: "row" }, ...["끄기", "바닥만", "화면 전체"].map((name, i) =>
        button(name, () => { saveSettings({ roam: i }); render(); }, "pill" + (settings.roam === i ? " filled" : "")))),
      settings.image && el("div", {}, el("div", { className: "dim" }, "다리 길이"), range(0, 0.35, settings.legs, (v) => saveSettings({ legs: v })))),
    el("div", { className: "card" }, toggle("음성으로 대답하기", settings.speak, (on) => saveSettings({ speak: on })),
      native && voicePicker(),
      !native && toggle("대화 모드 (이어서 듣기)", settings.conversation, (on) => saveSettings({ conversation: on })),
      native && startup),
    !native && el("div", { className: "card" }, el("b", {}, "Claude API 키 (선택)"),
      el("input", { type: "password", placeholder: "sk-ant-…", value: settings.apiKey, autocomplete: "off", onchange: (e) => { saveSettings({ apiKey: e.target.value.trim() }); say(e.target.value.trim() ? "키를 저장했어요." : "키를 지웠어요."); } }),
      el("div", { className: "dim" }, "이 기기의 브라우저에만 저장해요. 대화할 때 말한 내용과 할 일 목록이 Claude API로 전송되고, 사용한 만큼 요금이 나와요. 지우려면 칸을 비우세요.")),
    button("캐릭터 위치 초기화", resetPosition, "pill wide"),
    native && button("Ma Manager 종료", () => native.quit(), "pill wide"))];
}

// ── 시작 ──
$("close").onclick = close;
document.querySelector("[data-open]").onclick = () => open("today");
$("homeMic").onclick = () => listen();
addEventListener("keydown", (e) => { if (e.key === "Escape") close(); });
character.onTap = () => { conversing = false; return $("panel").hidden ? open() : close(); };
character.onMove = placeBubble;
character.paused = () => !$("panel").hidden || Boolean(recognition);
store.onChange(render);
start();
renderHome();

function remind() {
  const due = store.dueReminders();
  if (!due.length) return;
  chime();
  say("⏰ " + due.map((t) => t.title).join(", ") + " 할 시간이에요!", { speak: true, seconds: 60 });
}
let day = store.today();
setInterval(() => {
  renderHome();
  if (day !== store.today()) { day = store.today(); render(); }
  remind();
}, 20000);
document.addEventListener("visibilitychange", () => { if (!document.hidden) { renderHome(); remind(); } });
setTimeout(() => {
  const left = store.todayTasks().filter((t) => !t.done).length;
  if (left) say(`안녕하세요! 오늘 할 일이 ${left}개 있어요.`);
  remind();
}, 800);

if (native) {
  native.onCommand((command) => (command === "jarvis" ? listen() : command === "reset" ? resetPosition() : open("today")));
  // 캐릭터, 말풍선, 패널 위가 아닐 때는 클릭이 뒤의 창으로 지나가게 한다
  let over = false, pressed = false;
  const update = (e) => {
    const hit = pressed || Boolean(document.elementFromPoint(e.clientX, e.clientY)?.closest("#character, #panel"));
    if (hit !== over) native.setInteractive((over = hit));
  };
  addEventListener("mousemove", update);
  addEventListener("mousedown", () => (pressed = true), true);
  addEventListener("mouseup", (e) => { pressed = false; update(e); }, true);
} else if ("serviceWorker" in navigator && location.protocol === "https:") {
  navigator.serviceWorker.register("sw.js");
}
native?.ready();
