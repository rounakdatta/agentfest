#!/usr/bin/env bash
# Today's published image with chats caught in the middle of an answer, then the new
# image over the same home, then back again.   rehearse.sh <image archive>
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
old=ghcr.io/rounakdatta/agentfest:0.2.35
docker pull -q "$old" & new=$(docker load -q < "$1" | sed 's/^Loaded image: //'); wait
python3 "$here/mock.py" > /tmp/mock.txt 2>&1 &
docker volume create home > /dev/null
run() { docker run "$@"; }
in() { docker exec pc "$@"; }
# The private skills repo needs a key; an empty one in its place lets the set-up finish.
docker run --rm --entrypoint bash -v home:/home/rounak "$old" -c '
  set -e; cd "$(mktemp -d)"; git init -q -b main .; mkdir stand-in; printf -- "---\nname: stand-in\ndescription: nothing\n---\nNothing.\n" > stand-in/SKILL.md
  git add .; git -c user.name=r -c user.email=r@example.com -c commit.gpgsign=false commit -qm x; mkdir -p ~/.cache
  git clone -q --bare . ~/.cache/smith-origin.git; git clone -q ~/.cache/smith-origin.git ~/.cache/agent-smith' || echo "STAND-IN FAILED"
boot() { # image paseo claude codex
  docker stop -t 60 pc > /dev/null 2>&1; docker rm -f pc > /dev/null 2>&1
  run -d --name pc --shm-size=1g --cap-drop ALL --security-opt no-new-privileges -v home:/home/rounak -v "$here:/rehearsal:ro" \
    -v "$here/codex.toml:/etc/codex/config.toml:ro" --add-host host.docker.internal:host-gateway \
    -e ANTHROPIC_BASE_URL=http://host.docker.internal:9009 -e ANTHROPIC_API_KEY=mock -e MOCK_KEY=mock \
    -e AGENTFEST_PASEO_VERSION="$2" -e AGENTFEST_CLAUDE_CODE_VERSION="$3" -e AGENTFEST_CODEX_VERSION="$4" \
    -e PASEO_PASSWORD=rehearsal -e PASEO_LISTEN=127.0.0.1:6767 -e PASEO_RELAY_ENABLED=false -e PASEO_WEB_UI_ENABLED=false \
    -e PASEO_DICTATION_ENABLED=false -e PASEO_VOICE_MODE_ENABLED=false \
    -e AGENTFEST_PASEO_CLAUDE_DEFAULT_MODE=bypassPermissions -e AGENTFEST_PASEO_CODEX_DEFAULT_MODE=full-access "$1" > /dev/null
  local start=$SECONDS
  until in curl -fsS -o /dev/null --max-time 4 http://127.0.0.1:6767/api/health 2> /dev/null; do
    [ $((SECONDS - start)) -lt 420 ] || { echo "NOT HEALTHY after 420 s"; docker logs --tail 80 pc; exit 1; }
    sleep 3
  done
  echo "Paseo $2 answered after $((SECONDS - start)) s"
  for _ in $(seq 60); do docker logs pc 2>&1 | grep -q 'apply-declared: schedule' && break; sleep 2; done
  docker logs pc 2>&1 | grep -E '^\[agentfest\]|^(ERROR|error|WARN)|npm (error|ERR)|agent toolchain|not valid|could not' | grep -vE 'known_hosts|Homebrew' | cut -c1-220
}
group() { echo "::group::$1"; }; end() { echo "::endgroup::"; }

group "today: 0.2.35"; boot "$old" 0.21.5 2.1.354 0.179.0; in bash /rehearsal/inside.sh; end
group "today: chats"; in bash /rehearsal/chats.sh start; end
group "upgraded: 0.2.37"; curl -fsS localhost:9009/fast; boot "$new" 0.22.4 2.1.358 0.180.0; in bash /rehearsal/chats.sh after; in bash /rehearsal/inside.sh
echo "--- warnings and errors in Paseo's log"; docker logs pc 2>&1 | grep -E '"level":(4|5|6)0' | jq -r '[.level, .module, (.err.message // ""), .msg] | @tsv' 2> /dev/null | cut -c1-200 | sort | uniq -c | sort -rn | head -25; end
group "what the chats asked"; curl -fsS localhost:9009/log | cut -c1-420; end
group "tool servers"; in bash -c 'mkdir -p /tmp/stub; printf "#!/bin/sh\necho dummy\n" > /tmp/stub/pass; chmod +x /tmp/stub/pass; export PATH=/tmp/stub:$PATH
  for d in personal work; do for s in $(jq -r ".mcpServers | to_entries[] | select(.value.command) | .key" ~/$d/.mcp.json); do
    ( cd ~/$d; mapfile -t c < <(jq -r --arg s "$s" ".mcpServers[\$s] | .command, (.args // [])[] | @base64" .mcp.json | while read -r l; do base64 -d <<< "$l" | tr "\n" " "; echo; done); node /rehearsal/mcp-start.mjs "$d/$s" "${c[@]}" 2>&1 | tail -3 ) & done; done; wait'; end
group "agent-browser, old and new"
in bash -c 'cd /rehearsal/site && (python3 -m http.server 8123 > /tmp/http.log 2>&1 &) ; (Xvfb :99 -screen 0 1920x1080x24 -nolisten tcp > /tmp/xvfb.log 2>&1 &)
  npm install --silent --no-audit --no-fund --prefix /tmp/ab37 agent-browser@0.37.0 & npm install --silent --no-audit --no-fund --prefix /tmp/ab45 agent-browser@0.45.1 & wait; sleep 3; export DISPLAY=:99
  bash /rehearsal/browser.sh /tmp/ab37/node_modules/.bin/agent-browser old > /tmp/old.txt 2>&1; bash /rehearsal/browser.sh /tmp/ab45/node_modules/.bin/agent-browser new > /tmp/new.txt 2>&1
  echo "=== 0.37.0"; cat /tmp/old.txt; echo; echo "=== differences (< old, > new)"; diff /tmp/old.txt /tmp/new.txt'; end
group "back to 0.2.35"; boot "$old" 0.21.5 2.1.354 0.179.0; in bash /rehearsal/chats.sh after; in paseo plugin ls 2>&1 | cut -c1-160; end
exit 0
