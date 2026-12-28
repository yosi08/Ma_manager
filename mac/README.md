# Ma Manager — 맥 앱

[전체 설명서로 돌아가기](../README.md)

## 설치
    ./build.sh install
`~/Applications/MaManager.app`에 설치하고 실행합니다. 필요한 것: macOS 14 이상, Xcode, Claude Code(로그인 상태).

## 사용법
| 동작 | 방법 |
| --- | --- |
| 옮기기 | 캐릭터를 끌기 |
| 할 일 보기·추가 | 캐릭터 클릭 (오늘 / 예정) |
| 음성 명령 | ⌥ Space (말을 멈추면 자동 실행, 다시 누르면 바로 실행) |
| 대화 모드 | 대답 뒤 자동으로 다시 들음. "그만"이라고 하면 끝 |
| 글로 명령 | 자비스 탭 |
| 돌아다니기 | 설정 탭에서 끄기 / 바닥만 / 화면 전체. 마우스를 올리면 멈춤 |
| 캐릭터 바꾸기 | 이미지 파일을 캐릭터에 끌어다 놓기, 또는 설정 탭 |
| Claude Code (앱 안에서) | 코드 탭에 적기, 또는 "○○ 만들어 줘"라고 말하기 |
| Claude Code (터미널) | 코드 탭의 터미널 버튼, 우클릭 메뉴 |
| 메뉴 | 캐릭터 우클릭 또는 메뉴 막대의 사람 아이콘 |
| 숨긴 캐릭터 꺼내기 | Spotlight(⌘ Space)에서 MaManager 다시 실행, 또는 ⌥ Space |

시간을 정한 할 일은 그 시각에 말풍선과 소리로 알려 줍니다. 못 끝낸 일은 다음 날 "밀림"으로 남습니다.

## 앱 안 코딩
고른 프로젝트 폴더에서 파일 읽기·검색·수정만 합니다. 명령 실행 도구는 주지 않습니다. 홈, 바탕화면, 문서, 다운로드 폴더 자체는 고를 수 없습니다. 수정한 내용을 되돌리는 기능은 없으니 git으로 관리하는 폴더를 권합니다.

## 데이터
- 할 일과 캐릭터 이미지: `~/Library/Application Support/MaManager/`
- 자비스 명령은 `claude -p`(haiku)로 해석하며, 말한 내용과 할 일 목록이 Claude에 전달됩니다. 이때 Claude의 도구는 모두 꺼져 있습니다.
- 음성 인식은 기기 지원 시 맥 안에서 처리합니다.

## 소스
`Sources/` — `main.swift`(창·알림·단축키), `CharacterView.swift`(졸라맨), `PanelView.swift`(패널), `Store.swift`(저장), `Brain.swift`(Claude), `CodeRunner.swift`(앱 안 코딩), `Voice.swift`(음성)
