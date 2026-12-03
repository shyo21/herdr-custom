// opencode TUI 가 보여 주는 대화의 뿌리 세션을 Herdr 터미널에 기록한다(~/.claude/herdr-resume/herdr-resume.py mark opencode).
// 터미널을 잃은 뒤 되살아난 셸이 이 기록으로 대화를 다시 연다. Claude Code 쪽은 SessionStart 훅이 같은 일을 한다.
// 서버 플러그인이 아니라 TUI 플러그인인 이유: 터미널(HC_TERMINAL_ID)에 붙어 도는 것은 TUI 프로세스다.
// opencode 2.x 는 ~/.config/opencode/cli.json 의 plugins 에 적힌 디렉터리에서 tui.js 를 읽고,
// 기본 내보내기의 id 와 setup 을 요구한다(1.x 의 tui 진입점은 부르지 않는다).
import { spawn } from "node:child_process"
import { homedir } from "node:os"
import { join } from "node:path"

const SCRIPT = join(homedir(), ".claude/herdr-resume/herdr-resume.py")
// The same data folder the Claude Code hook passes as CLAUDE_PLUGIN_DATA.
const PLUGIN_DATA = join(homedir(), ".claude/herdr-resume/data")
// TUI 에는 화면 전환 이벤트가 없어 현재 화면을 주기적으로 읽는다.
const POLL_MS = 1000

export default { id: "my.herdr-resume", setup }

function setup(api) {
  if (!process.env.HC_TERMINAL_ID) return
  let recorded
  let running = false
  const reported = new Set()
  const timer = setInterval(() => {
    if (running) return
    running = true
    check().catch(report).finally(() => { running = false })
  }, POLL_MS)
  return () => clearInterval(timer)

  function report(error) {
    const message = String(error?.message ?? error)
    if (reported.has(message)) return
    reported.add(message)
    api.ui.toast.show({ variant: "error", title: "herdr-resume", message })
  }

  // 캐시에 아직 없는 세션이 사슬에 있으면 undefined 이고, 다음 차례에 다시 읽는다.
  function root(id) {
    const seen = new Set()
    let s = api.data.session.get(id)
    while (s?.parentID) {
      if (seen.has(s.id)) throw new Error(`세션 부모 고리가 닫혀 있습니다: ${s.id}`)
      seen.add(s.id)
      s = api.data.session.get(s.parentID)
    }
    return s
  }

  async function check() {
    const route = api.ui.router.current()
    if (route?.type !== "session") return
    const s = root(route.sessionID)
    if (!s || s.id === recorded) return
    const dir = s.location?.directory
    if (!dir) throw new Error(`세션 ${s.id} 의 폴더를 알 수 없습니다`)
    // 실패한 기록을 매초 다시 시도하지 않는다. 오류는 한 번 토스트로 알린다.
    recorded = s.id
    await mark(s.id, dir)
  }

  function mark(session, dir) {
    return new Promise((resolve, reject) => {
      const child = spawn("python3", [SCRIPT, "mark", "opencode", session, dir, String(process.pid)], {
        env: { ...process.env, CLAUDE_PLUGIN_DATA: PLUGIN_DATA },
        stdio: ["ignore", "ignore", "pipe"],
      })
      let err = ""
      child.stderr.on("data", (d) => { err += d })
      child.on("error", reject)
      child.on("close", (code) => (code === 0 ? resolve() : reject(new Error(err.trim() || `exit ${code}`))))
    })
  }
}
