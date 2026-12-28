#!/usr/bin/env bash
# Today's published image with chats caught in the middle of an answer, then the new
# image over the same home, then back again.   rehearse.sh <image archive>
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
old=ghcr.io/rounakdatta/agentfest:0.2.35
docker pull -q "$old" & new=$(docker load -q < "$1" | sed 's/^Loaded image: //'); wait
python3 "$here/mock.py" > /tmp/mock.txt 2>&1 &
docker volume create home > /dev/null
ex() { docker exec pc "$@"; }
# The private skills repo needs a key; an empty one in its place lets the set-up finish.
docker run --rm --entrypoint bash -v home:/home/rounak "$old" -c '
  set -e; cd "$(mktemp -d)"; git init -q -b main .; mkdir stand-in; printf -- "---\nname: stand-in\ndescription: nothing\n---\nNothing.\n" > stand-in/SKILL.md
  git add .; git -c user.name=r -c user.email=r@example.com -c commit.gpgsign=false commit -qm x; mkdir -p ~/.cache
  git clone -q --bare . ~/.cache/smith-origin.git; git clone -q ~/.cache/smith-origin.git ~/.cache/agent-smith' || echo "STAND-IN FAILED"
boot() { # image paseo claude codex
  docker rm -f pc > /dev/null 2>&1
  docker run -d --name pc --shm-size=1g --cap-drop ALL --security-opt no-new-privileges -v home:/home/rounak -v "$here:/rehearsal:ro" \
    -v "$here/codex.toml:/etc/codex/config.toml:ro" --add-host host.docker.internal:host-gateway \
    -e ANTHROPIC_BASE_URL=http://host.docker.internal:9009 -e ANTHROPIC_API_KEY=mock -e MOCK_KEY=mock \
    -e AGENTFEST_PASEO_VERSION="$2" -e AGENTFEST_CLAUDE_CODE_VERSION="$3" -e AGENTFEST_CODEX_VERSION="$4" \
    -e PASEO_PASSWORD=rehearsal -e PASEO_LISTEN=127.0.0.1:6767 -e PASEO_RELAY_ENABLED=false -e PASEO_WEB_UI_ENABLED=false \
    -e PASEO_DICTATION_ENABLED=false -e PASEO_VOICE_MODE_ENABLED=false \
    -e AGENTFEST_PASEO_CLAUDE_DEFAULT_MODE=bypassPermissions -e AGENTFEST_PASEO_CODEX_DEFAULT_MODE=full-access "$1" > /dev/null
  local start=$SECONDS
  until ex curl -fsS -o /dev/null --max-time 4 http://127.0.0.1:6767/api/health 2> /dev/null; do
    [ $((SECONDS - start)) -lt 420 ] || { echo "NOT HEALTHY after 420 s"; docker logs --tail 80 pc; exit 1; }
    sleep 3
  done
  echo "Paseo $2 answered after $((SECONDS - start)) s"
  for _ in $(seq 60); do docker logs pc 2>&1 | grep -q 'apply-declared: schedule' && break; sleep 2; done
  docker logs pc 2>&1 | grep -B14 'activation FAILED' | cut -c1-220
  docker logs pc 2>&1 | grep -E '^\[agentfest\]|^(ERROR|error|WARN)|npm (error|ERR)|agent toolchain|not valid|could not' | grep -vE 'known_hosts|Homebrew' | cut -c1-220
}
halt() { local s=$SECONDS; docker stop -t 60 pc > /dev/null; echo "stopped after $((SECONDS - s)) s, exit $(docker inspect -f '{{.State.ExitCode}}' pc)"; }
group() { echo "::group::$1"; }; end() { echo "::endgroup::"; }

group "today: 0.2.35"; boot "$old" 0.21.5 2.1.354 0.179.0; ex bash /rehearsal/inside.sh; end
group "today: chats"; ex bash /rehearsal/chats.sh start; end
group "upgraded: 0.2.37"; halt; curl -fsS localhost:9009/fast; boot "$new" 0.22.4 2.1.358 0.180.0; ex bash /rehearsal/chats.sh after new; ex bash /rehearsal/inside.sh
echo "--- warnings and errors in Paseo's log"; docker logs pc 2>&1 | grep -E '"level":(4|5|6)0' | jq -r '[.level, .module, (.err.message // ""), .msg] | @tsv' 2> /dev/null | cut -c1-200 | sort | uniq -c | sort -rn | head -25; end
group "what the chats asked"; curl -fsS localhost:9009/log | cut -c1-420; end
group "tool servers"; ex bash -c 'mkdir -p /tmp/stub; printf "#!/bin/sh\necho dummy\n" > /tmp/stub/pass; chmod +x /tmp/stub/pass; export PATH=/tmp/stub:$PATH
  for d in personal work; do for s in $(jq -r ".mcpServers | to_entries[] | select(.value.command) | .key" ~/$d/.mcp.json); do node /rehearsal/mcp-start.mjs ~/$d "$s" 2>&1 | tail -3 & done; done; wait'; end
group "back to 0.2.35"; halt; boot "$old" 0.21.5 2.1.354 0.179.0; ex bash /rehearsal/chats.sh after back; ex paseo plugin ls 2>&1 | cut -c1-160; end
exit 0
