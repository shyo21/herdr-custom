# In the shell brought back after a Herdr terminal is lost (reboot, logout, core crash), reopens the
# Claude Code or opencode conversation that was running there. ~/.claude/herdr-resume/herdr-resume.py
# keeps the records and makes the decisions. Runs only in the shell of a terminal a person sits at: a
# shell that reads this file without a tty, like the Bash tool's snapshot, skips it.
[[ -n $HC_TERMINAL_ID && -n $HC_TERMINAL_SOCKET && -t 0 && -t 1 ]] || return 0

_herdr_resume=$HOME/.claude/herdr-resume/herdr-resume.py
# The same data folder the Claude Code hook passes as CLAUDE_PLUGIN_DATA.
_herdr_resume_data=$HOME/.claude/herdr-resume/data
# Must follow the same path rule as flag() in herdr-resume.py.
_herdr_resume_flag=$_herdr_resume_data/herdr-resume/${HC_TERMINAL_SOCKET//\//%}-$HC_TERMINAL_ID

# Whether an ended agent's record is cleared depends on its exit code: 0 when the person quits it,
# 128 or more when a signal kills it during a shutdown. When the prompt's $? is not the agent's, the
# agent's code is kept in _herdr_resume_exit until the next command, so a prompt redrawn by an empty
# Enter decides with the same code. An agent tab the app opens runs zsh -lic '"$@"; exec "$0" -li';
# exec loses $?, so the code from just before exec reaches the new shell in an environment variable.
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

# Runs at every prompt and just before every command. The marker file holds the agent's pid; while
# that agent lives, hc is not called. Nested shells run it too: an agent ended there needs the same
# decision.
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
