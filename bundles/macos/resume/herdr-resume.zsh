# Herdr 터미널을 잃은 뒤(재부팅·로그아웃·코어 비정상 종료) 되살아난 셸에서, 그때 돌던
# Claude Code·opencode 대화를 다시 연다. 기록과 판단은 ~/.claude/herdr-resume/herdr-resume.py 가 한다.
# 사람이 앞에 있는 터미널의 셸에서만 돈다. Bash 도구 스냅샷처럼 tty 없이 이 파일을 읽는 셸은 건너뛴다.
[[ -n $HC_TERMINAL_ID && -n $HC_TERMINAL_SOCKET && -t 0 && -t 1 ]] || return 0

_herdr_resume=$HOME/.claude/herdr-resume/herdr-resume.py
# Claude Code 훅이 CLAUDE_PLUGIN_DATA 로 넘기는 데이터 폴더와 같은 자리다.
_herdr_resume_data=$HOME/.claude/herdr-resume/data
# 경로 규칙은 herdr-resume.py 의 flag() 와 같아야 한다.
_herdr_resume_flag=$_herdr_resume_data/herdr-resume/${HC_TERMINAL_SOCKET//\//%}-$HC_TERMINAL_ID

# 끝난 에이전트의 기록을 지울지는 그 종료 코드로 가린다. 사람이 끝내면 0 이고, 종료 중에 신호로
# 죽으면 128 이상이다. 프롬프트의 $? 가 에이전트의 것이 아닐 때는 그 코드를 _herdr_resume_exit 에
# 받아 두고, 빈 Enter 로 프롬프트가 다시 떠도 같은 코드로 가리도록 다음 명령 때까지 둔다.
# 앱이 연 에이전트 탭은 zsh -lic '"$@"; exec "$0" -li' 로 돈다. exec 하면 $? 가 사라지므로
# exec 직전의 코드를 환경 변수로 새 셸에 넘긴다.
if [[ -n ${HERDR_RESUME_EXIT-} ]]; then
  _herdr_resume_exit=$HERDR_RESUME_EXIT
  unset HERDR_RESUME_EXIT
fi
if [[ -n $ZSH_EXECUTION_STRING ]]; then
  TRAPDEBUG() {
    local code=$?
    [[ $ZSH_DEBUG_CMD == exec\ * ]] && export HERDR_RESUME_EXIT=$code
    return 0
  }
fi

# 프롬프트마다, 그리고 명령을 실행하기 직전마다 돈다. 마커 파일에는 에이전트 pid 가 있고, 그
# 에이전트가 살아 있으면 hc 를 부르지 않는다. 중첩 셸도 같다. 거기서 끝난 에이전트의 기록도 가려야 한다.
_herdr_resume_ended() {
  [[ -e $_herdr_resume_flag ]] || return 1
  local pid=$(<$_herdr_resume_flag)
  ! { (( pid > 0 )) && kill -0 $pid 2>/dev/null }
}
_herdr_resume_prompt() {
  local code=$?
  _herdr_resume_ended || return 0
  CLAUDE_PLUGIN_DATA=$_herdr_resume_data python3 $_herdr_resume prompt ${_herdr_resume_exit:-$code}
}
_herdr_resume_command() {
  unset _herdr_resume_exit
  _herdr_resume_ended || return 0
  CLAUDE_PLUGIN_DATA=$_herdr_resume_data python3 $_herdr_resume command
}
autoload -Uz add-zsh-hook
add-zsh-hook precmd _herdr_resume_prompt
add-zsh-hook preexec _herdr_resume_command

if [[ -e $_herdr_resume_flag ]]; then
  _herdr_resume_code=$(CLAUDE_PLUGIN_DATA=$_herdr_resume_data python3 $_herdr_resume start $$) &&
    eval "$_herdr_resume_code"
  unset _herdr_resume_code
fi
