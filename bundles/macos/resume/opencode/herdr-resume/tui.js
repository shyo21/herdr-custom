// Records the root session of the conversation the opencode TUI shows on its Herdr terminal
// (~/.claude/herdr-resume/herdr-resume.py mark opencode), so the shell brought back after the terminal is
// lost reopens it. Claude Code does the same through its SessionStart hook.
// A TUI plugin, not a server plugin: the TUI process is the one attached to the terminal (HC_TERMINAL_ID).
// opencode 2.x reads tui.js from a folder listed in plugins of ~/.config/opencode/cli.json and needs the
// default export's id and setup (the 1.x tui entry is not called).
import { spawn } from "node:child_process"
import { homedir } from "node:os"
import { join } from "node:path"

const SCRIPT = join(homedir(), ".claude/herdr-resume/herdr-resume.py")
// The same data folder the Claude Code hook passes as CLAUDE_PLUGIN_DATA.
const PLUGIN_DATA = join(homedir(), ".claude/herdr-resume/data")
// The TUI has no screen-change event, so it reads the current screen every second.
const POLL_MS = 1000

export default { id: "herdr-custom.herdr-resume", setup }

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

  // undefined while a session in the chain is not cached yet; the next poll reads it again.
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
    // A failed record is not retried every second; the error shows once as a toast.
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
