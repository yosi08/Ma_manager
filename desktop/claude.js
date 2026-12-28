// 로그인된 Claude Code를 실행한다. API 키는 쓰지 않는다.
const { spawn } = require("node:child_process");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const home = os.homedir();
const windows = process.platform === "win32";

function claudePath() {
  const name = windows ? "claude.exe" : "claude";
  const dirs = [path.join(home, ".local", "bin"), ...(process.env.PATH ?? "").split(path.delimiter)];
  return dirs.map((d) => path.join(d, name)).find((p) => fs.existsSync(p));
}
const missing = "Claude Code를 찾지 못했어요. 설치한 뒤 터미널에서 claude를 실행해 로그인해 주세요.";

function launch(args, cwd, prompt) {
  const env = { ...process.env };
  delete env.CLAUDECODE;
  const child = spawn(claudePath(), args, { cwd, env, windowsHide: true, stdio: ["pipe", "pipe", "ignore"] });
  child.stdin.on("error", () => {});
  child.stdin.end(prompt);
  child.stdout.setEncoding("utf8");
  return child;
}

// 자연어 명령 해석: 도구를 모두 끈 상태로 부른다
function ask({ prompt, system, schema }, cwd) {
  if (!claudePath()) return Promise.reject(new Error(missing));
  return new Promise((resolve, reject) => {
    const child = launch(["-p", "--model", "haiku", "--tools", "", "--strict-mcp-config", "--setting-sources", "",
      "--disable-slash-commands", "--no-session-persistence", "--output-format", "json",
      "--system-prompt", system, "--json-schema", JSON.stringify(schema)], cwd, prompt);
    let out = "";
    const timer = setTimeout(() => child.kill(), 60000);
    child.stdout.on("data", (d) => (out += d));
    child.on("error", reject);
    child.on("close", () => {
      clearTimeout(timer);
      try {
        const result = JSON.parse(out);
        if (!result.is_error && result.structured_output) return resolve(result.structured_output);
        reject(new Error(result.result || "Claude가 요청을 처리하지 못했어요."));
      } catch {
        reject(new Error("Claude 응답을 받지 못했어요. 인터넷 연결과 claude 로그인을 확인해 주세요."));
      }
    });
  });
}

// 작업 범위가 너무 넓은 폴더면 이유를 돌려준다
function folderProblem(folder) {
  let real;
  try {
    real = fs.realpathSync(folder);
    if (!folder || !fs.statSync(real).isDirectory()) throw new Error();
  } catch {
    return "작업 폴더를 골라 주세요.";
  }
  const norm = (p) => (windows ? p.toLowerCase() : p);
  const target = norm(real);
  const broad = ["", "Desktop", "Documents", "Downloads", "Library", "AppData", "OneDrive",
    "OneDrive/Desktop", "OneDrive/Documents"].map((d) => norm(path.join(home, d)));
  const isRoot = path.parse(real).root === real;
  const containsHome = norm(home).startsWith(target + path.sep);
  return broad.includes(target) || isRoot || containsHome ? "이 폴더는 범위가 너무 넓어요. 프로젝트 폴더를 골라 주세요." : null;
}

let running = null, session = null, sessionFolder = null;

// 파일 읽기·검색·수정만 허용한다. 명령 실행 도구는 주지 않는다.
function runCode({ prompt, folder }, send) {
  if (!prompt?.trim()) return { problem: "맡길 일을 알려 주세요." };
  if (running) return { problem: "지금 다른 코딩 작업을 하고 있어요. 끝나거나 멈춘 뒤에 다시 말해 주세요." };
  const problem = folderProblem(folder) ?? (claudePath() ? null : missing);
  if (problem) return { problem };
  const fresh = folder !== sessionFolder;
  if (fresh) session = null;
  const args = ["-p", "--output-format", "stream-json", "--verbose", "--tools", "Read,Glob,Grep,Edit,Write",
    "--permission-mode", "acceptEdits", "--setting-sources", "", "--strict-mcp-config", "--disable-slash-commands",
    "--append-system-prompt", "한국어로 짧게 답한다. 명령은 실행할 수 없으니 설치, 빌드, 테스트가 필요하면 사용자가 직접 할 명령을 알려 준다. 작업 폴더에 CLAUDE.md가 있으면 먼저 읽고 따른다. 마지막에는 바꾼 파일을 알려 준다."];
  if (session) args.push("--resume", session);

  const child = launch(args, folder, prompt);
  running = child;
  sessionFolder = folder;
  let buffer = "", result = null;
  child.stdout.on("data", (chunk) => {
    buffer += chunk;
    const lines = buffer.split("\n");
    buffer = lines.pop();
    for (const line of lines) {
      let event;
      try { event = JSON.parse(line); } catch { continue; }
      if (event.session_id && !child.stopped) session = event.session_id;
      if (event.type === "result") result = event;
      if (event.type !== "assistant") continue;
      for (const block of event.message?.content ?? []) {
        if (block.type === "text" && block.text) send({ kind: "text", text: block.text });
        if (block.type === "tool_use") {
          let target = block.input?.file_path ?? block.input?.pattern ?? "";
          if (target.startsWith(folder + path.sep)) target = target.slice(folder.length + 1);
          const verb = { Read: "읽기", Edit: "수정", Write: "작성", Glob: "찾기", Grep: "검색" }[block.name] ?? block.name;
          send({ kind: "tool", text: `${verb}  ${target}` });
        }
      }
    }
  });
  let ended = false;
  const end = () => {
    if (ended) return;
    ended = true;
    running = null;
    if (child.stopped) {
      send({ kind: "error", text: "멈췄어요. 그때까지 수정한 파일은 그대로 남아 있어요." });
      return send({ kind: "end", ok: true, message: "작업을 멈췄어요." });
    }
    const ok = Boolean(result) && !result.is_error;
    if (!ok) send({ kind: "error", text: result?.result || "Claude Code가 중간에 끝났어요. 인터넷과 로그인을 확인해 주세요." });
    const denied = result?.permission_denials?.length ?? 0;
    if (denied) send({ kind: "error", text: `허용 범위를 벗어난 시도 ${denied}건은 막았어요.` });
    send({ kind: "end", ok, message: ok ? "코딩 작업이 끝났어요. 코드 탭에서 확인해 주세요." : "코딩 작업을 마치지 못했어요." });
  };
  child.on("close", end);
  child.on("error", end);
  return { problem: null, fresh };
}
function stopCode() {
  if (running) { running.stopped = true; running.kill(); }
}
function resetCode() {
  if (!running) session = null;
}

// 터미널에서 대화형 Claude Code를 연다 (윈도우 전용)
function terminal(folder) {
  const claude = claudePath();
  if (!claude) return missing;
  const cwd = fs.existsSync(folder) ? folder : home;
  // 폴더 이름이 명령으로 해석되지 않도록 경로는 cwd로만 넘긴다
  spawn("cmd.exe", ["/c", "start", "Claude Code", claude, "--permission-mode", "default"], { cwd, windowsHide: true });
  return null;
}

module.exports = { ask, runCode, stopCode, resetCode, terminal, folderProblem };
