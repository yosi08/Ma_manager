// 마이크로소프트 뉴럴 음성. 따로 설치한 edge-tts를 불러 쓰고, 없으면 null을 돌려줘 시스템 음성을 쓰게 한다.
const { execFile } = require("node:child_process");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

const commands = process.platform === "win32"
  ? [["py", ["-m", "edge_tts"]], ["python", ["-m", "edge_tts"]]]
  : [[path.join(os.homedir(), "Library/Application Support/MaManager/tts-venv/bin/edge-tts"), []], ["edge-tts", []]];

function run(command, args) {
  return new Promise((resolve) => execFile(command, args, { timeout: 12000, windowsHide: true }, (error) => resolve(!error)));
}

async function tts({ text, voice }) {
  if (!/^[A-Za-z-]+Neural$/.test(voice ?? "") || !text) return null;
  const file = path.join(os.tmpdir(), `mamanager-${process.pid}-${Date.now()}.mp3`);
  try {
    for (const [command, prefix] of commands) {
      // 글은 --text= 형태로 넘겨 옵션으로 해석되지 않게 한다
      if (await run(command, [...prefix, "--voice", voice, `--text=${text}`, "--write-media", file])) return fs.readFileSync(file);
    }
    return null;
  } finally {
    fs.rmSync(file, { force: true });
  }
}

module.exports = { tts };
