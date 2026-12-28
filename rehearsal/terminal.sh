#!/usr/bin/env bash
# A real terminal: open, type, read back, close.
echo "--- a terminal"
paseo terminal create --cwd ~/personal --name rehearsal --json > /tmp/term.json 2> /tmp/term.err; t=$(jq -r '(if type == "array" then .[0] else . end) | .id // .terminalId // .terminal.id' /tmp/term.json)
{ [ -n "$t" ] && [ "$t" != null ]; } || { echo "NO TERMINAL"; head -c 400 /tmp/term.json /tmp/term.err; }
sleep 5; paseo terminal send-keys "$t" 'expr 40 + 2; tty; echo $SHELL' Enter > /dev/null 2>&1; sleep 4; paseo terminal capture "$t" 2>&1 | grep -v "^ *$" | tail -12; paseo terminal kill "$t" 2>&1 | head -2
