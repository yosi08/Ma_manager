// 태블릿과 같은 화면(web/)을 윈도우 앱 안으로 복사한다
const fs = require("node:fs");
const path = require("node:path");
const web = path.join(__dirname, "../../web");
const app = path.join(__dirname, "../app");
fs.rmSync(app, { recursive: true, force: true });
fs.cpSync(web, app, { recursive: true, filter: (from) => !/(node_modules|vendor|package.*\.json|serve\.js|sdk-entry\.js|sw\.js)$/.test(from) });
