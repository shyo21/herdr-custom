#!/bin/bash
# agy's PreInvocation hook (~/.gemini/config/hooks.json): agy runs it before every model call, as
# its own child. It starts `herdr-resume.py mark agy` only when this agy's conversation is not the
# one last recorded for this terminal, so the usual call ends here with no other program started.
# Read first: an exit before agy has written its input would fail agy's write.
IFS= read -r -d '' input
[[ -n $HC_TERMINAL_ID && -n $HC_TERMINAL_SOCKET ]] || exit 0
data=$HOME/.claude/herdr-resume/data
# flag() in herdr-resume.py, with ".agy" after it; mark_agy() writes "<agy pid> <conversation>".
last=$data/herdr-resume/${HC_TERMINAL_SOCKET//\//%}-$HC_TERMINAL_ID.agy
id=${input#*\"rootConversationId\":\"}
id=${id%%\"*}
[[ -f $last && $(<"$last") == "$PPID $id" ]] && exit 0
CLAUDE_PLUGIN_DATA=$data exec python3 "$HOME/.claude/herdr-resume/herdr-resume.py" mark agy "$PPID" <<< "$input"
