#!/usr/bin/env bash
# Boots the image as the computer on the versions that run today, then on the new
# ones over the same home, as the deploy will.   rehearse.sh <image archive>
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
image=$(docker load -q < "$1" | sed 's/^Loaded image: //')
docker volume create home > /dev/null
boot() { # paseo claude codex
  docker rm -f pc > /dev/null 2>&1
  docker run -d --name pc --shm-size=1g --cap-drop ALL --security-opt no-new-privileges -v home:/home/rounak -v "$here:/rehearsal:ro" \
    -e AGENTFEST_PASEO_VERSION="$1" -e AGENTFEST_CLAUDE_CODE_VERSION="$2" -e AGENTFEST_CODEX_VERSION="$3" \
    -e PASEO_PASSWORD=rehearsal -e PASEO_LISTEN=127.0.0.1:6767 -e PASEO_RELAY_ENABLED=false -e PASEO_WEB_UI_ENABLED=false \
    -e PASEO_DICTATION_ENABLED=false -e PASEO_VOICE_MODE_ENABLED=false \
    -e AGENTFEST_PASEO_CLAUDE_DEFAULT_MODE=bypassPermissions -e AGENTFEST_PASEO_CODEX_DEFAULT_MODE=full-access "$image" > /dev/null
  local start=$SECONDS
  until docker exec pc curl -fsS -o /dev/null --max-time 4 http://127.0.0.1:6767/api/health 2> /dev/null; do
    [ $((SECONDS - start)) -lt 600 ] || { echo "NOT HEALTHY after 600 s"; docker logs --tail 80 pc; exit 1; }
    sleep 3
  done
  echo "Paseo $1 answered after $((SECONDS - start)) s"
  for _ in $(seq 60); do docker logs pc 2>&1 | grep -q 'apply-declared: schedule' && break; sleep 2; done
  docker logs pc 2>&1 | grep -E '^\[agentfest\]' | grep -vE 'known_hosts|Homebrew'
}
echo "::group::today: 0.21.5"; boot 0.21.5 2.1.354 0.179.0; docker exec pc bash /rehearsal/inside.sh; echo "::endgroup::"
echo "::group::upgraded: 0.22.4"; boot 0.22.4 2.1.358 0.180.0; docker exec pc bash /rehearsal/inside.sh; docker logs pc 2>&1 | grep -iE 'error|warn' | sort | uniq -c | sort -rn | head -20; echo "::endgroup::"
echo "::group::editor and shell"
docker exec pc bash -c 'timeout 60 nvim --headless "+lua vim.defer_fn(function() vim.cmd([[messages]]) vim.cmd([[qa!]]) end, 5000)" 2>&1 | tail -20; echo "nvim exit $?"; timeout 30 fish -lc "functions -q nvm; and echo nvm function loaded; fish_prompt; echo; type -t veans"; for f in codex-hook; do ls ~/.codex/hooks.json; done'
docker exec pc bash -c 'command -v festie-doctor > /dev/null && timeout 120 festie-doctor 2>&1 | tail -40'
echo "::endgroup::"
echo "::group::agent-browser, old and new"
docker exec pc bash -c 'cd /rehearsal/site && (python3 -m http.server 8123 > /tmp/http.log 2>&1 &) ; (Xvfb :99 -screen 0 1920x1080x24 -nolisten tcp > /tmp/xvfb.log 2>&1 &) ; npm install --silent --no-audit --no-fund --prefix /tmp/ab45 agent-browser@0.45.1; sleep 3; export DISPLAY=:99
  bash /rehearsal/browser.sh "$HOME/.npm-global/bin/agent-browser" old > /tmp/old.txt 2>&1; bash /rehearsal/browser.sh /tmp/ab45/node_modules/.bin/agent-browser new > /tmp/new.txt 2>&1
  echo "=== 0.37.0"; cat /tmp/old.txt; echo; echo "=== 0.45.1"; cat /tmp/new.txt; echo; echo "=== differences"; diff /tmp/old.txt /tmp/new.txt'
echo "::endgroup::"
exit 0
