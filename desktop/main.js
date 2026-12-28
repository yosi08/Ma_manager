const { app, BrowserWindow, Menu, Tray, ipcMain, shell, screen, globalShortcut, nativeImage } = require("electron");
const { spawn } = require("node:child_process");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const claude = require("./claude");
const { tts } = require("./tts");

const smoke = process.argv.includes("--smoke");
let win, tray;

if (!smoke && !app.requestSingleInstanceLock()) app.quit();
app.on("second-instance", () => win?.showInactive());

// 화면 전체를 덮는 투명 창 하나에 캐릭터, 말풍선, 패널을 그린다. 평소에는 클릭이 뒤로 지나간다.
function createWindow() {
  const area = screen.getPrimaryDisplay().workArea;
  win = new BrowserWindow({
    ...area, frame: false, transparent: true, resizable: false, movable: false, hasShadow: false,
    skipTaskbar: true, alwaysOnTop: true, fullscreenable: false, show: false,
    webPreferences: { preload: path.join(__dirname, "preload.js"), contextIsolation: true, nodeIntegration: false, sandbox: true },
  });
  win.setIgnoreMouseEvents(true, { forward: true });
  win.webContents.on("will-navigate", (e) => e.preventDefault());
  win.webContents.setWindowOpenHandler(() => ({ action: "deny" }));
  win.loadFile(path.join(__dirname, "app", "index.html"));
  win.once("ready-to-show", () => win.showInactive());
}

const command = (name) => { win.show(); win.focus(); win.webContents.send("command", name); };

function createTray() {
  const icon = nativeImage.createFromPath(path.join(__dirname, "app", "icons", "icon-192.png")).resize({ width: 16, height: 16 });
  tray = new Tray(icon);
  tray.setToolTip("Ma Manager");
  tray.setContextMenu(Menu.buildFromTemplate([
    { label: "할 일 열기", click: () => command("today") },
    { label: "자비스 부르기 (Ctrl+Alt+Space)", click: () => command("jarvis") },
    { label: "캐릭터 보이기/숨기기", click: () => (win.isVisible() ? win.hide() : win.showInactive()) },
    { label: "위치 초기화", click: () => command("reset") },
    { type: "separator" },
    { label: "종료", click: () => app.quit() },
  ]));
  tray.on("click", () => command("today"));
}

function listDirs({ path: requested, current, recent }) {
  const home = os.homedir();
  const start = requested || (current && current !== home ? path.dirname(current) : home);
  const dir = path.resolve(start);
  const entry = (p, name) => ({ path: p, name, allowed: !claude.folderProblem(p) });
  const result = { path: dir, parent: path.dirname(dir), allowed: !claude.folderProblem(dir), dirs: [], error: null,
    recent: requested ? [] : (recent ?? []).filter((p) => fs.existsSync(p)).map((p) => entry(p, p)) };
  try {
    result.dirs = fs.readdirSync(dir, { withFileTypes: true })
      .filter((d) => d.isDirectory() && !d.name.startsWith(".") && !d.name.startsWith("$"))
      .sort((a, b) => a.name.localeCompare(b.name, "ko"))
      .map((d) => entry(path.join(dir, d.name), d.name));
  } catch {
    result.error = "이 폴더를 볼 수 없어요.";
  }
  return result;
}

// 말로 열 수 있는 앱은 정해진 것만
const apps = { notepad: "notepad.exe", calc: "calc.exe", mspaint: "mspaint.exe", explorer: "explorer.exe", chrome: "chrome", msedge: "msedge" };

const handlers = {
  ask: (request) => claude.ask(request, app.getPath("userData")),
  runCode: (request) => claude.runCode(request, (event) => win.webContents.send("code", event)),
  stopCode: claude.stopCode,
  tts,
  resetCode: claude.resetCode,
  terminal: claude.terminal,
  listDirs,
  openURL: (url) => { if (/^https?:\/\//.test(url)) shell.openExternal(url); },
  openApp: (name) => {
    if (!Object.hasOwn(apps, name)) return "그 앱은 열 수 없어요.";
    spawn("cmd.exe", ["/c", "start", "", apps[name]], { windowsHide: true });
    return null;
  },
  setInteractive: (on) => win.setIgnoreMouseEvents(!on, { forward: true }),
  getStartup: () => app.getLoginItemSettings().openAtLogin,
  setStartup: (on) => app.setLoginItemSettings({ openAtLogin: Boolean(on) }),
  quit: () => app.quit(),
  ready: () => { if (smoke) runSmoke(); },
};
for (const [name, fn] of Object.entries(handlers)) ipcMain.handle(name, (_, arg) => fn(arg));

// 자동 점검: 화면이 오류 없이 뜨고 기본 동작이 되는지 확인한 뒤 끝낸다
const errors = [];
async function runSmoke() {
  const result = await win.webContents.executeJavaScript(`(async () => {
    const wait = () => new Promise((r) => setTimeout(r, 500));
    const click = (text) => [...document.querySelectorAll("button")].find((b) => b.textContent.includes(text)).click();
    localStorage.clear();
    document.querySelector("[data-open]").click(); await wait();
    const input = document.querySelector('[data-draft="now"]');
    input.value = "점검용 할 일"; input.dispatchEvent(new Event("input"));
    click("+"); await wait();
    const added = document.querySelector("#content").textContent.includes("점검용 할 일");
    click("코드"); await wait(); click("바꾸기"); await wait();
    const browsing = Boolean(document.querySelector('[aria-label="폴더 경로"]')?.value);
    click("설정"); await wait();
    return { added, browsing, settings: document.querySelector("#content").textContent.includes("돌아다니기") };
  })()`);
  if (process.env.SMOKE_SHOT) fs.writeFileSync(process.env.SMOKE_SHOT, (await win.webContents.capturePage()).toPNG());
  console.log(JSON.stringify({ ...result, errors }));
  app.exit(result.added && result.browsing && result.settings && errors.length === 0 ? 0 : 1);
}

app.whenReady().then(() => {
  Menu.setApplicationMenu(null);
  createWindow();
  if (smoke) {
    win.webContents.on("console-message", (e) => { if (e.level === "error") errors.push(e.message); });
    setTimeout(() => { console.log("smoke timeout", errors); app.exit(1); }, 30000);
  } else {
    createTray();
    globalShortcut.register("Control+Alt+Space", () => command("jarvis"));
  }
});
app.on("will-quit", () => { claude.stopCode(); globalShortcut.unregisterAll(); });
app.on("window-all-closed", () => app.quit());
