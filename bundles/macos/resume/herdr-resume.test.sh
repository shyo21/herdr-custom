#!/usr/bin/env bash
# Tests for herdr-resume.py and the shell side, herdr-resume.zsh, .bash or .fish.
# Exits 0 on pass, nonzero on failure.
#
#   bash herdr-resume.test.sh [--shell zsh|bash|fish] [script path [shell file path]]
#
# The shell defaults to zsh, the paths to the files beside this suite. After
# installing, pass the installed copies to test what was installed. HRT_SHELL_BIN
# picks the shell binary (default /bin/zsh, /bin/bash, or fish on PATH).
#
# Runs a private herdr-core (its own HC_SESSION, state, HOME and ZDOTDIR) and
# simulates a reboot by SIGKILLing that core, its holders and every program
# under them, then starting the core again. The agents are stubs that log how
# they were started; the person's core and terminals are never touched.
set -uo pipefail
# Checks read output through here-strings: under pipefail, `| grep -q` loses to
# SIGPIPE under load.

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KIND=zsh
if [[ ${1-} == --shell ]]; then KIND=${2-}; shift 2; fi
case $KIND in
    zsh) SH=${HRT_SHELL_BIN:-/bin/zsh} ;;
    bash) SH=${HRT_SHELL_BIN:-/bin/bash} ;;
    fish) SH=${HRT_SHELL_BIN:-$(command -v fish)} ;;
    *) echo "FATAL: 모르는 셸입니다: $KIND" >&2; exit 1 ;;
esac
[[ -x $SH ]] || { echo "FATAL: $KIND 실행 파일이 없습니다: $SH" >&2; exit 1; }
SCRIPT=${1:-$HERE/herdr-resume.py}
SCRIPT=$(cd "$(dirname "$SCRIPT")" && pwd)/$(basename "$SCRIPT")
[[ -r $SCRIPT ]] || { echo "FATAL: 스크립트를 읽을 수 없습니다: $SCRIPT" >&2; exit 1; }
# No other copy is tried: a run that names the installed file must test that file.
SHFILE=${2:-$HERE/herdr-resume.$KIND}
[[ -r $SHFILE ]] || { echo "FATAL: 셸 쪽 파일을 찾지 못했습니다: $SHFILE" >&2; exit 1; }
echo "셸: $KIND ($("$SH" --version 2>&1 | head -1))"
HC=$(command -v hc) || { echo "FATAL: hc 가 없습니다" >&2; exit 1; }

D=$(mktemp -d)
H=$D/home
DATA=$H/.claude/herdr-resume/data
LOG=$D/log
mkdir -p "$D/state" "$D/run" "$D/zdot" "$D/stubs" "$D/w" "$H/.claude/herdr-resume" "$H/.claude/sessions"
: > "$LOG"
ln -s "$SCRIPT" "$H/.claude/herdr-resume/herdr-resume.py"
# agy's hook is tested from beside the script, as installed.
AGYHOOK=$(dirname "$SCRIPT")/herdr-resume-agy.sh
[[ -r $AGYHOOK ]] || { echo "FATAL: agy 훅을 찾지 못했습니다: $AGYHOOK" >&2; exit 1; }
ln -s "$AGYHOOK" "$H/.claude/herdr-resume/herdr-resume-agy.sh"

T() {
    env -u ANTHROPIC_BASE_URL -u HC_TERMINAL_ID -u HC_TERMINAL_SOCKET -u HC_SCOPE -u BASH_ENV -u ENV HC_SESSION=hrt \
        XDG_STATE_HOME="$D/state" XDG_RUNTIME_DIR="$D/run" HOME="$H" ZDOTDIR="$D/zdot" \
        XDG_CONFIG_HOME="$H/.config" SHELL="$SH" \
        PATH="$D/stubs:$PATH" HR_SCRIPT="$SCRIPT" LOG="$LOG" HC_HOLDER_GRACE_MS=1000 "$HC" "$@"
}
SOCK="$D/run/herdr-core/hrt.sock"

core_tree() {  # the test core, its holders and everything under them
    local st; st=$(T server status --json 2> /dev/null) || return 0
    python3 -c '
import json, subprocess, sys
st = json.loads(sys.argv[1])
roots = [st["pid"]] + [h["pid"] for h in st["holders"]]
kids = {}
for line in subprocess.run(["ps", "-A", "-o", "pid=,ppid="], capture_output=True, text=True).stdout.splitlines():
    a, b = map(int, line.split())
    kids.setdefault(b, []).append(a)
out, todo = [], list(roots)
while todo:
    p = todo.pop()
    out.append(p)
    todo += kids.get(p, [])
print(" ".join(map(str, out)))' "$st"
}
# `hc server status` starts a core when none answers, so nothing here asks a
# killed process whether it is gone; ps does.
gone() { ! ps -p "${1// /,}" > /dev/null 2>&1; }
# Everything the run left: every process with a file, socket or folder open
# under the test folder (the core, its holders, the shells and the stubs).
run_procs() { lsof -t +D "$D" 2> /dev/null | sort -un | paste -sd ' ' -; }
# What still runs, for a FAIL line: the core with its live terminals when one
# still listens on the socket, then every process. Only a listening core is
# asked, since hc server status starts one where none answers.
left_note() {
    [[ -n $1 ]] || return 0
    local core= procs
    procs=$(ps -o pid=,comm= -p "${1// /,}" 2> /dev/null | awk '{ p = $1; sub(/^ *[0-9]+ +/, ""); n = split($0, a, "/"); printf "%s%s %s", (NR > 1 ? ", " : ""), p, a[n] }')
    if [[ -n $(lsof -t "$SOCK" 2> /dev/null) ]]; then
        core=$(T server status --json 2> /dev/null | python3 -c 'import json,sys; d = json.load(sys.stdin); print("코어 %s(살아 있는 터미널 %s개), " % (d["pid"], d["live"]))')
    fi
    echo "${core}프로세스 $procs"
}
# HRT_KEEP=1 leaves the core, its terminals and the folder for a look afterwards.
# An hc call from a hook still running starts the core again once it is gone,
# and that core brings every kept terminal back as after a reboot, each shell
# in its folder under w/. So every round ends all it finds, until two rounds a
# second apart find nothing. Nothing under the folder is removed before then:
# lsof +D cannot see a file that is open but no longer named there. It asks hc
# server status only about a core that answered, since it starts one otherwise.
# With WAKE set, a plain hc command wakes the core the first round ended, as
# such a hook does.
cleanup() {
    if [[ -n ${HRT_KEEP:-} ]]; then echo "남겨 둠: $D"; return; fi
    local pids quiet=0 woke= woke_pid= end=$(( SECONDS + 60 ))
    while (( quiet < 2 && SECONDS < end )); do
        pids=$(run_procs)
        if [[ -n $pids ]]; then
            quiet=0
            kill -9 $pids 2> /dev/null
            wait_for 10 gone "$pids"
        else
            quiet=$(( quiet + 1 ))
        fi
        if [[ -n ${WAKE:-} && -z $woke ]]; then
            T ls > /dev/null 2>&1; woke=$?
            if (( woke == 0 )); then
                woke_pid=$(T server status --json 2> /dev/null | python3 -c 'import json,sys; print(json.load(sys.stdin)["pid"])')
            fi
        fi
        sleep 1
    done
    pids=$(run_procs)
    if [[ -n ${WAKE:-} ]]; then
        local fate=끝남
        if [[ -z $woke_pid ]]; then fate="못 봄"; elif ! gone "$woke_pid"; then fate=남음; fi
        check "e1 정리 중 다시 뜬 코어까지 끝내 아무것도 남기지 않습니다" "0::끝남" "$woke:$(left_note "$pids"):$fate"
    elif [[ -n $pids ]]; then
        echo "FAIL 테스트 프로세스가 남았습니다: $(left_note "$pids")"; fails=$(( fails + 1 ))
    fi
    rm -rf "$D"
    if [[ -e $D ]]; then echo "FAIL 테스트 폴더를 지우지 못했습니다: $D"; fails=$(( fails + 1 )); fi
}
trap cleanup EXIT

fails=0
check() {
    local desc=$1 expected=$2 actual=$3
    if [[ $actual == "$expected" ]]; then
        printf 'ok   %s\n' "$desc"
    else
        printf 'FAIL %s\n     기대: %s\n     실제: %s\n' "$desc" "$expected" "$actual"
        fails=$(( fails + 1 ))
    fi
}
wait_for() {  # wait_for <seconds> <command...>: until the command succeeds
    local deadline=$(( SECONDS + $1 )); shift
    until "$@"; do
        (( SECONDS >= deadline )) && return 1
        sleep 0.2
    done
}
has() { grep -qF -- "$2" <<< "$1" && echo 나옴 || echo 없음; }
count() { grep -cF -- "$1" "$LOG"; }
in_log() { grep -qF -- "$1" "$LOG"; }
label() { T get "$1" --json | python3 -c 'import json,sys; print((json.load(sys.stdin).get("labels") or {}).get(sys.argv[1], ""))' "resume.$2"; }
label_is() { [[ $(label "$1" "$2") == "$3" ]]; }
top() { T get "$1" --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["pid"])'; }
# rc-done lines are "rc-done <terminal> <shell pid>", written once the test rc has run start.
# prompt lines are "prompt <terminal> <exit code>", written by a prompt hook that runs after the
# resume one, so a new line means the resume hook has finished for that prompt.
rc_done() { awk -v t="$1" -v p="$2" '$1 == "rc-done" && $2 == t && $3 == p { f = 1 } END { exit !f }' "$LOG"; }
rc_again() { awk -v t="$1" -v p="$2" '$1 == "rc-done" && $2 == t && $3 != p { f = 1 } END { exit !f }' "$LOG"; }
stopped() { [[ $(ps -o stat= -p "$1") == T* ]]; }
prompts() { awk -v t="$1" '$1 == "prompt" && $2 == t { n++ } END { print n + 0 }' "$LOG"; }
more_prompts() { (( $(prompts "$1") > $2 )); }
last_prompt_code() { awk -v t="$1" '$1 == "prompt" && $2 == t { c = $3 } END { print c }' "$LOG"; }
stub_pid() { awk -v s="$1" '$1 == "running" && $2 == s { p = $3 } END { print p }' "$LOG"; }
# Runs the script against the test core, as the installer would; TP_TERMINAL sets
# HC_TERMINAL_ID for a run that acts as a terminal's own. The caller's HC_* never
# reaches it, since those name the person's core.
TP() {  # TP_SOCK names another core socket for the run
    env -u ANTHROPIC_BASE_URL -u HC_SCOPE -u HC_TERMINAL_ID ${TP_TERMINAL:+HC_TERMINAL_ID=$TP_TERMINAL} HC_SESSION=hrt \
        XDG_STATE_HOME="$D/state" XDG_RUNTIME_DIR="$D/run" HOME="$H" \
        HC_TERMINAL_SOCKET="${TP_SOCK:-$SOCK}" CLAUDE_PLUGIN_DATA="$DATA" python3 "$SCRIPT" "$@"
}
screen() { T read "$1" --lines 200; }

# Stubs. claude marks itself the way the SessionStart hook does; `--resume gone-*`
# fails like a deleted conversation.
cat > "$D/stubs/claude" << 'EOF'
#!/bin/zsh
me=${0:t}
[[ $me == claude-go ]] && export ANTHROPIC_BASE_URL=https://opencode.ai/inference/go/anthropic
sid=$STUB_SID
[[ $1 == --resume ]] && sid=$2
print -r -- "$me $* | $PWD" >> $LOG
print -r -- "claude-env $sid ${HERDR_RESUME_EXIT-unset} ${HERDR_RESUME_FISH_EXIT-unset}" >> $LOG
# Claude exits with code 0 on its own exit keys; a stub killed by SIGINT would also
# end the `zsh -lic '...; exec "$0" -li'` list before its exec.
trap 'exit 0' INT
if [[ $1 == --resume && $sid == gone-* ]]; then
  print -u2 "No conversation found with session ID: $sid"
  exit 1
fi
print -r -- "{\"sessionId\":\"$sid\",\"cwd\":\"$PWD\"}" > $HOME/.claude/sessions/$$.json
if [[ -z $STUB_NOMARK ]]; then
  print -r -- "{\"session_id\":\"$sid\",\"cwd\":\"$PWD\",\"source\":\"startup\"}" |
    CLAUDE_PLUGIN_DATA=$HOME/.claude/herdr-resume/data python3 $HR_SCRIPT mark claude ||
    print -r -- "mark-failed $sid" >> $LOG
fi
[[ -n $STUB_INNER ]] && { ${0:h}/inner &! }
print -r -- "running $sid $$" >> $LOG
# A stub ended by a signal takes its sleep along: an orphaned sleep outlives the suite.
sleep 100000 &
trap "kill $!; exit 0" INT
trap "kill $!; trap - TERM; kill -TERM $$" TERM
trap "kill $!; trap - HUP; kill -HUP $$" HUP
wait
EOF
# A headless claude started from the agent's own shell: not the terminal's foreground.
cat > "$D/stubs/inner" << 'EOF'
#!/bin/zsh
print -r -- '{}' > $HOME/.claude/sessions/$$.json
print -r -- '{"session_id":"S-INNER","cwd":"/","source":"startup"}' |
  CLAUDE_PLUGIN_DATA=$HOME/.claude/herdr-resume/data python3 $HR_SCRIPT mark claude
print -r -- "inner-done $?" >> $LOG
EOF
cat > "$D/stubs/opencode" << 'EOF'
#!/bin/zsh
sid=$STUB_SID
[[ $1 == --session ]] && sid=$2
print -r -- "opencode $* | $PWD" >> $LOG
trap 'exit 0' INT
CLAUDE_PLUGIN_DATA=$HOME/.claude/herdr-resume/data python3 $HR_SCRIPT mark opencode $sid $PWD $$ ||
  print -r -- "mark-failed $sid" >> $LOG
print -r -- "running $sid $$" >> $LOG
# A stub ended by a signal takes its sleep along: an orphaned sleep outlives the suite.
sleep 100000 &
trap "kill $!; exit 0" INT
trap "kill $!; trap - TERM; kill -TERM $$" TERM
trap "kill $!; trap - HUP; kill -HUP $$" HUP
wait
EOF
# agy runs its PreInvocation hook as its own child before every model call, and mark_agy checks
# that the hook's parent is named agy: the stub runs under a zsh reached through a link of that name.
mkdir -p "$D/agybin"; ln -s /bin/zsh "$D/agybin/agy"
cat > "$D/stubs/agy" << EOF
#!$D/agybin/agy
EOF
cat >> "$D/stubs/agy" << 'EOF'
sid=$STUB_SID
[[ $1 == -r ]] && sid=$2
print -r -- "agy $* | $PWD" >> $LOG
call() {  # a model call; a sub-agent's call carries its own conversationId under the root's
  local in="{\"conversationId\":\"$1-sub\",\"rootConversationId\":\"$1\",\"cwd\":\"$PWD\",\"hookEventName\":\"PreInvocation\"}"
  [[ -e $HOME/agy-raw ]] && in=$(<$HOME/agy-raw)
  print -r -- "$in" | /bin/bash $HOME/.claude/herdr-resume/herdr-resume-agy.sh || print -r -- "mark-failed $1" >> $LOG
  print -r -- "called $1 $$" >> $LOG
}
# A reopened agy waits for input and makes no model call until the person writes.
[[ ( $1 == -r && -e $HOME/agy-idle-$sid ) || -n $STUB_NOCALL ]] || call $sid
print -r -- "running $sid $$" >> $LOG
sleep 100000 &
# agy exits with 0 on INT, TERM and HUP alike. USR1 stands for the next model call, of the
# conversation named in ~/agy-next.
trap "kill $!; exit 0" INT TERM HUP
trap 'call $(<$HOME/agy-next)' USR1
trap 'kill $!; exit 3' USR2  # a crash
while :; do wait; done
EOF
chmod +x "$D/stubs/claude" "$D/stubs/inner" "$D/stubs/opencode" "$D/stubs/agy"
ln -s claude "$D/stubs/claude-go"
# The test rc puts the stubs in front of PATH (the system's login files move inherited entries
# behind their own), sources the shell file, logs each prompt's code after the resume hook has
# run, and logs rc-done once start has run.
case $KIND in
zsh)
    cat > "$D/zdot/.zshrc" << EOF
path=("$D/stubs" \$path)
source "$SHFILE"
_t_prompt() { print -r -- "prompt \$HC_TERMINAL_ID \$?" >> "$LOG" }
autoload -Uz add-zsh-hook; add-zsh-hook precmd _t_prompt
print -r -- "rc-done \$HC_TERMINAL_ID \$\$" >> "$LOG"
EOF
    : > "$D/zdot/.zshenv" ;;
bash)
    # A login shell reads only .bash_profile; a nested bash reads only .bashrc.
    for f in .bash_profile .bashrc; do
        arg=; [[ $f == .bash_profile ]] && arg=login
        cat > "$H/$f" << EOF
PATH="$D/stubs:\$PATH"
_t_prompt() { printf '%s\n' "prompt \$HC_TERMINAL_ID \$?" >> "$LOG"; }
PROMPT_COMMAND=_t_prompt
source "$SHFILE" $arg
printf '%s\n' "rc-done \$HC_TERMINAL_ID \$\$" >> "$LOG"
EOF
    done ;;
fish)
    mkdir -p "$H/.config/fish"
    cat > "$H/.config/fish/config.fish" << EOF
set -gx PATH "$D/stubs" \$PATH
set -g fish_greeting
source "$SHFILE"
function _t_prompt --on-event fish_prompt
    echo "prompt \$HC_TERMINAL_ID \$status" >> "$LOG"
end
echo "rc-done \$HC_TERMINAL_ID \$fish_pid" >> "$LOG"
EOF
    ;;
esac
# How Herdr starts an agent tab with a program in each shell.
agent_tab() {  # agent_tab <name> <sid>: an agent tab running the claude stub
    mkdir -p "$D/w/$1"
    case $KIND in
        zsh|bash) T run --bg --keep --name "$1" --cwd "$D/w/$1" "$SH" -lic "STUB_SID=$2 \"\$@\"; exec \"\$0\" -li" "$SH" claude ;;
        fish) T run --bg --keep --name "$1" --cwd "$D/w/$1" "$SH" -lic "STUB_SID=$2 command \$argv[2..]; exec \$argv[1] -li" "$SH" claude ;;
    esac > /dev/null
}

T server start > /dev/null || { echo "FATAL: 테스트용 코어를 띄우지 못했습니다" >&2; exit 1; }

shell() {  # shell <name> [hc run options]: a kept interactive shell in its own folder
    local name=$1; shift
    mkdir -p "$D/w/$name"
    T run --bg --keep --name "$name" --cwd "$D/w/$name" "$@" "$SH" -l > /dev/null
    local pid; pid=$(top "$name")
    wait_for 15 rc_done "$(T get "$name" --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["address"])')" "$pid" ||
        echo "FATAL: $name 셸이 뜨지 않았습니다" >&2
}
addr() { T get "$1" --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["address"])'; }
send() { T send "$1" "$2" > /dev/null; }

# A start that meets the killed core still going down hangs about 10 s and
# fails, and the next hc command then starts a core without this environment.
removed() { T rm "$1" > /dev/null 2>&1; }
start_core() { START_OUT=$(T server start 2>&1); }
# The delayed clears an agy exit starts: detached from the terminal, they hold the log open.
later_jobs() { lsof -t "$DATA/herdr-resume.log" 2> /dev/null | paste -sd ' ' -; }
# A core that crashes and stays down for $1 seconds, then starts again: the delayed clears live on.
# DOWN_WOKE names whatever answered on the socket meanwhile.
lose_down() {
    local pids; pids=$(core_tree)
    kill -9 $pids 2> /dev/null
    wait_for 10 gone "$pids" || { echo "FATAL: 죽인 코어가 사라지지 않았습니다: $pids" >&2; exit 1; }
    sleep "$1"
    DOWN_WOKE=$(lsof -t "$SOCK" 2> /dev/null | paste -sd ' ' -)
    wait_for 10 start_core || { echo "FATAL: 코어를 다시 띄우지 못했습니다: $START_OUT" >&2; exit 1; }
}

# --- before any loss ---------------------------------------------------------

rc=0; out=$(env -u HC_TERMINAL_ID python3 "$SCRIPT" mark claude <<< '{"session_id":"x","cwd":"/"}' 2>&1) || rc=$?
check "h1 Herdr 밖에서는 아무것도 하지 않고 0 으로 끝납니다" "0:" "$rc:$out"

shell a;  A=$(addr a)
send a "STUB_SID=S-A claude"
check "a1 claude 세션이 터미널에 기록됩니다" ok "$(wait_for 15 label_is a session S-A && echo ok)"
check "  a2 에이전트 종류도 기록됩니다" claude "$(label a agent)"

rc=0; out=$(TP_TERMINAL="$A" TP mark claude <<< '{"session_id":"x","cwd":"/"}' 2>&1) || rc=$?
check "i1 훅을 띄운 Claude 를 못 찾으면 비0 으로 끝납니다" 비0 "$( (( rc != 0 )) && echo 비0 || echo 0)"
check "  i2 무엇을 못 찾았는지 말합니다" 나옴 "$(has "$out" "Claude Code 프로세스를 찾지 못했습니다")"
check "  i3 기록을 건드리지 않습니다" S-A "$(label a session)"

shell b
send b "STUB_SID=S-B claude"
wait_for 15 label_is b session S-B
B=$(addr b); n=$(prompts "$B"); T keys b ctrl+c > /dev/null; wait_for 15 more_prompts "$B" "$n"
check "b1 에이전트가 0 으로 끝나면 그 프롬프트에서 바로 기록이 지워집니다" "" "$(label b session)"

# A shutdown kills the agent with SIGTERM; the interactive shell ignores it and shows a prompt.
shell x; X=$(addr x)
send x "STUB_SID=S-X claude"; wait_for 15 label_is x session S-X
n=$(prompts "$X"); kill -TERM "$(stub_pid S-X)"; wait_for 15 more_prompts "$X" "$n"
check "x1 신호로 끝난 에이전트의 기록은 프롬프트가 떠도 남습니다" S-X "$(label x session)"
check "  x2 프롬프트가 받은 코드는 143 입니다" 143 "$(last_prompt_code "$X")"
n=$(prompts "$X"); T keys x enter > /dev/null; wait_for 15 more_prompts "$X" "$n"
check "  x3 빈 Enter 로는 지워지지 않습니다" S-X "$(label x session)"
check "  x5 기록을 남길 때 화면에 아무것도 찍지 않습니다" 없음 "$(has "$(screen x)" "herdr-resume")"
# A command that fails, so the prompt after it cannot be what clears the record.
send x "false"
check "  x4 다음 명령을 실행하면 지워집니다" ok "$(wait_for 15 label_is x session '' && echo ok)"

shell y; Y=$(addr y)
send y "STUB_SID=S-Y claude"; wait_for 15 label_is y session S-Y
n=$(prompts "$Y"); kill -TERM "$(top y)" "$(stub_pid S-Y)"; wait_for 15 more_prompts "$Y" "$n"
check "y1 셸과 에이전트가 함께 SIGTERM 을 받아도 기록이 남습니다" S-Y "$(label y session)"

rc=0; out=$(TP_TERMINAL="$Y" TP prompt 2>&1) || rc=$?
check "u1 종료 코드 없이 부르면(배포 전부터 떠 있던 셸) 비0 으로 끝납니다" 비0 "$( (( rc != 0 )) && echo 비0 || echo 0)"
check "  u2 알 수 없는 사용법이라고 말합니다" 나옴 "$(has "$out" "알 수 없는 사용법입니다: prompt")"
check "  u3 기록은 그대로 남습니다" S-Y "$(label y session)"
for args in "mark agy" "later t1 1" "foo t1 1 2"; do
    rc=0; out=$(HERDR_RESUME_LATER_S=0 TP $args < /dev/null 2>&1) || rc=$?
    check "u4 '$args' 처럼 맞지 않게 부르면 알 수 없는 사용법이라고 말합니다" "비0:나옴" \
        "$( (( rc != 0 )) && echo 비0 || echo 0):$(has "$out" "알 수 없는 사용법입니다: $args")"
done

# The same conversation, killed in one terminal and then opened in another.
shell q1; Q1=$(addr q1)
send q1 "STUB_SID=S-Q claude"; wait_for 15 label_is q1 session S-Q
n=$(prompts "$Q1"); kill -TERM "$(stub_pid S-Q)"; wait_for 15 more_prompts "$Q1" "$n"
shell q2
send q2 "STUB_SID=S-Q claude"; wait_for 15 label_is q2 session S-Q
check "q1 같은 대화를 다른 터미널이 기록하면 끝난 에이전트의 기록은 지워집니다" "" "$(label q1 session)"

# A record left by an earlier boot is start()'s to settle, not a new record's.
shell w1; W1=$(addr w1)
T label w1 resume.agent=claude resume.session=S-W "resume.cwd=$D/w/w1" resume.pid=999999 \
    resume.shell=OLD-BOOT:1 resume.at=1 > /dev/null
shell w2
send w2 "STUB_SID=S-W claude"; wait_for 15 label_is w2 session S-W
check "w1 이전 부팅의 기록은 같은 대화가 기록돼도 지우지 않습니다" S-W "$(label w1 session)"
T label w1 resume.agent= resume.session= resume.cwd= resume.pid= resume.shell= resume.at= > /dev/null

shell c --parent a
send c "STUB_SID=S-C claude"
check "c1 hc 자식 세션도 기록됩니다" ok "$(wait_for 15 label_is c session S-C && echo ok)"
# Children with a tab (a herdr.space label): one beside its live parent, one whose parent
# ended first, and one whose agent the person quit.
shell ct --parent a --label herdr.space=SPX
send ct "STUB_SID=S-H1 claude"; wait_for 15 label_is ct session S-H1
shell po
shell co --parent po --outlive-parent --label herdr.space=SPX
send co "STUB_SID=S-H2 claude"; wait_for 15 label_is co session S-H2
T kill po > /dev/null; wait_for 10 removed po || echo "FATAL: po 를 지우지 못했습니다" >&2
check "c2 부모가 먼저 끝나도 탭 자식은 남습니다" live "$(T get co --json | python3 -c 'import json,sys; print(json.load(sys.stdin)["state"])')"
shell cq --parent a --label herdr.space=SPX
send cq "STUB_SID=S-H3 claude"; wait_for 15 label_is cq session S-H3
T keys cq ctrl+c > /dev/null
check "c3 사람이 끝낸 탭 자식의 기록은 지워집니다" ok "$(wait_for 15 label_is cq session '' && echo ok)"

shell d1; shell d2
send d1 "STUB_SID=S-D claude"; wait_for 15 label_is d1 session S-D
send d2 "STUB_SID=S-D claude"; wait_for 15 label_is d2 session S-D
D1=$(addr d1); D2=$(addr d2)
check "d1 에이전트가 살아 있는 기록은 같은 대화가 기록돼도 남습니다" S-D "$(label d1 session)"

shell e
send e "STUB_SID=gone-E claude"; wait_for 15 label_is e session gone-E

agent_tab f S-F
check "f1 앱 + 메뉴 모양(셸 -lic ... exec)으로 띄운 세션이 기록됩니다" ok "$(wait_for 15 label_is f session S-F && echo ok)"
F=$(addr f); FPID=$(top f)
T keys f ctrl+c > /dev/null
check "  f2 0 으로 끝나고 exec 된 셸이 기록을 지웁니다" ok "$(wait_for 15 label_is f session '' && echo ok)"
agent_tab fz S-Z
wait_for 15 label_is fz session S-Z; FZ=$(addr fz)
kill -TERM "$(stub_pid S-Z)"; wait_for 15 more_prompts "$FZ" 0
check "  f3 신호로 끝나고 exec 된 셸에서는 기록이 남습니다" S-Z "$(label fz session)"
check "  f4 exec 직전의 코드를 넘기는 변수는 에이전트에 새지 않습니다" "unset unset" "$(awk '$1 == "claude-env" && $2 == "S-Z" { v = $3 " " $4 } END { print v }' "$LOG")"

shell g
send g "STUB_SID=S-G STUB_INNER=1 claude"
wait_for 15 in_log "inner-done"
check "g1 에이전트 안에서 띄운 claude 는 기록을 덮지 않습니다" S-G "$(label g session)"
check "  g2 그 실행도 0 으로 끝납니다" 1 "$(count "inner-done 0")"

shell n
send n "$SH"
wait_for 15 rc_again "$(addr n)" "$(top n)"
send n "STUB_SID=S-N claude"
wait_for 15 label_is n session S-N
T keys n ctrl+c > /dev/null
check "n1 중첩 셸에서 끝난 에이전트의 기록도 지워집니다" ok "$(wait_for 15 label_is n session '' && echo ok)"

shell m
send m "STUB_SID=S-M claude"
wait_for 15 label_is m session S-M
T keys m ctrl+z > /dev/null
wait_for 10 stopped "$(stub_pid S-M)"
send m "$SH"
wait_for 15 rc_again "$(addr m)" "$(top m)"
check "m1 기록이 있는 터미널에서 중첩 셸을 열어도 다시 열지 않습니다" 0 "$(count "claude --resume S-M")"
check "  m2 멈춘 에이전트의 기록은 명령을 실행해도 남습니다" S-M "$(label m session)"
TP_TERMINAL="$(addr m)" TP command > /dev/null 2>&1
check "  m3 셸 쪽 확인을 거치지 않고 불러도 멈춘 에이전트의 기록은 남습니다" S-M "$(label m session)"

shell o
send o "STUB_SID=S-O opencode"
check "o1 opencode 세션이 기록됩니다" ok "$(wait_for 15 label_is o agent opencode && echo ok)"

shell og
send og "env STUB_SID=S-OG ANTHROPIC_BASE_URL=https://opencode.ai/inference/go/anthropic claude"
check "og1 OpenCode Go 세션은 claude-go 로 기록됩니다" ok "$(wait_for 15 label_is og agent claude-go && echo ok)"
# A record written before this change says claude; its transcript route identifies it at reopen.
mkdir -p "$H/.claude/projects/proj" "$H/.local/state/claude-go"
printf '%s\n' '{}' > "$H/.local/state/claude-go/settings.json"
printf '%s\n' '{"type":"api-request-route","provider":"customEndpoint","credential":"token"}' > "$H/.claude/projects/proj/S-LG.jsonl"
shell ol
send ol "STUB_SID=S-LG claude"
wait_for 15 label_is ol session S-LG
check "ol1 변경 전 Go 세션 기록은 agent=claude 입니다" claude "$(label ol agent)"

shell k
send k "STUB_SID=S-K STUB_NOMARK=1 claude"
wait_for 15 in_log "running S-K"
fg_is() { [[ $(T get "$1" --json | python3 -c 'import json,sys; print((json.load(sys.stdin).get("foreground") or {}).get("pid"))') == "$2" ]]; }
wait_for 15 fg_is k "$(stub_pid S-K)"  # hc reports a new foreground a moment late
out=$(TP backfill 2>&1)
check "k1 설치 때 채워 넣기가 돌고 있는 claude 를 기록합니다" S-K "$(label k session)"
check "  k2 채운 터미널을 알립니다" 나옴 "$(has "$out" "claude S-K 를 기록했습니다")"
check "  k3 이미 기록된 터미널은 그대로 둡니다" S-A "$(label a session)"
shell kb
send kb "STUB_SID=Y-B STUB_NOCALL=1 agy"; wait_for 15 in_log "running Y-B "
wait_for 15 fg_is kb "$(stub_pid Y-B)"
out=$(TP backfill 2>&1)
check "kb1 채워 넣기는 돌고 있는 agy 가 다음 메시지에 기록된다고 알립니다" 나옴 "$(has "$out" "$(addr kb): agy 는 다음 메시지를 보낼 때 기록됩니다")"
check "  kb2 agy 가 없는 터미널에는 그 말을 하지 않습니다" 1 "$(grep -c "agy 는 다음 메시지" <<< "$out")"
shell kg
printf '%s\n' '{"type":"api-request-route","provider":"customEndpoint","credential":"token"}' > "$H/.claude/projects/proj/S-KG.jsonl"
send kg "env STUB_SID=S-KG STUB_NOMARK=1 ANTHROPIC_BASE_URL=https://opencode.ai/inference/go/anthropic claude"
wait_for 15 in_log "running S-KG "
wait_for 15 fg_is kg "$(stub_pid S-KG)"
out=$(TP backfill 2>&1)
check "kg1 채워 넣기는 Go 세션을 claude-go 로 기록합니다" claude-go "$(label kg agent)"
check "  kg2 채운 터미널을 알립니다" 나옴 "$(has "$out" "claude-go S-KG 를 기록했습니다")"

# A record no top program of this terminal made, as when the top shell's own start
# failed: a nested shell leaves it alone, since only the top shell reopens.
shell p; P=$(addr p)
PFLAG="$DATA/herdr-resume/${SOCK//\//%}-$P"
T label p resume.agent=claude resume.session=S-P "resume.cwd=$D/w/p" resume.pid=0 \
    "resume.shell=$(sysctl -n kern.bootsessionuuid):1" resume.at=1 > /dev/null
mkdir -p "$DATA/herdr-resume"; echo 0 > "$PFLAG"
send p "$SH"
wait_for 15 rc_again "$P" "$(top p)"
check "p1 중첩 셸은 맨 위 셸이 만든 것이 아닌 기록으로 대화를 열지 않습니다" 0 "$(count "--resume S-P")"
T label p resume.agent= resume.session= resume.cwd= resume.pid= resume.shell= resume.at= > /dev/null
rm -f "$PFLAG"

# A tab closed while its agent runs keeps no shell to delete its marker; the next agent recorded
# in the same core deletes it. A finished terminal is still listed, and another core is not asked.
flag_of() { printf '%s\n' "$DATA/herdr-resume/${SOCK//\//%}-$1"; }
exists() { [[ -e $1 ]] && echo 있음 || echo 없음; }
# The stub logs its running line once mark has returned, so the marker and the clean-up are done by then.
shell j1; J1=$(addr j1)
send j1 "STUB_SID=S-J1 claude"; wait_for 15 in_log "running S-J1 "
check "j1 기록한 터미널에는 마커가 있습니다" 있음 "$(exists "$(flag_of "$J1")")"
T kill j1 > /dev/null; wait_for 10 removed j1 || echo "FATAL: j1 을 지우지 못했습니다" >&2
mkdir -p "$D/w/jf"
T run --bg --name jf --cwd "$D/w/jf" /bin/sh -c 'exit 0' > /dev/null; JF=$(addr jf)
echo 0 > "$(flag_of "$JF")"
# Another core whose socket path has the same length, and one whose path starts with this one's.
o=${SOCK//\//%}; OTHER="$DATA/herdr-resume/${o%?}q-$J1"; echo 0 > "$OTHER"
LONGER=$(flag_of "2%hrt.sock-$J1"); echo 0 > "$LONGER"
echo "1 S-J" > "$(flag_of "$J1").agy"; echo 1 > "$(flag_of "$J1").ending"
check "  j2 닫은 탭의 마커는 다음 기록 전까지 남아 있습니다" 있음 "$(exists "$(flag_of "$J1")")"
shell j2
send j2 "STUB_SID=S-J2 claude"; wait_for 15 in_log "running S-J2 "
check "  j3 다음 에이전트를 기록할 때 닫은 탭의 마커가 지워집니다" 없음 "$(exists "$(flag_of "$J1")")"
check "  j4 있는 터미널의 마커는 남습니다" 있음 "$(exists "$(flag_of "$A")")"
check "  j5 끝난 터미널의 마커도 남습니다" 있음 "$(exists "$(flag_of "$JF")")"
check "  j6 다른 코어의 마커는 남습니다" 있음 "$(exists "$OTHER")"
check "  j7 이 코어의 경로로 시작하는 다른 코어의 마커도 남습니다" 있음 "$(exists "$LONGER")"
check "  j9 닫은 탭의 agy 기록 파일과 지우기 대기 파일도 지워집니다" "없음:없음" "$(exists "$(flag_of "$J1").agy"):$(exists "$(flag_of "$J1").ending")"
# A marker that cannot be deleted: the record is still made, the same conversation's ended
# record in another terminal is still cleared, and the failure shows.
shell jq; JQ=$(addr jq)
send jq "STUB_SID=S-J3 claude"; wait_for 15 in_log "running S-J3 "
n=$(prompts "$JQ"); kill -TERM "$(stub_pid S-J3)"; wait_for 15 more_prompts "$JQ" "$n"
STUCK=$(flag_of zz9); echo 0 > "$STUCK"; chflags uchg "$STUCK"
shell j3
send j3 "STUB_SID=S-J3 claude"; wait_for 15 in_log "mark-failed S-J3"
check "  j8 지우지 못한 마커가 있으면 기록은 마치고 실패를 알립니다" "S-J3::1:나옴" \
    "$(label j3 session):$(label jq session):$(count "mark-failed S-J3"):$(has "$(screen j3)" "남은 마커를 지우지 못했습니다")"
chflags nouchg "$STUCK"; rm -f "$STUCK"
T keys j3 ctrl+c > /dev/null; wait_for 15 label_is j3 session ''
T kill j3 > /dev/null; wait_for 10 removed j3; T kill jq > /dev/null; wait_for 10 removed jq
T keys j2 ctrl+c > /dev/null; wait_for 15 label_is j2 session ''
rm -f "$OTHER" "$LONGER" "$(flag_of "$JF")"
T kill j2 > /dev/null; wait_for 10 removed j2; removed jf

# --- agy ---------------------------------------------------------------------

mkdir -p "$D/pyspy"; printf '#!/bin/sh\necho "python-started $*" >> "%s"\n' "$LOG" > "$D/pyspy/python3"; chmod +x "$D/pyspy/python3"
rc=0; out=$(env -u HC_TERMINAL_ID HC_TERMINAL_SOCKET="$SOCK" HOME="$H" PATH="$D/pyspy:$PATH" /bin/bash "$AGYHOOK" <<< '{"rootConversationId":"x"}' 2>&1) || rc=$?
check "h2 Herdr 밖에서는 agy 훅이 python 도 띄우지 않고 0 으로 끝납니다" "0::0" "$rc:$out:$(count "python-started")"
rc=0; out=$(env -u HC_TERMINAL_SOCKET HC_TERMINAL_ID=t1 HOME="$H" PATH="$D/pyspy:$PATH" /bin/bash "$AGYHOOK" <<< '{"rootConversationId":"x"}' 2>&1) || rc=$?
check "  h4 코어 소켓을 모르는 터미널에서도 그렇습니다" "0::0" "$rc:$out:$(count "python-started")"
rc=0; out=$(env -u HC_TERMINAL_ID python3 "$SCRIPT" mark agy 1 <<< '{"rootConversationId":"x","cwd":"/"}' 2>&1) || rc=$?
check "h3 Herdr 밖에서 mark agy 를 직접 불러도 아무것도 하지 않습니다" "0:" "$rc:$out"

shell ag
send ag "STUB_SID=Y-G agy"
check "ag1 agy 대화가 뿌리 대화 ID 로 기록됩니다" ok "$(wait_for 15 label_is ag session Y-G && echo ok)"
check "  ag2 에이전트 종류는 agy 입니다" agy "$(label ag agent)"
wait_for 15 in_log "running Y-G "
check "  ag3 agy 의 pid 를 기록합니다" "$(stub_pid Y-G)" "$(label ag pid)"
AT=$(label ag at)
echo Y-G > "$H/agy-next"; kill -USR1 "$(stub_pid Y-G)"
wait_for 15 sh -c '[ "$(grep -cF -- "called Y-G " "$0")" = 2 ]' "$LOG"
check "ag4 같은 대화의 다음 모델 호출은 기록을 다시 쓰지 않습니다" "$AT" "$(label ag at)"
echo Y-G2 > "$H/agy-next"; kill -USR1 "$(stub_pid Y-G)"
check "ag5 다른 대화로 바꾸면 다음 모델 호출에 그 대화를 기록합니다" ok "$(wait_for 15 label_is ag session Y-G2 && echo ok)"
check "ag6 훅은 화면에 아무것도 찍지 않습니다" "없음:없음" "$(has "$(screen ag)" "herdr-resume"):$(has "$(screen ag)" "No such file")"
AG=$(addr ag)
TP_TERMINAL="$AG" HERDR_RESUME_LATER_S=1 TP prompt 0 > /dev/null 2>&1; sleep 3
check "ag7 agy 가 살아 있는 동안 0 을 받은 프롬프트는 기록을 지우지 않습니다" Y-G2 "$(label ag session)"
printf '%s' '{"conversationId":"Y-R","cwd":"/"}' > "$H/agy-raw"; echo Y-R > "$H/agy-next"; kill -USR1 "$(stub_pid Y-G)"
check "ag8 훅 입력에 뿌리 대화 ID 가 없으면 실패하고 기록은 그대로 둡니다" "ok:Y-G2" "$(wait_for 15 in_log "mark-failed Y-R" && echo ok):$(label ag session)"
check "  ag9 무엇이 없는지 말합니다" 나옴 "$(has "$(screen ag)" "rootConversationId 가 없습니다")"
rm -f "$H/agy-raw"

shell ap
send ap "STUB_SID=Y-P agy &"
wait_for 15 in_log "called Y-P "
check "ap1 터미널 앞에 있지 않은 agy 는 기록하지 않습니다" "" "$(label ap session)"
wait_for 15 in_log "running Y-P "; kill -TERM "$(stub_pid Y-P)"

rc=0; out=$(env -u HC_SCOPE HC_TERMINAL_ID="$A" HC_SESSION=hrt XDG_STATE_HOME="$D/state" XDG_RUNTIME_DIR="$D/run" \
    HOME="$H" HC_TERMINAL_SOCKET="$SOCK" /bin/bash "$AGYHOOK" <<< '{"rootConversationId":"Y-V","cwd":"/"}' 2>&1) || rc=$?
check "av1 훅을 띄운 프로세스가 agy 가 아니면 비0 으로 끝납니다" 비0 "$( (( rc != 0 )) && echo 비0 || echo 0)"
check "  av2 무엇이 띄웠는지 말합니다" "나옴:나옴" "$(has "$out" "agy 가 아닙니다: "):$(has "$out" "bash")"
check "  av3 기록을 건드리지 않습니다" S-A "$(label a session)"

shell ah; AH=$(addr ah)
send ah "export HERDR_RESUME_LATER_S=5"
send ah "STUB_SID=Y-H agy"; wait_for 15 label_is ah session Y-H
n=$(prompts "$AH"); T keys ah ctrl+c > /dev/null; wait_for 15 more_prompts "$AH" "$n"
check "ah1 agy 가 0 으로 끝나도 프롬프트에서 바로 지우지 않습니다" Y-H "$(label ah session)"
n=$(prompts "$AH"); T keys ah enter > /dev/null; wait_for 15 more_prompts "$AH" "$n"
check "  ah2 프롬프트가 다시 떠도 지우는 작업은 하나만 띄웁니다" 1 "$(wc -w <<< "$(later_jobs)" | tr -d ' ')"
check "  ah3 몇 초 뒤에 지웁니다" ok "$(wait_for 15 label_is ah session '' && echo ok)"

shell ac
send ac "export HERDR_RESUME_LATER_S=60"
send ac "STUB_SID=Y-C agy"; wait_for 15 label_is ac session Y-C
AC=$(addr ac); n=$(prompts "$AC"); T keys ac ctrl+c > /dev/null; wait_for 15 more_prompts "$AC" "$n"
send ac "false"
check "ac1 agy 가 끝난 뒤 명령을 실행하면 바로 지웁니다" ok "$(wait_for 15 label_is ac session '' && echo ok)"
check "  ac2 지울 때 agy 기록 파일도 함께 지웁니다" 없음 "$(exists "$DATA/herdr-resume/${SOCK//\//%}-$AC.agy")"

# The delayed clear asks the socket alone: a missing socket file or one nobody listens on means a
# stopped core, and the record stays. Here hc would answer, from the test core, and clear it.
AAT=$(label a at); ASH=$(label a shell); A_SOCK="$D/stale.sock"
python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$A_SOCK"
rc=0; out=$(TP_SOCK="$D/none.sock" HERDR_RESUME_LATER_S=0 TP later "$A" "$AAT" "$ASH" 2>&1) || rc=$?
check "kc1 코어 소켓 파일이 없으면 지우는 작업이 기록을 두고 0 으로 끝납니다" "0::S-A" "$rc:$out:$(label a session)"
rc=0; out=$(TP_SOCK="$A_SOCK" HERDR_RESUME_LATER_S=0 TP later "$A" "$AAT" "$ASH" 2>&1) || rc=$?
check "  kc2 듣는 이 없는 소켓 파일이어도 그렇습니다" "0::S-A" "$rc:$out:$(label a session)"

shell ae; AE=$(addr ae)
send ae "export HERDR_RESUME_LATER_S=1"
send ae "STUB_SID=Y-E agy"; wait_for 15 label_is ae session Y-E; wait_for 15 in_log "running Y-E "
n=$(prompts "$AE"); kill -USR2 "$(stub_pid Y-E)"; wait_for 15 more_prompts "$AE" "$n"; sleep 3
check "ae1 agy 가 0 이 아닌 코드로 끝나면 기록이 남습니다" Y-E "$(label ae session)"
send ae "false"; wait_for 15 label_is ae session ''

shell aj; AJ=$(addr aj)
send aj "export HERDR_RESUME_LATER_S=4"
send aj "STUB_SID=Y-J agy"; wait_for 15 label_is aj session Y-J
n=$(prompts "$AJ"); T keys aj ctrl+c > /dev/null; wait_for 15 more_prompts "$AJ" "$n"
send aj "STUB_SID=Y-J2 agy"; wait_for 15 label_is aj session Y-J2; sleep 6
check "aj1 지우기 전에 agy 를 다시 띄우면 새 기록은 남습니다" Y-J2 "$(label aj session)"
# A wait file an earlier record left (its job met a stopped core, say) does not hold back this record's clear.
echo 1 > "$(flag_of "$AJ").ending"
T keys aj ctrl+c > /dev/null
check "  aj2 그 agy 가 다시 0 으로 끝나면 앞 기록의 대기 파일이 남아 있어도 몇 초 뒤에 지웁니다" ok "$(wait_for 15 label_is aj session '' && echo ok)"

shell ax; AX=$(addr ax)
send ax "export HERDR_RESUME_LATER_S=3"
send ax "STUB_SID=Y-X agy"; wait_for 15 label_is ax session Y-X
n=$(prompts "$AX"); T keys ax ctrl+c > /dev/null; wait_for 15 more_prompts "$AX" "$n"
T kill ax > /dev/null; wait_for 10 removed ax; sleep 5
check "ax1 지우기 전에 탭을 닫아도 지우는 작업이 오류를 남기지 않습니다" "" "$(cat "$DATA/herdr-resume.log" 2> /dev/null)"

# Reopened after the first loss, this one makes no model call (agy-idle) until the second.
shell ai; AI=$(addr ai)
send ai "STUB_SID=Y-I agy"; wait_for 15 label_is ai session Y-I
touch "$H/agy-idle-Y-I"

# Ended by the person just before a core crash that keeps the core down past the delay.
shell ak; AK=$(addr ak)
send ak "export HERDR_RESUME_LATER_S=3"
send ak "STUB_SID=Y-K agy"; wait_for 15 label_is ak session Y-K
n=$(prompts "$AK"); T keys ak ctrl+c > /dev/null; wait_for 15 more_prompts "$AK" "$n"

# --- first loss --------------------------------------------------------------

# A terminal that reopens an agent writes rc-done only after that agent ends, so
# each check waits on its own signal: the stub's log line, or a fresh rc-done.
for t in a b c ct co cq d1 d2 e f g n m o k x y q1 q2 w2 fz og ol kg; do eval "OLD_$t=\$(top $t)"; done
old() { eval "echo \$OLD_$1"; }
# A crash rather than a reboot: the delayed clear ak's agy started outlives it.
lose_down 6
fresh() { wait_for 20 rc_again "$(addr "$1")" "$(old "$1")"; }
fresh b; fresh c; fresh d1; fresh f; fresh n; fresh x; fresh q1

check "r1 돌던 claude 를 같은 폴더에서 세션 ID 로 다시 엽니다" ok "$(wait_for 60 in_log "claude --resume S-A | $D/w/a" && echo ok)"
check "  r2 다시 열기 직전에 한 줄을 찍습니다" 나옴 "$(has "$(screen a)" "[재개] claude --resume S-A")"
check "r3 정상 종료했던 세션은 다시 열지 않습니다" 0 "$(count "--resume S-B")"
check "r4 hc 자식은 다시 열지 않습니다" 0 "$(count "--resume S-C")"
check "  r5 자식의 기록은 남아 부모가 읽을 수 있습니다" S-C "$(label c session)"
check "r4b 탭이 있는 hc 자식은 스스로 다시 엽니다" ok "$(wait_for 60 in_log "claude --resume S-H1 | $D/w/ct" && echo ok)"
check "r4c 부모가 먼저 끝난 탭 자식도 다시 엽니다" ok "$(wait_for 60 in_log "claude --resume S-H2 | $D/w/co" && echo ok)"
fresh cq
# cq's record went at its prompt (c3), so start() never reads it: r4d holds whatever
# start() does with a tab. r4, r4b and r4c hold that rule.
check "r4d 사람이 끝낸 탭 자식은 다시 열지 않습니다" 0 "$(count "--resume S-H3")"
wait_for 60 in_log "claude --resume S-D"
check "r6 같은 대화가 두 곳에 있으면 한 곳에서만 엽니다" 1 "$(count "--resume S-D")"
check "  r7 나중에 기록된 터미널에서 엽니다" 1 "$(count "claude --resume S-D | $D/w/d2")"
check "  r8 다른 쪽에는 안내 한 줄을 찍습니다" 나옴 "$(has "$(screen d1)" "[재개 안 함] 같은 대화를 $D2 에서 엽니다")"
fresh e
check "r9 대화가 없어 실패하면 오류가 화면에 남습니다" 나옴 "$(has "$(screen e)" "No conversation found with session ID: gone-E")"
check "  r10 실패한 기록은 지워집니다" ok "$(wait_for 15 label_is e session '' && echo ok)"
check "r11 exec 모양에서 끝냈던 세션은 다시 열지 않습니다" 0 "$(count "--resume S-F")"
check "r12 에이전트 안에서 띄운 claude 가 아니라 본 세션을 엽니다" 1 "$(count "claude --resume S-G")"
check "r13 중첩 셸에서 끝냈던 세션은 다시 열지 않습니다" 0 "$(count "--resume S-N")"
check "r14 opencode 는 opencode --session 으로 그 폴더에서 엽니다" ok "$(wait_for 15 in_log "opencode --session S-O | $D/w/o" && echo ok)"
check "r15 채워 넣은 세션도 다시 엽니다" 1 "$(count "claude --resume S-K")"
check "r16 다시 연 에이전트가 자기를 다시 기록합니다" ok "$(wait_for 15 in_log "running S-A" && [[ $(count "running S-A") == 2 ]] && echo ok)"
check "r17 종료 중 신호로 끝났던 세션을 다시 엽니다" ok "$(wait_for 15 in_log "claude --resume S-Y | $D/w/y" && echo ok)"
check "r18 exec 된 셸에 기록이 남았던 세션을 다시 엽니다" ok "$(wait_for 15 in_log "claude --resume S-Z | $D/w/fz" && echo ok)"
check "r19 다음 명령으로 지운 세션은 다시 열지 않습니다" 0 "$(count "--resume S-X")"
check "r20 같은 대화는 나중에 기록한 터미널에서만 엽니다" "1:1" "$(wait_for 15 in_log "claude --resume S-Q | $D/w/q2"; echo "$(count "--resume S-Q"):$(count "claude --resume S-Q | $D/w/q2")")"
check "r21 OpenCode Go 세션은 claude-go 로 다시 엽니다" ok "$(wait_for 60 in_log "claude-go --resume S-OG | $D/w/og" && echo ok)"
check "  r22 다시 열기 줄에도 claude-go 를 씁니다" 나옴 "$(has "$(screen og)" "[재개] claude-go --resume S-OG")"
check "r23 변경 전 claude 기록도 transcript route 로 claude-go 를 씁니다" ok "$(wait_for 60 in_log "claude-go --resume S-LG | $D/w/ol" && echo ok)"
check "rg1 돌던 agy 를 같은 폴더에서 agy -r 로 다시 엽니다" ok "$(wait_for 60 in_log "agy -r Y-G2 | $D/w/ag" && echo ok)"
wait_for 15 in_log "running Y-G2 "
check "  rg2 다시 연 agy 가 모델을 부르면 자기 pid 로 다시 기록합니다" "$(stub_pid Y-G2)" "$(label ag pid)"
check "rg3 사람이 끝내고 몇 초 지난 agy 는 다시 열지 않습니다" 0 "$(count "agy -r Y-H")"
check "rg4 끝난 뒤 명령으로 지운 agy 는 다시 열지 않습니다" 0 "$(count "agy -r Y-C")"
check "ak1 지우기 전에 코어가 멈추면 기록이 남아 그 대화를 다시 엽니다" ok "$(wait_for 60 in_log "agy -r Y-K | $D/w/ak" && echo ok)"
check "  ak2 지우는 작업은 멈춘 코어를 깨우지 않습니다" "" "$DOWN_WOKE"
check "  ak3 지우는 작업이 오류를 남기지 않습니다" "" "$(cat "$DATA/herdr-resume.log" 2> /dev/null)"

# A reopened agent runs while the rc is still being read, so the rc's own lines set $? afterwards.
wait_for 15 sh -c '[ "$(grep -cF -- "running S-A" "$0")" = 2 ]' "$LOG"
n=$(prompts "$A"); kill -TERM "$(stub_pid S-A)"; wait_for 15 more_prompts "$A" "$n"
check "t1 다시 연 에이전트가 신호로 끝나면 기록이 남습니다" S-A "$(label a session)"
n=$(prompts "$A"); T keys a enter > /dev/null; wait_for 15 more_prompts "$A" "$n"
check "  t2 빈 Enter 로 프롬프트가 다시 떠도 남습니다" S-A "$(label a session)"
wait_for 15 sh -c '[ "$(grep -cF -- "running S-O" "$0")" = 2 ]' "$LOG"
T keys o ctrl+c > /dev/null
check "t3 다시 연 에이전트가 0 으로 끝나면 기록이 지워집니다" ok "$(wait_for 15 label_is o session '' && echo ok)"
K=$(addr k)
wait_for 15 sh -c '[ "$(grep -cF -- "running S-K" "$0")" = 2 ]' "$LOG"
n=$(prompts "$K"); kill -TERM "$(stub_pid S-K)"; wait_for 15 more_prompts "$K" "$n"
send k "false"; wait_for 15 label_is k session ''
send k "STUB_SID=S-K2 claude"; wait_for 15 label_is k session S-K2
T keys k ctrl+c > /dev/null
check "t4 받아 둔 종료 코드는 다음 명령 뒤의 에이전트에 쓰이지 않습니다" ok "$(wait_for 15 label_is k session '' && echo ok)"

# A shutdown ends a reopened agy that has not called its model yet, with 0.
wait_for 15 in_log "agy -r Y-I | $D/w/ai"
wait_for 15 sh -c '[ "$(grep -cF -- "running Y-I " "$0")" = 2 ]' "$LOG"
check "ai1 다시 연 agy 는 모델을 부르기 전까지 자리 표시 기록(pid 0)을 둡니다" 0 "$(label ai pid)"
n=$(prompts "$AI"); kill -TERM "$(stub_pid Y-I)"; wait_for 15 more_prompts "$AI" "$n"
check "  ai2 그 agy 가 0 으로 끝나도 기록을 바로 지우지 않습니다" Y-I "$(label ai session)"

# --- second loss: a core crash, started again at once -------------------------

for t in a e o; do eval "OLD_$t=\$(top $t)"; done
lose_down 0
fresh e
check "s1 두 번째 손실에도 돌던 세션을 다시 엽니다" ok "$(wait_for 15 sh -c '[ "$(grep -cF -- "claude --resume S-A" "$0")" = 2 ]' "$LOG" && echo ok)"
check "s2 실패해 지운 기록은 다시 시도하지 않습니다" 1 "$(count "--resume gone-E")"
fresh o
check "s3 0 으로 끝난 다시 연 세션은 두 번째 손실에 열지 않습니다" 1 "$(count "opencode --session S-O")"
check "s4 지우는 작업이 끝나기 전에 코어를 잃으면 그 agy 를 다시 엽니다" ok "$(wait_for 15 sh -c '[ "$(grep -cF -- "agy -r Y-I | " "$0")" = 2 ]' "$LOG" && echo ok)"
no_jobs() { [[ -z $(later_jobs) ]]; }
wait_for 30 no_jobs
check "  s5 그 작업은 다시 열려고 넘겨받은 기록을 지우지 않습니다" Y-I "$(label ai session)"

trap - EXIT
WAKE=1 cleanup
echo
if (( fails == 0 )); then echo "전부 통과"; else echo "${fails}건 실패"; fi
exit $(( fails > 0 ))
