#!/usr/bin/env bash
# chats.sh start: two finished chats and three caught in the middle.   chats.sh after: how they are now.
ids=~/rehearsal-ids
new() { # name provider prompt [flags]
  local id; id=$(timeout 90 paseo run --cwd ~/personal --provider "$2" --title "$1" "${@:4}" --json "$3" 2>&1 | jq -r '.agentId // .id // empty' 2> /dev/null | head -1)
  echo "$1 $id"; }
list() { paseo ls -a -g --json 2>/dev/null | jq -r '.[] | [(.title // .name), .provider, .status, (.mode // .currentModeId // "-"), (.thinking // .thinkingOptionId // "-")] | @tsv'; }
tail_of() { timeout 60 paseo logs "$1" --tail 5 2>&1 | cut -c1-230 | sed 's/^/    /'; }
if [ "$1" = start ]; then
  { new done-claude claude "Say hello"; new done-codex codex "Say hello"
    new slow-claude claude "SLOW please" --no-wait; new tool-claude claude "TOOL please" --no-wait; new slow-codex codex "SLOW please" --no-wait; } > $ids
  sleep 20; cat $ids; echo "--- now"; list
  while read -r name id; do echo "$name"; tail_of "$id"; done < $ids
  paseo ls -a -g --json 2> /dev/null | jq -c '.[0] | keys'
else
  for _ in $(seq 40); do list | grep -qE 'running|initializing' || break; sleep 3; done
  echo "--- chats after the restart"; list
  while read -r name id; do echo "$name"; tail_of "$id"; done < $ids
  echo "--- a new message to each"
  while read -r name id; do timeout 100 paseo send "$id" "Hello again on $(paseo --version 2> /dev/null)" < /dev/null > /tmp/send.txt 2>&1; echo "$name: exit $?"; tail_of "$id" | tail -3; done < $ids
  new "fresh-claude" claude "Fresh hello"; new "fresh-codex" codex "Fresh hello"; list
fi
