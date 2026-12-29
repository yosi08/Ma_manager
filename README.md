# Ma Manager — 화면에 사는 졸라맨 비서

화면 위를 돌아다니는 졸라맨이 오늘 할 일을 챙겨 주고, 말을 알아듣고, (컴퓨터에서는) Claude Code로 코딩까지 해 줍니다.
이미지를 넣으면 원하는 캐릭터로 바꿀 수 있어요.

![졸라맨 자세](docs/stickman.png)

<img src="docs/panel.png" width="320" alt="할 일 패널">

## 내 기기에 설치하기

| 기기 | 설치 방법 |
| --- | --- |
| 🪟 윈도우 10·11 | [설치 파일 받기](https://github.com/yosi08/Ma_manager/releases/latest) → [자세히](#-윈도우) |
| 📱 아이패드 | https://yosi08.github.io/Ma_manager/ → [자세히](#-아이패드) |
| 📱 갤럭시탭·안드로이드 | https://yosi08.github.io/Ma_manager/ → [자세히](#-갤럭시탭) |
| 🍎 맥 | 소스에서 빌드 → [자세히](#-맥) |

### 기기마다 되는 것

| 기능 | 맥 | 윈도우 | 태블릿 |
| --- | :-: | :-: | :-: |
| 할 일·예정·알림 | ✅ | ✅ | ✅ (앱이 켜져 있을 때) |
| 캐릭터 바꾸기·걷기 | ✅ | ✅ | ✅ |
| 다른 앱 위에 캐릭터 띄우기 | ✅ | ✅ | ❌ 앱 안에서만 |
| 자비스 대화 | ✅ Claude Code 로그인 | ✅ Claude Code 로그인 | 🔑 Claude API 키 (선택) |
| 음성 명령 | ✅ ⌥ Space | ⌨️ Win + H 음성 입력 | 🎙 버튼 또는 키보드 마이크 |
| 음성 대답 | ✅ 뉴럴 음성 | ✅ 뉴럴 음성 | ✅ 기기 음성 |
| 대화 모드 (이어 말하기) | ✅ | ❌ | ✅ (기기가 지원할 때) |
| Claude Code 코딩 | ✅ | ✅ | ❌ |

기기끼리 할 일이 **동기화되지는 않습니다.** 각 기기에 따로 저장돼요.

---

## 🪟 윈도우

### 1. 설치
1. [최신 릴리스](https://github.com/yosi08/Ma_manager/releases/latest)에서 `MaManager-Setup.exe`를 내려받습니다.
2. 실행합니다. "Windows의 PC 보호" 창이 뜨면 **추가 정보 → 실행**을 누르세요. 개인이 만든 앱이라 코드 서명이 없어서 나오는 안내입니다. 이 저장소에서 직접 받은 파일일 때만 진행하세요.
3. 설치가 끝나면 화면 오른쪽 아래에 졸라맨이 나타납니다.

### 2. 자비스와 코딩 기능 켜기 (선택)
AI 기능은 Claude Code를 사용합니다. Claude를 쓸 수 있는 계정이 필요하고 사용량은 그 계정에서 나갑니다.

1. **PowerShell**을 열고 붙여 넣기:
   ```powershell
   irm https://claude.ai/install.ps1 | iex
   ```
2. 새 PowerShell 창에서 `claude`를 실행해 로그인합니다. 로그인 후에는 창을 닫아도 됩니다.
3. Ma Manager를 종료했다가 다시 켭니다.

### 3. 사용법
- **클릭:** 할 일 열기 / **끌기:** 옮기기
- **Ctrl + Alt + Space:** 자비스 부르기. 입력칸이 열리면 **Win + H**를 눌러 말하고 Enter
- **코드 탭:** 프로젝트 폴더를 고르고 맡길 일 적기. 코딩을 하지 않는다면 **설정 → 코드 기능 (개발자용)**을 끄세요.
- **작업 표시줄 오른쪽 아이콘:** 숨기기, 위치 초기화, 종료
- 캐릭터와 패널은 주 모니터에만 표시됩니다.

---

## 📱 아이패드

1. **Safari**로 https://yosi08.github.io/Ma_manager/ 를 엽니다.
2. **공유 버튼(⬆️) → 홈 화면에 추가 → 추가**를 누릅니다.
3. 홈 화면의 **Ma Manager** 아이콘으로 실행합니다.

> 홈 화면 앱과 Safari는 저장 공간이 따로라서, 처음부터 홈 화면 앱에서 쓰세요.
> 🎙 버튼이 동작하지 않으면 키보드의 **마이크 버튼**(받아쓰기)을 사용하세요.

## 📱 갤럭시탭

1. **Chrome**으로 https://yosi08.github.io/Ma_manager/ 를 엽니다.
2. 오른쪽 위 **⋮ → 홈 화면에 추가**(또는 **앱 설치**)를 누릅니다.
   - 삼성 인터넷: 아래쪽 **≡ → 현재 페이지 추가 → 홈 화면**
3. 홈 화면 아이콘으로 실행합니다. 🎙 버튼을 처음 누르면 마이크를 **허용**해 주세요.

### 태블릿에서 AI 대화 쓰기 (선택, 유료)
API 키가 없어도 할 일 관리는 모두 됩니다. 이때 자비스는 "내일 치과"처럼 **오늘·내일·모레 + 할 일**만 알아듣습니다.

1. [Claude Console](https://platform.claude.com/)에 가입하고 **API Keys**에서 키를 만듭니다. 결제 수단이 필요하며 쓴 만큼 요금이 나옵니다.
2. 앱의 **설정 → Claude API 키**에 붙여 넣습니다.

⚠️ 키는 그 기기의 브라우저 저장 공간에 저장됩니다. **본인 기기에서만** 넣고, 이 앱 전용 키를 따로 만들어 Console에서 **사용 한도**를 걸어 두세요. 직접 포크해서 호스팅한다면, 같은 `github.io` 주소의 다른 페이지도 저장 공간을 읽을 수 있다는 점에 주의하세요.

---

## 🍎 맥

필요한 것: macOS 14 이상, [Xcode](https://apps.apple.com/app/xcode/id497799835), (AI 기능) Claude Code

```bash
# Claude Code 설치와 로그인 (AI 기능을 쓸 때)
curl -fsSL https://claude.ai/install.sh | bash
claude

# 앱 설치
git clone https://github.com/yosi08/Ma_manager.git
cd Ma_manager/mac
./build.sh install
```

`~/Applications/MaManager.app`에 설치되고 바로 실행됩니다. 사용법은 [맥 설명서](mac/README.md)를 봐 주세요.

---

## 🗣 자연스러운 목소리 (맥·윈도우, 선택)

마이크로소프트 뉴럴 음성(선희·인준·현수)은 [edge-tts](https://github.com/rany2/edge-tts)를 설치하면 쓸 수 있습니다. 없으면 기기의 기본 음성으로 말합니다.

**맥** (Python 3 필요)
```bash
V="$HOME/Library/Application Support/MaManager/tts-venv"
python3 -m venv "$V" && "$V/bin/pip" install edge-tts
```
**윈도우** ([Python](https://www.python.org/downloads/) 설치 후 PowerShell)
```powershell
py -m pip install edge-tts
```
갑자기 기본 음성으로 바뀌면 업데이트하세요: 위 명령의 `install`을 `install -U`로.

> edge-tts는 Edge 브라우저의 읽어주기 서비스를 비공식으로 사용합니다. 언제든 막힐 수 있고, 대답 문장이 마이크로소프트로 전송됩니다. 원치 않으면 설정에서 **시스템 음성**을 고르세요.

**대화 모드:** 음성으로 부르면 대답한 뒤 자동으로 다시 듣습니다. "그만"이라고 하거나 말이 없으면 끝납니다.

## 개인정보
- 할 일과 캐릭터 이미지는 **내 기기에만** 저장됩니다.
- AI 대화를 쓰면 말한 내용과 할 일 목록이 Claude로 전송됩니다.
- 코딩 기능은 고른 폴더에서 **파일 읽기·검색·수정만** 합니다. 명령은 실행하지 않아요. 수정은 되돌리기 기능이 없으니 git으로 관리하는 폴더를 권합니다.

## 문제 해결
| 증상 | 해결 |
| --- | --- |
| 캐릭터가 안 보임 | 맥: 앱을 다시 실행 / 윈도우: 트레이 아이콘 → 보이기, 위치 초기화 |
| "Claude Code를 찾지 못했어요" | 위의 설치 명령 실행 후 `claude`로 로그인, 앱 재시작 |
| 알림이 안 옴 (태블릿) | 웹 앱은 화면에 켜져 있을 때만 알려 줍니다 |
| 태블릿 화면이 예전 버전 | 앱을 완전히 닫았다가 인터넷에 연결한 채 다시 열기 |

## 개발
| 폴더 | 내용 |
| --- | --- |
| `mac/` | 맥 앱 (Swift) |
| `desktop/` | 윈도우 앱 (Electron). 화면은 `web/`을 그대로 사용 |
| `web/` | 태블릿 웹 앱 |

```bash
cd web && npm ci && npm start        # http://localhost:8080
cd desktop && npm ci && npm start    # 데스크탑 앱 실행
```
`main`에 올리면 웹 앱이 배포되고, `v1.0.1` 같은 태그를 올리면 윈도우 설치 파일이 릴리스에 올라갑니다.
