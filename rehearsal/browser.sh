#!/usr/bin/env bash
# One agent-browser version through the commands the scripts use: browser.sh <binary> <name>
bin=$1 name=$2 base=http://127.0.0.1:8123
export AGENT_BROWSER_ARGS="--no-sandbox,--disable-gpu" AGENT_BROWSER_SESSION="r$name"
ab() { timeout 60 "$bin" --profile "/tmp/profile-$name" --executable-path "$(command -v google-chrome-stable)" --headed "$@"; }
say() { printf '%-26s| %s\n' "$1" "$(tr '\n' '~' <<<"$2" | sed -E 's/[0-9]+(\.[0-9]+)?ms/Nms/g; s/~+$//' | cut -c1-420)"; }
t() { local label=$1; shift; local o; o=$(ab "$@" 2>&1); local rc=$?; say "$label" "rc=$rc $o"; }
ref() { ab snapshot -i 2>/dev/null | grep -E "$1" | grep -oE 'ref=e[0-9]+' | head -1 | cut -d= -f2; }
out() { say "  page says" "$(ab eval 'document.querySelector("#out").innerText' 2>&1 | tail -1)"; }
t open open "$base/index.html"
t "wait networkidle" wait --load networkidle
say "get url --json" "$(ab get url --json 2>/dev/null | jq -r '.data.url // empty')"
t "get title" get title
t "get url" get url
t "snapshot -i" snapshot -i
t "fill by ref" fill "@$(ref 'Email')" "someone@example.com"
t "fill by selector" fill '#pw' 'not a secret'
t "select" select '#plan' Pro
t "check" check '#ok'
t "find role click --name" find role button click --name "Send form"; out
t "eval json" eval 'JSON.stringify([...document.querySelectorAll("input")].map(i => i.id))'
t "eval async fetch" eval '(async () => { const r = await fetch("/two.html"); return JSON.stringify({status: r.status}); })()'
t "eval webdriver" eval 'navigator.webdriver'
t "click opens a dialog" click "@$(ref 'Ask me')"
t "dialog status" dialog status
t "dialog accept" dialog accept; out
echo hello > /tmp/up.txt
t "upload hidden input" upload '#files' /tmp/up.txt; out
t "find text click" find text "Second page" click
t "wait --url" wait --url "**/two.html"
t "get url after click" get url
t "wait --text" wait --text "Second page here"
t back back
t "click new tab" find text "Page in a new tab" click
t "tab list" tab list
t "network requests" network requests
t "set viewport" set viewport 1600 1000
t "eval size" eval 'innerWidth + "x" + innerHeight'
t screenshot screenshot "/tmp/shot-$name.png"; say "  picture" "$(head -c4 "/tmp/shot-$name.png" | tail -c3)"
say "auth save" "$(printf 'not a secret' | ab auth save rehearsal --url "$base/index.html" --username someone --password-stdin 2>&1)"
t "auth show" auth show rehearsal
t "auth delete" auth delete rehearsal
t "still the same browser" eval 'history.length > 0 && location.pathname'
t "session list" session list
t close close
