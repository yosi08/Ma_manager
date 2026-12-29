// 자연어 명령 해석. 윈도우 앱은 로그인된 Claude Code를, 태블릿(웹)은 사용자의 API 키를 쓴다.
import * as store from "./store.js";

const native = window.native;
export const canAsk = () => Boolean(native) || Boolean(store.settings.apiKey);

const canCode = () => Boolean(native) && store.settings.developer;
const actionTypes = () => ["add_task", "complete_task", "delete_task", "update_task", "undo", "open_url",
  ...(native ? ["open_app"] : []), ...(canCode() ? ["claude_code", "stop_code"] : [])];
const str = { type: "string" };
export const schema = () => ({
  type: "object", additionalProperties: false, required: ["reply", "actions"],
  properties: {
    reply: str,
    actions: { type: "array", items: { type: "object", additionalProperties: false, required: ["type"],
      properties: { type: { type: "string", enum: actionTypes() }, id: str, title: str, date: str, time: str, name: str, url: str, prompt: str } } },
  },
});

const system = () => `너는 사용자의 개인 비서 '자비스'다. 한국어로 짧고 친근하게 존댓말로 답한다. reply는 소리 내어 읽히므로 한두 문장, 기호와 마크다운 없이 쓴다.
친구와 이야기하듯 자연스럽게 이어서 말한다. 잡담과 질문에도 아는 만큼 답하고, 필요하면 짧게 되묻는다. 목록처럼 읽지 않는다.
사용자의 말을 actions로 바꾼다. 음성인식 결과라 오타가 있을 수 있다.
- add_task: title, date(yyyy-MM-dd), time(HH:mm, 말했을 때만). 날짜를 말하지 않으면 오늘.
- complete_task / delete_task: id
- update_task: id와 바꿀 title, date, time
- undo: 방금 바꾼 할 일 되돌리기
- open_url: url (https 주소)
${native ? "- open_app: name (notepad, calc, mspaint, explorer, chrome, msedge 중 하나)" : "이 기기에서는 앱 실행을 할 수 없다."}
${canCode() ? `- claude_code: prompt. 코드를 짜거나 고치는 개발 작업을 맡길 때만. 요청을 빠짐없이 옮긴다. 코드 작업 세션이 있으면 이어지는 말도 claude_code다.
- stop_code: 진행 중인 코딩 작업 멈추기` : "코딩 작업은 할 수 없다."}
단순 질문이나 대화면 actions는 빈 배열. 어느 할 일인지 애매하면 동작하지 말고 되묻는다. 할 수 없는 일은 했다고 말하지 않는다.`;

export function context(message, chat, code) {
  const open = [...store.todayTasks(), ...store.upcomingTasks()]
    .map((t) => `- id=${t.id} ${t.day} ${t.time ?? ""} ${t.title}${t.done ? " [완료]" : ""}`).join("\n");
  const history = chat.slice(-12).map((c) => (c.user ? "사용자: " : "자비스: ") + c.text).join("\n");
  const now = new Date();
  return `지금: ${store.today()} (${now.toLocaleDateString("ko-KR", { weekday: "long" })}) ${store.timeOf(now)}
할 일 목록:
${open || "(없음)"}
최근 대화:
${history || "(없음)"}
${canCode() ? `코드 작업 세션: ${code.session ? "있음 (마지막 요청: " + code.last + ")" : "없음"}${code.running ? " 진행 중" : ""}\n` : ""}이번 말: ${message}`;
}

export async function ask(prompt) {
  if (native) return native.ask({ prompt, system: system(), schema: schema() });
  // API 키를 넣은 경우에만 SDK를 불러온다
  const { default: Anthropic } = await import("./vendor/anthropic.js");
  const client = new Anthropic({ apiKey: store.settings.apiKey, dangerouslyAllowBrowser: true });
  let response;
  try {
    response = await client.messages.create({
      model: "claude-haiku-5-5",
      max_tokens: 4096,
      system: system(),
      output_config: { effort: "low", format: { type: "json_schema", schema: schema() } },
      messages: [{ role: "user", content: prompt }],
    });
  } catch (error) {
    if (error instanceof Anthropic.AuthenticationError) throw new Error("API 키가 맞지 않아요. 설정에서 다시 확인해 주세요.");
    if (error instanceof Anthropic.RateLimitError) throw new Error("요청이 너무 많아요. 잠시 뒤에 다시 말해 주세요.");
    if (error instanceof Anthropic.APIConnectionError) throw new Error("인터넷 연결을 확인해 주세요.");
    if (error instanceof Anthropic.APIError) throw new Error(`Claude 요청이 실패했어요 (${error.status}).`);
    throw error;
  }
  if (response.stop_reason === "refusal") throw new Error("그 요청은 도와드릴 수 없어요.");
  if (response.stop_reason === "max_tokens") throw new Error("대답이 너무 길어 끊겼어요. 나눠서 말해 주세요.");
  return JSON.parse(response.content.find((block) => block.type === "text").text);
}
