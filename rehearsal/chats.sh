#!/usr/bin/env bash
# chats.sh start: two finished chats and three caught in the middle.   chats.sh after: how they are now.
new() { timeout 100 paseo run --cwd ~/personal --provider "$2" --title "$1" "${@:4}" "$3" > "/tmp/run-$1.txt" 2>&1 || { echo "$1 did not start"; tail -3 "/tmp/run-$1.txt"; }; }
list() { paseo ls -a -g --json 2> /dev/null | jq -r '.[] | [.name, .provider, .status, .thinking, .id] | @tsv'; }
id() { list | awk -F'\t' -v n="$1" '$1 == n { print $5 }'; }
tail_of() { timeout 60 paseo logs "$(id "$1")" --tail "${2:-6}" 2>&1 | cut -c1-260 | sed 's/^/    /'; }
asked() { curl -fsS http://host.docker.internal:9009/log | grep -c "$1.*last: '$2"; }
if [ "$1" = start ]; then
  new done-claude claude "Say hello"; new done-codex codex "Say hello"
  new slow-claude claude "SLOW please" --no-wait; new tool-claude claude "TOOL please" --no-wait; new slow-codex codex "SLOW please" --no-wait
  for _ in $(seq 40); do [ "$(asked claude-cli SLOW)" -gt 0 ] && [ "$(asked claude-cli TOOL)" -gt 0 ] && [ "$(asked codex SLOW)" -gt 0 ] && break; sleep 3; done
  sleep 12; list; pgrep -af 'sleep 500' | head -2; for c in done-claude done-codex slow-claude tool-claude slow-codex; do echo "$c"; tail_of $c 3; done
else
  for _ in $(seq 40); do list | cut -f3 | grep -qE 'running|initializing' || break; sleep 3; done
  echo "--- chats after the restart"; list; for c in slow-claude tool-claude slow-codex; do echo "$c"; tail_of $c 8; done
  echo "--- a new message to each"
  for c in done-claude done-codex slow-claude tool-claude slow-codex; do timeout 100 paseo send "$(id $c)" "Hello again on $(paseo --version 2> /dev/null)" < /dev/null > /tmp/send.txt 2>&1; echo "$c: exit $?"; tail_of $c 2; done
  new "fresh-claude-$2" claude "Fresh hello"; new "fresh-codex-$2" codex "Fresh hello"; list
fi
