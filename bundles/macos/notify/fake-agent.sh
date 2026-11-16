#!/bin/bash
# Test helper: pretends to be an agent that works for a few seconds, then
# finishes. Herdr treats a program that reports OSC 7501 status as an agent.
# Usage: hc run --bg --no-parent --no-notify --name notify-test --label herdr.space=<space id> bash /full/path/fake-agent.sh [seconds]
secs=${1:-6}
printf '\033]7501;state=working:title=notify test\007'; echo working; sleep "$secs"
printf '\033]7501;state=idle:title=notify test\007'; echo finished; sleep 600
