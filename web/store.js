// 할 일과 설정. 모두 이 기기의 localStorage에만 저장한다.
const read = (key, fallback) => { try { return JSON.parse(localStorage.getItem(key)) ?? fallback; } catch { return fallback; } };
export const settings = {
  speak: true, voice: "ko-KR-SunHiNeural", conversation: true, size: 1, panelW: 380, panelH: 560,roam: 0, legs: 0.13, developer: true, apiKey: "", folder: "", recent: [], pos: null, image: "",
  ...read("settings", {}),
};
export let tasks = read("tasks", []);
let undoSnapshot = null;
const listeners = [];
export const onChange = (fn) => listeners.push(fn);
export const changed = () => listeners.forEach((fn) => fn());

export function saveSettings(patch) {
  Object.assign(settings, patch);
  localStorage.setItem("settings", JSON.stringify(settings));
}
function saveTasks() { localStorage.setItem("tasks", JSON.stringify(tasks)); changed(); }

const pad = (n) => String(n).padStart(2, "0");
export const dayOf = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
export const timeOf = (d) => `${pad(d.getHours())}:${pad(d.getMinutes())}`;
export const today = () => dayOf(new Date());
export const label = (day) => new Date(day + "T00:00").toLocaleDateString("ko-KR", { month: "long", day: "numeric", weekday: "short" });
const validDay = (d) => /^\d{4}-\d{2}-\d{2}$/.test(d ?? "") && !Number.isNaN(Date.parse(d));
const validTime = (t) => /^\d{2}:\d{2}$/.test(t ?? "");
const order = (t) => `${t.done ? 1 : 0} ${t.day} ${t.time ?? "99"}`;
const isPast = (t) => Boolean(t.time) && `${t.day} ${t.time}` < `${today()} ${timeOf(new Date())}`;

export const todayTasks = () => tasks.filter((t) => (t.done ? t.doneDay === today() : t.day <= today())).sort((a, b) => order(a).localeCompare(order(b)));
export const upcomingTasks = () => tasks.filter((t) => !t.done && t.day > today()).sort((a, b) => order(a).localeCompare(order(b)));

export function add(title, day, time) {
  title = (title ?? "").trim();
  if (!title) return;
  const task = { id: Math.random().toString(36).slice(2, 10), title, day: validDay(day) ? day : today(), time: validTime(time) ? time : null, done: false };
  task.reminded = isPast(task);
  tasks.push(task);
  saveTasks();
}
export function setDone(id, done) {
  const task = tasks.find((t) => t.id === id);
  if (!task) return false;
  Object.assign(task, { done, doneDay: done ? today() : null });
  saveTasks();
  return true;
}
export function remove(id) { tasks = tasks.filter((t) => t.id !== id); saveTasks(); }
export function update(id, { title, date, time }) {
  const task = tasks.find((t) => t.id === id);
  if (!task) return;
  if (title) task.title = title;
  if (validDay(date)) task.day = date;
  if (validTime(time)) task.time = time;
  task.reminded = isPast(task);
  saveTasks();
}
export function remember() { undoSnapshot = structuredClone(tasks); }
export function undo() {
  if (!undoSnapshot) return;
  tasks = undoSnapshot;
  undoSnapshot = null;
  saveTasks();
}
export function dueReminders() {
  const now = `${today()} ${timeOf(new Date())}`;
  const due = tasks.filter((t) => !t.done && !t.reminded && t.time && `${t.day} ${t.time}` <= now);
  due.forEach((t) => (t.reminded = true));
  if (due.length) saveTasks();
  return due;
}
