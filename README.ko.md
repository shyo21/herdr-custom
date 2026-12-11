[English](README.md) | **한국어**

# herdr-custom

macOS와 Windows용 [Herdr](https://herdr.dev) 데스크톱 앱 커스텀 설정 묶음입니다.

긴 설치 문서를 직접 읽고 훅, 모드, 레이아웃을 하나씩 설정하는 대신, [Releases](https://github.com/shyo21/herdr-custom/releases/latest)에서 OS에 맞는 zip 파일을 내려받아 압축을 푼 뒤 코딩 에이전트(Claude Code, OpenCode 등)에게 폴더째 넘기면 됩니다. 모든 구성은 완성된 상태로 들어 있고, OS마다 설치 스크립트 하나(macOS `install.sh`, Windows `install.ps1`)가 처음 설치와 이전 설치의 업데이트를 모두 맡습니다. 에이전트는 스크립트를 실행하고, 스크립트가 멈춘 곳을 사용자와 정리하고, 결과를 함께 확인합니다. 묶음 안의 문서는 에이전트가 읽도록 영어로 작성되어 있습니다.

## 빠른 시작

1. [최신 릴리즈](https://github.com/shyo21/herdr-custom/releases/latest)에서 OS에 맞는 묶음을 내려받습니다.
   - macOS: `herdr-app-handoff-macos.zip`
   - Windows: `herdr-app-handoff-windows.zip`
2. 편한 위치에 압축을 풉니다.
3. 압축을 푼 폴더를 코딩 에이전트에게 넘깁니다.
   - 처음 설치: *"이 폴더의 `HANDOFF.md`를 보고 Herdr를 설정해 줘."*
   - 이전 묶음에서 업데이트: *"이 폴더의 `HANDOFF.md`에 있는 'Updating an earlier install' 절차대로 업데이트해 줘."*

2026-12-10 보다 새 묶음으로 설치했다면, 그다음 업데이트부터는 내려받을 필요가 없습니다. 에이전트에게 *"herdr-custom 업데이트해 줘."* 라고 하면 `herdr-custom-update` 스킬이 최신 릴리즈를 확인하고, 설치된 것과 다를 때만 설치합니다.

에이전트는 색상 테마와, Windows에서는 Claude Code 이미지 Ctrl+V 붙여넣기를 더할지만 묻습니다. 나머지는 설치 스크립트가 설치하며, 되돌리기 어려운 작업 앞에서는 멈춰 확인을 받고, 바꾸는 파일은 모두 먼저 백업합니다.

## 포함된 구성

| 기능 | macOS | Windows |
|---|---|---|
| **재부팅 뒤 대화 자동 재개** | 재부팅·로그아웃·코어 비정상 종료 뒤 직접 연 터미널의 Claude Code, OpenCode, Antigravity CLI(`agy`) 대화를 세션 ID로 다시 엽니다(Python + zsh·bash·fish 훅 + OpenCode TUI 플러그인 + agy 훅). 직접 끝낸 세션(종료 코드 0)은 다시 열지 않습니다. agy 는 시스템이 끝낼 때도 0 으로 끝나므로, 끝나고 10초 뒤에 기록을 지웁니다. 자기 탭이 있는 `hc run` 자식도 부모가 먼저 닫혔더라도 같은 방식으로 다시 엽니다. Codex 대화는 다시 열지 않습니다. Codex 의 공유 백그라운드 서버가 다른 터미널의 환경으로 훅을 돌리기 때문입니다. | Claude Code, OpenCode, Antigravity CLI(`agy`) 대화를 세션 ID로 다시 엽니다(PowerShell 7 프로필 훅, 설치 때 컴파일한 C# 기록 프로그램과 OpenCode TUI 플러그인, agy 훅, 빠른 시작 대응). 자기 탭이 있는 `hc run` 자식도 같은 방식으로 다시 엽니다. macOS 와 마찬가지로 Codex 대화는 다시 열지 않습니다. |
| **OS 기본 알림 연동** | 창 안 토스트 대신 macOS 알림 센터로 알림을 보냅니다(설치 때 컴파일하는 작은 Swift 앱 `Herdr Notifier`). Herdr가 맨 앞이면 소리만 내고, 다른 앱을 보다가 Herdr로 돌아오면 쌓인 에이전트 배너를 한 번에 지우며, 배너를 누르면 그 에이전트 탭으로 이동합니다. | 창 안 토스트 대신 Windows 알림을 씁니다. 설치 때 컴파일한 C# 프로그램 `herdr-toast.exe`가 알림을 올리고 지우며 클릭을 처리합니다. 포커스·자동 삭제 동작은 같습니다. |
| **시트 탭 막대 (`sheet-tabs-custom`)** | Herdr 0.1.21에 들어 있는 `sheet-tabs`에서 네 가지를 바꿨습니다. 이름 없는 탭에 세션 제목 대신 자리 번호(`1`, `2`, …)를 탭 막대와 숨은 탭 목록 모두에 표시하고, 활성 탭 마우스 호버 툴팁을 없앴으며, 탭 막대 위 스크롤로 탭이 넘어가지 않게 막았습니다. 사이드바의 세션 묶음도 보여 줍니다. 묶음에 든 탭 위쪽에 묶음 색 선이 걸리고, 탭을 끌어 어느 묶음의 탭 사이에 놓으면 그 묶음에 들어가며 묶지 않은 탭 사이에 놓으면 묶음에서 빠집니다. 색 선을 끌면 묶음 전체가 옮겨집니다. 이 탭 막대를 쓰는 `Herdr-Custom` 레이아웃과 함께 설치됩니다. | 같은 모드와 레이아웃을 설치합니다(Herdr 모드 API는 OS와 무관합니다). |
| **사이드바 세션 묶음 (`sheet-side-custom`)** | Herdr 0.1.21에 들어 있는 `sheet-side`에 한 가지를 더했습니다. 스페이스별로 묶은 에이전트 목록에서 스페이스마다 묶음을 먼저 보이고, 묶음에 든 세션은 색이 있는 접히는 머리 아래에 모읍니다. 오른쪽 클릭 메뉴와 드래그 앤 드롭으로 세션을 묶고, 옮기고, 빼고, 순서를 바꾸며, 묶음의 이름과 색을 바꾸거나 묶음을 지웁니다. 세션은 다시 띄우지 않고, 탭 막대는 목록 순서를 따라 한 묶음의 탭을 나란히 둡니다. 묶음에는 탭이 통째로 들어갑니다. 창을 나눠 한 탭에 띄운 세션은 함께 들고 나며, 목록에서는 왼쪽 선으로 이어집니다. 에이전트는 사이드바에 부탁하는 작은 명령 `herdr-group`으로 같은 일을 합니다. 같은 `Herdr-Custom` 레이아웃과 함께 설치됩니다. | 같은 모드와 레이아웃을 설치합니다. |
| **Claude Code 이미지 Ctrl+V 붙여넣기** | 따로 할 것이 없습니다. macOS의 Claude Code는 Ctrl+V로 클립보드 이미지를 붙입니다. | 설치 때 고르는 선택 사항입니다. 작은 Herdr 모드가 Herdr 안의 Claude Code에서 Ctrl+V로 클립보드 이미지를 붙이게 합니다(Windows의 Claude Code 기본 키는 Alt+V). 글 붙여넣기, 다른 프로그램, Herdr의 다른 레이아웃, Herdr 밖의 Claude Code는 그대로이고, Herdr를 업데이트해도 모드가 키 설정을 새 버전에 맞춥니다. |
| **에이전트 스킬 (`herdr`)** | 저장소마다 공간 하나를 두고 이름을 고정하며, 새 탭을 이름 없이 화면 이동 없이(`--focus false`) 엽니다. 에이전트가 같은 스페이스의 다른 세션과 관련 있는 세션을 열면 묶음을 제안하고, 묶어 달라는 요청에는 묶일 목록을 먼저 보여 줍니다. 어느 쪽이든 허락을 받아야 묶습니다. 탭 없는 `hc run` 자식을 재부팅 뒤 `resume.*` 라벨로 복구하는 절차와, 명령을 다른 곳에서 돌리는 하네스(OpenCode 서버, Codex 공유 백그라운드 서버)에서 에이전트가 자기 터미널을 찾는 방법도 담습니다. Codex 가 공유 서버에서 돌 때는 `hc` 로 에이전트를 띄우지 않습니다. `~/.claude/skills`와, Codex·Antigravity CLI 가 스킬을 읽는 `~/.agents/skills` 두 곳에 설치됩니다. | 같은 스킬을 설치합니다(`hc send`용 PowerShell 안내 포함). |
| **업데이트 스킬 (`herdr-custom-update`)** | herdr-custom 업데이트를 부탁하면 에이전트(Claude Code, OpenCode, Codex, Antigravity CLI)가 최신 릴리즈를 확인하고, 내려받은 파일을 GitHub가 공개한 SHA-256과 맞춰 본 뒤, 설치된 것과 다를 때만 설치 스크립트를 돌립니다. `~/.claude/skills`와 `~/.agents/skills` 두 곳에 설치됩니다. | 같은 스킬을 설치합니다. |
| **설정·글꼴·예시 테마** | 통계 전송 끔(`telemetry: false`), 합자 켬(`font_ligatures: true`), D2Coding Nerd Font, macOS 글꼴 다듬기 끔(`AppleFontSmoothing 0`), 예시 테마 Vira Graphene을 담습니다. | 같은 설정 조각과 예시 테마를 담습니다(글꼴 다듬기 끄기는 macOS 전용). |

## 요구 사항과 참고

- **Herdr 데스크톱 앱 0.1.21 이상**이 필요합니다(0.1.21과 `herdr-core` 0.1.23에서 확인했습니다). 더 낮은 버전이면 설치 스크립트가 업데이트를 제안합니다.
- **macOS**: Apple Silicon macOS에서 Homebrew(앱과 글꼴 설치용), Command Line Tools(`python3` 3.9 이상, `swiftc`) 환경으로 확인했습니다. 자동 재개는 로그인 셸이 `zsh`, `bash`(3.2와 5), `fish`(4)일 때 동작합니다. 다른 로그인 셸이면 설치 스크립트가 멈추고, 동의하시면 에이전트가 자동 재개의 셸 쪽을 그 셸에 맞게 옮겨 쓰며 나머지는 그대로 설치됩니다. 자동 재개를 옮겨 쓸 수 없는 셸이면 역시 동의를 받아 자동 재개만 빼고 설치합니다. 설치 스크립트는 빈 홈 폴더에서도 돌려 확인했습니다.
- **Windows**:
  - 설치 스크립트는 Windows 기본 PowerShell 5.1에서 시작하고, 자동 재개의 셸 훅에 필요한 PowerShell 7(`pwsh`)이 없으면 동의를 받아 `winget`으로 설치합니다. 대화 기록과 알림을 맡는 C# 프로그램은 Windows 기본 .NET Framework `csc.exe`로 컴파일합니다.
  - **Windows 네이티브 모드**를 전제로 합니다. Herdr 0.1.19의 `Settings > Machines`에서 WSL 로컬 모드를 켜면 로컬 터미널, `hc`, 로컬 모드의 `exec()`가 Linux WSL 안에서 돌므로 PowerShell 자동 재개와 WinRT 알림은 동작하지 않습니다.
  - 설치 스크립트와 Windows 코드는 Windows 11 PC에서 이전 묶음이 설치된 상태를 실제로 업데이트하며 확인했고, 이때 Herdr 자체도 0.1.20에서 0.1.21로 올렸습니다. 아직 확인하지 못한 항목은 묶음의 설계 문서에 목록으로 남아 있습니다.
- **피드백과 기여 (macOS·Windows 공통)**: 두 묶음 모두 `FEEDBACK.md`를 담고 있습니다. 문제나 개선점이 있으면 [GitHub Issues](https://github.com/shyo21/herdr-custom/issues)에 자유롭게 올릴 수 있고(필요하면 이슈와 연결된 PR도 가능), 에이전트가 개인 정보를 지운 내용을 먼저 보여 준 뒤 허가를 받아 직접 올리거나 수동 등록 방법을 안내합니다.

## 저장소 구조

| 위치 | 설명 |
|---|---|
| `bundles/shared/` | macOS·Windows 공통 파일: `FEEDBACK.md`, `herdr`·`herdr-custom-update` 에이전트 스킬, 설정 조각, 예시 테마, `sheet-tabs-custom` 탭 막대 모드와 `sheet-side-custom` 사이드바 모드, 두 모드의 안내, Herdr에서 가져온 파일의 라이선스 `LICENSE-APACHE` |
| `bundles/macos/` | macOS 전용 에이전트 안내서, 설치 스크립트(`install.sh`, `install/`), `Herdr-Custom` 레이아웃, 재부팅 자동 재개 훅·테스트(`herdr-resume.py`, `zsh`·`bash`·`fish`, OpenCode TUI 플러그인), `toast-custom` 모드와 그 모드가 알림을 올리는 앱 `Herdr Notifier`(`notify/herdr-notifier/`) |
| `bundles/windows/` | Windows 전용 에이전트 안내서, 설치 스크립트(`install.ps1`, `install/`), `Herdr-Custom` 레이아웃, PowerShell 자동 재개 코드, WinRT 알림 코드, 선택 사항인 Ctrl+V 이미지 붙여넣기 모드(`paste/`) |
| `build.py` | 외부 의존성 없는 독립 빌드 스크립트입니다. `python3 build.py`로 macOS·Windows 두 zip을 `dist/<날짜>/`(git 미추적, GitHub Releases에 첨부)에 빌드합니다. 설치하는 파일마다 git 기록에 있는 모든 판의 해시 목록도 만들어 설치 스크립트에 넣고, 업데이트 스킬이 설치된 판과 비교할 빌드 해시도 넣습니다. |

## 라이선스

[MIT](LICENSE)입니다. 다만 탭 막대 모드(`bundles/shared/tabbar/sheet-tabs-custom/`), 사이드바 모드(`bundles/shared/sidebar/sheet-side-custom/`), `Herdr-Custom` 레이아웃은 Herdr의 `sheet-tabs`·`sheet-side` 모드와 `main` 레이아웃을 고친 사본이라 [Apache License 2.0](bundles/shared/LICENSE-APACHE)을 따릅니다.
