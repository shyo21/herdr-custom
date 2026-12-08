# bash build of herdr-resume.zsh: in the shell brought back after a Herdr terminal is lost (reboot,
# logout, core crash), reopens the Claude Code or opencode conversation that was running there.
# ~/.claude/herdr-resume/herdr-resume.py keeps the records and makes the decisions. Works with bash
# 3.2 (macOS) and later. Runs only in the shell of a terminal a person sits at: a shell that reads
# this file without a tty skips it.
#
# Sourced at the end of ~/.bashrc, and with the argument `login` at the end of the login file bash
# reads (~/.bash_profile, ~/.bash_login or ~/.profile): Herdr's terminals run login shells, which
# read only the login file, and a nested `bash` reads only ~/.bashrc. A second source in the same
# shell adds no hooks. A login shell reopens from the login file's line only, so the reopened agent
# gets the environment the whole login file sets up.
[[ -n ${HC_TERMINAL_ID-} && -n ${HC_TERMINAL_SOCKET-} && -t 0 && -t 1 ]] || return 0

if [[ -z ${_herdr_resume_loaded-} ]]; then
  _herdr_resume_loaded=1
  _herdr_resume=$HOME/.claude/herdr-resume/herdr-resume.py
  # The same data folder the Claude Code hook passes as CLAUDE_PLUGIN_DATA.
  _herdr_resume_data=$HOME/.claude/herdr-resume/data
  # Must follow the same path rule as flag() in herdr-resume.py.
  _herdr_resume_flag=$_herdr_resume_data/herdr-resume/${HC_TERMINAL_SOCKET//\//%}-$HC_TERMINAL_ID

  # Whether an ended agent's record is cleared depends on its exit code: 0 when the person quits
  # it, 128 or more when a signal kills it during a shutdown. When the prompt's $? is not the
  # agent's, the agent's code is kept in _herdr_resume_exit until the next command. An agent tab the
  # app opens runs bash -lic '"$@"; exec "$0" -li'; exec loses $?, so the code from just before exec
  # reaches the new shell in an environment variable.
  if [[ -n ${HERDR_RESUME_EXIT-} ]]; then
    _herdr_resume_exit=$HERDR_RESUME_EXIT
    unset HERDR_RESUME_EXIT
  fi

  _herdr_resume_ended() {
    [[ -e $_herdr_resume_flag ]] || return 1
    local pid
    pid=$(< "$_herdr_resume_flag")
    ! { (( pid > 0 )) && kill -0 "$pid" 2> /dev/null; }
  }
  # Returns the code it was called with, so what runs after it in PROMPT_COMMAND still sees $?.
  _herdr_resume_prompt() {
    local code=$?
    _herdr_resume_armed=
    if _herdr_resume_ended; then
      CLAUDE_PLUGIN_DATA=$_herdr_resume_data python3 "$_herdr_resume" prompt "${_herdr_resume_exit:-$code}"
    fi
    return $code
  }
  _herdr_resume_command() {
    unset _herdr_resume_exit
    _herdr_resume_ended || return 0
    CLAUDE_PLUGIN_DATA=$_herdr_resume_data python3 "$_herdr_resume" command
  }

  if [[ -n ${BASH_EXECUTION_STRING-} ]]; then
    # A shell started with a command string shows no prompt; it only hands its exit code on. The
    # export happens just before exec, so the agent the string ran never sees the variable. The
    # trailing `:` keeps the trap's status 0, which extdebug would read as "skip the command".
    trap '_herdr_resume_code=$?; [[ $BASH_COMMAND == exec\ * ]] && export HERDR_RESUME_EXIT=$_herdr_resume_code; :' DEBUG
  elif [[ -n ${bash_preexec_imported-}${__bp_imported-} ]]; then
    # bash-preexec owns PROMPT_COMMAND and the DEBUG trap, and hands each precmd function the
    # last command's $?.
    precmd_functions=(_herdr_resume_prompt "${precmd_functions[@]}")
    preexec_functions+=(_herdr_resume_command)
  else
    # bash has no pre-command hook: a DEBUG trap fires before every simple command, those
    # PROMPT_COMMAND runs included. The prompt hook runs first in PROMPT_COMMAND and disarms;
    # _herdr_resume_arm runs last and arms; the first trap while armed is the person's command,
    # unless it is the prompt hook itself, which is what an empty Enter runs.
    _herdr_resume_arm() {
      local code=$?
      _herdr_resume_armed=1
      return $code
    }
    _herdr_resume_debug() {
      [[ -n ${_herdr_resume_armed-} && $BASH_COMMAND != _herdr_resume_prompt ]] || return 0
      _herdr_resume_armed=
      _herdr_resume_command
      return 0
    }
    if [[ $(declare -p PROMPT_COMMAND 2> /dev/null) == "declare -a"* ]]; then
      PROMPT_COMMAND=(_herdr_resume_prompt "${PROMPT_COMMAND[@]}" _herdr_resume_arm)
    else
      PROMPT_COMMAND=_herdr_resume_prompt$'\n'${PROMPT_COMMAND:+$PROMPT_COMMAND$'\n'}_herdr_resume_arm
    fi
    if [[ -n $(trap -p DEBUG) ]]; then
      # Replacing it would break whatever set it; without the trap, a record kept after a signal
      # is not cleared by a later command and the agent reopens after the next reboot.
      printf '%s\n' "herdr-resume: 다른 DEBUG trap 이 있어 명령 실행 훅을 걸지 않았습니다: $(trap -p DEBUG)" >&2
    else
      trap '_herdr_resume_debug' DEBUG
    fi
  fi
fi

if [[ -z ${_herdr_resume_started-} && -e $_herdr_resume_flag ]] && { [[ ${1-} == login ]] || ! shopt -q login_shell; }; then
  _herdr_resume_started=1
  # While bash reads its startup files, a command gets no process group of its own until set -m,
  # whatever $- says; the reopened agent would then not lead the terminal's foreground group, and
  # herdr-resume.py would not take it for the terminal's agent when it records itself.
  _herdr_resume_code=$(CLAUDE_PLUGIN_DATA=$_herdr_resume_data python3 "$_herdr_resume" start $$ bash) &&
    { set -m; eval "$_herdr_resume_code"; }
  unset _herdr_resume_code
fi
