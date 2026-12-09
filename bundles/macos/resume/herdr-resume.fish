# fish build of herdr-resume.zsh: in the shell brought back after a Herdr terminal is lost (reboot,
# logout, core crash), reopens the Claude Code or opencode conversation that was running there.
# ~/.claude/herdr-resume/herdr-resume.py keeps the records and makes the decisions. Sourced at the
# end of config.fish, after everything that sets up the environment. Runs only in the shell of a
# terminal a person sits at: a shell that reads this file without a tty skips it.
if test -z "$HC_TERMINAL_ID"; or test -z "$HC_TERMINAL_SOCKET"; or not isatty stdin; or not isatty stdout
    return 0
end
set -q _herdr_resume_loaded; and return 0
set -g _herdr_resume_loaded 1

set -g _herdr_resume $HOME/.claude/herdr-resume/herdr-resume.py
# The same data folder the Claude Code hook passes as CLAUDE_PLUGIN_DATA.
set -g _herdr_resume_data $HOME/.claude/herdr-resume/data
# Must follow the same path rule as flag() in herdr-resume.py.
set -g _herdr_resume_flag $_herdr_resume_data/herdr-resume/(string replace -a / % -- $HC_TERMINAL_SOCKET)-$HC_TERMINAL_ID
set -g _herdr_resume_first 1
# An agent tab's code, carried across exec by the handler at the end of this file. exec keeps the
# pid; a fish started under the agent has another one and drops it.
if set -q HERDR_RESUME_FISH_EXIT
    set -l carried (string split ' ' -- $HERDR_RESUME_FISH_EXIT)
    set -e HERDR_RESUME_FISH_EXIT
    test "$carried[1]" = "$fish_pid"; and set -g _herdr_resume_exit $carried[2]
end

# fish gives a job no process group of its own unless job control is full, both in config.fish and
# in a -c string. An agent the app's agent tab starts (fish -lic 'command $argv[2..]; ...') or the
# start step reopens would then not lead the terminal's foreground group, and herdr-resume.py would
# not take it for the terminal's agent when it records itself. In an agent tab, exec replaces this
# process after the agent, so the setting ends with it.
set -g _herdr_resume_command_mode
if string match -rq -- '^\S+\s+(-\S*c|--command)' (ps -o args= -p $fish_pid)
    status job-control full
    set _herdr_resume_command_mode 1
end

# Whether an ended agent's record is cleared depends on its exit code: 0 when the person quits it,
# 128 or more when a signal kills it during a shutdown. An agent the start step reopened, or an agent
# tab's agent, leaves its code in _herdr_resume_exit until the next command. A record found ended at
# a shell's first prompt with no code kept (an agent tab whose shell predates this file) is passed
# on as unknown (-), which keeps it until the next command.
function _herdr_resume_ended
    test -e $_herdr_resume_flag; or return 1
    set -l pid (cat $_herdr_resume_flag)
    not begin
        test "$pid" -gt 0 2>/dev/null; and kill -0 $pid 2>/dev/null
    end
end
function _herdr_resume_prompt --on-event fish_prompt
    set -l code $status
    set -l first $_herdr_resume_first
    set -e _herdr_resume_first
    _herdr_resume_ended; or return 0
    if set -q _herdr_resume_exit
        set code $_herdr_resume_exit
    else if test -n "$first"
        set code -
    end
    env CLAUDE_PLUGIN_DATA=$_herdr_resume_data python3 $_herdr_resume prompt $code
end
function _herdr_resume_command --on-event fish_preexec
    set -e _herdr_resume_exit
    _herdr_resume_ended; or return 0
    env CLAUDE_PLUGIN_DATA=$_herdr_resume_data python3 $_herdr_resume command
end

if test -e $_herdr_resume_flag
    set -l mode none
    status is-full-job-control; and set mode full
    status is-interactive-job-control; and set mode interactive
    status job-control full
    # eval keeps the terminal as the reopened agent's stdin, which `| source` would take away.
    set -l code (env CLAUDE_PLUGIN_DATA=$_herdr_resume_data python3 $_herdr_resume start $fish_pid fish)
    and eval (string join \n -- $code | string collect)
    status job-control $mode
end

# An agent tab runs fish -lic 'command $argv[2..]; exec $argv[1] -li', and fish runs no hook between
# the agent and exec. A process-exit handler does run there, and the last process to exit before
# exec is the agent. Registered last, so no process above leaves a value the agent would inherit.
if test -n "$_herdr_resume_command_mode"
    function _herdr_resume_exit_watch --on-process-exit 0
        set -gx HERDR_RESUME_FISH_EXIT "$fish_pid $argv[3]"
    end
end
