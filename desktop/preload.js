const { contextBridge, ipcRenderer } = require("electron");
const call = (name) => (arg) => ipcRenderer.invoke(name, arg);
const names = ["ask", "runCode", "stopCode", "resetCode", "terminal", "listDirs", "openURL", "openApp",
  "setInteractive", "getStartup", "setStartup", "quit", "ready", "tts"];
contextBridge.exposeInMainWorld("native", {
  ...Object.fromEntries(names.map((n) => [n, call(n)])),
  onCode: (fn) => ipcRenderer.on("code", (_, event) => fn(event)),
  onCommand: (fn) => ipcRenderer.on("command", (_, command) => fn(command)),
});
