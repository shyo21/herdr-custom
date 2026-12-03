[English](README.md) | **한국어**

# herdr-custom

macOS와 Windows용 [Herdr](https://herdr.dev) 데스크톱 앱 커스텀 설정 묶음입니다.

긴 설치 문서를 직접 읽고 훅, 모드, 레이아웃을 하나씩 설정하는 대신, [Releases](https://github.com/shyo21/herdr-custom/releases/latest)에서 OS에 맞는 zip 파일을 내려받아 압축을 푼 뒤 코딩 에이전트(Claude Code, OpenCode 등)에게 폴더째 넘기면 됩니다. 묶음 안의 문서는 에이전트가 읽고 단계별로 설치하고 검증하도록 영어로 작성되어 있습니다.

## 빠른 시작

1. [최신 릴리즈](https://github.com/shyo21/herdr-custom/releases/latest)에서 OS에 맞는 묶음을 내려받습니다.
   - macOS: `herdr-app-handoff-macos.zip`
   - Windows: `herdr-app-handoff-windows.zip`
2. 편한 위치에 압축을 풉니다.
3. 압축을 푼 폴더를 코딩 에이전트에게 넘깁니다.
   - 처음 설치: *"이 폴더의 `HANDOFF.md`를 보고 Herdr를 설정해 줘."*
   - 이전 묶음에서 업데이트: *"`CHANGELOG.md`를 보고 `HANDOFF.md`의 'Updating an earlier install' 절차대로 업데이트해 줘."*

에이전트는 색상 테마만 선택하게 묻고, 나머지 설정은 되돌리기 어려운 작업을 하기 전에 확인을 받으며 차례로 적용하고 검증합니다.

## 포함된 구성

| 기능 | macOS | Windows |
|---|---|---|
| **재부팅 뒤 대화 자동 재개** | 재부팅·로그아웃·코어 비정상 종료 뒤 직접 연 터미널의 Claude Code와 OpenCode 대화를 세션 ID로 다시 엽니다(Python + zsh 훅 + OpenCode TUI 플러그인). 직접 끝낸 세션(종료 코드 0)은 다시 열지 않습니다. | Claude Code 대화를 세션 ID로 다시 엽니다(PowerShell 7 + 프로필 훅, 빠른 시작 대응). OpenCode는 포함되지 않습니다. |
| **OS 기본 알림 연동** | 창 안 토스트 대신 macOS 알림 센터(`terminal-notifier`)로 알림을 보냅니다. Herdr가 맨 앞이면 소리만 내고, 다른 앱을 보다가 Herdr로 돌아오면 쌓인 에이전트 배너를 한 번에 지우며, 배너를 누르면 그 에이전트 탭으로 이동합니다. | 창 안 토스트 대신 Windows WinRT 알림과 컴파일한 C# 클릭 처리기(`herdr-toast.exe`)를 씁니다. 포커스·자동 삭제 동작은 같습니다. |
| **시트 탭 막대 (`sheet-tabs-custom`)** | Herdr 0.1.19의 `sheet-tabs`를 복제해 세 가지를 바꿨습니다. 이름 없는 탭에 세션 제목 대신 자리 번호(`1`, `2`, …)를 표시하고, 활성 탭 마우스 호버 툴팁을 없앴으며, 탭 막대 위 스크롤로 탭이 넘어가지 않게 막았습니다. `+` 메뉴는 에이전트 탭을 이름 없이 여는 0.1.19 기본 `new-menu`를 그대로 씁니다. | 같은 `sheet-tabs-custom` 모드 수정을 적용합니다(Herdr 공용 모드 API 사용). |
| **에이전트 스킬 (`herdr`)** | 저장소마다 공간 하나를 두고 이름을 고정하며, 새 탭을 이름 없이 화면 이동 없이(`--focus false`) 엽니다. 재부팅 뒤 `hc run` 자식 세션을 `resume.*` 라벨로 복구하는 절차를 담습니다. | 같은 스킬을 설치합니다(`hc send`용 PowerShell 안내 포함). |
| **설정·글꼴·예시 테마** | 통계 전송 끔(`telemetry: false`), 합자 켬(`font_ligatures: true`), D2Coding Nerd Font, macOS 글꼴 다듬기 끔(`AppleFontSmoothing 0`), 예시 테마 Vira Graphene을 담습니다. | 같은 설정 조각과 예시 테마를 담습니다(글꼴 다듬기 끄기는 macOS 전용). |

## 요구 사항과 참고

- **Herdr 데스크톱 앱 0.1.19 이상**이 필요합니다(0.1.19·0.1.20과 `herdr-core` 0.1.23에서 확인했습니다).
- **macOS**: Apple Silicon macOS에서 `zsh`, Homebrew, `python3`, `terminal-notifier` 환경으로 확인했습니다.
- **Windows**:
  - 자동 재개와 알림 스크립트에 PowerShell 7(`pwsh`)이 필요하고, 알림 클릭 처리기 빌드에 Windows 기본 .NET Framework `csc.exe`를 씁니다.
  - **Windows 네이티브 모드**를 전제로 합니다. Herdr 0.1.19의 `Settings > Machines`에서 WSL 로컬 모드를 켜면 로컬 터미널, `hc`, 로컬 모드의 `exec()`가 Linux WSL 안에서 돌므로 PowerShell 자동 재개와 WinRT 알림은 동작하지 않습니다.
  - Windows 자동 재개와 알림 코드는 실제 Windows 11 피드백으로 검증된 코드를 담았으며, 아직 Windows에서 확인되지 않은 항목(0.1.19 `sheet-tabs-custom` 포함)은 묶음 문서에 목록으로 남아 있습니다.
- **피드백과 기여 (macOS·Windows 공통)**: 두 묶음 모두 `FEEDBACK.md`를 담고 있습니다. 설치가 실패하거나 환경 차이로 코드를 고쳐야 했을 때, 또는 결과를 공유하고 싶을 때 에이전트가 개인 정보를 지운 마크다운 리포트를 작성해 보여 주고, 허가를 받으면 [GitHub Issues](https://github.com/shyo21/herdr-custom/issues)에 직접 등록하거나 직접 등록할 수 없는 환경이면 수동 등록 방법을 안내합니다. 이슈를 올린 뒤 다른 사용자에게도 도움이 되는 검증된 수정 사항이 있으면, 전체 diff와 PR 본문을 보여 주고 허가를 받아 이슈와 연결된 PR(`Closes #N` 또는 `Refs #N`)까지 올릴 수 있습니다.

## 저장소 구조

| 위치 | 설명 |
|---|---|
| `bundles/shared/` | macOS·Windows 공통 파일: `FEEDBACK.md`, `herdr` 에이전트 스킬, 설정 조각, 예시 테마, `sheet-tabs-custom` 탭 막대 안내와 참고 코드 |
| `bundles/macos/` | macOS 전용 에이전트 안내서, 재부팅 자동 재개 훅·테스트(`herdr-resume.py`, `zsh`, OpenCode TUI 플러그인), `toast-custom` macOS 알림 센터 모드 |
| `bundles/windows/` | Windows 전용 에이전트 안내서, PowerShell 자동 재개 코드, WinRT 알림 코드 |
| `build.py` | 외부 의존성 없는 독립 빌드 스크립트입니다. `python3 build.py`로 macOS·Windows 두 zip을 `dist/<날짜>/`(git 미추적, GitHub Releases에 첨부)에 빌드합니다. |

## 라이선스

[MIT](LICENSE)
