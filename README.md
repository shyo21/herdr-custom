# herdr-custom

다른 사람의 에이전트에게 넘기는 Herdr 공유 묶음의 원본입니다. 이 맥에 배포되는 Herdr 설정(레이아웃, 모드, 스킬, 재개 훅)은 chezmoi 에 있고, 이 저장소에는 묶음의 문서, 묶음을 만드는 스크립트, 보낸 zip, 돌려받은 피드백을 둡니다.

| 위치 | 내용 |
|---|---|
| `bundles/macos/`, `bundles/windows/` | 묶음에만 있는 문서와 파일. 받는 쪽 에이전트만 읽으므로 영어로 씁니다. `bundles/windows/` 아래 `windows/` 폴더의 코드는 Windows 에서 실제로 돌아간 뒤 피드백으로 돌아온 것이고, 여기서는 주석만 고칩니다. Mac 쪽 변경이 이 코드에도 필요하면 받는 쪽이 Windows 에서 고칠 일로 적습니다 |
| `build.py` | 묶음 zip 을 만듭니다. 스킬, 모드, 재개 코드는 만들 때마다 chezmoi 의 main 에서 가져옵니다 |
| `patches/` | chezmoi 의 재개 코드를 묶음의 설치 경로에 맞추는 패치 |
| `dist/<날짜>/` | 보낸 묶음. 날짜는 그 묶음 `CHANGELOG.md` 의 가장 최근 항목입니다 |
| `feedback/` | Windows 에서 돌려받은 피드백 |

묶음을 새로 만들려면 `python3 build.py` 를 실행합니다.
