#!/usr/bin/env bash
# What the running computer says about itself.
v() { printf '%-14s %s\n' "$1" "$(timeout 60 "${@:2}" 2>&1 | grep -m1 -E '[0-9]+\.[0-9]+' | cut -c1-90)"; }
export PATH="$HOME/.npm-packages/bin:$PATH"
echo "--- versions"
v node node --version; v claude claude --version; v codex codex --version; v paseo paseo --version; v opencode opencode --version
v agy agy --version; v agent-browser agent-browser --version; v bw bw --version; v uv uv --version; v gh gh --version; v fish fish --version
v nvim nvim --version; v tmux tmux -V; v chrome google-chrome-stable --version; v kubectl kubectl version --client; v helm helm version
v kustomize kustomize version; v aws aws --version; v gcloud gcloud --version; v az az version; v git git --version; v atuin atuin --version
echo "--- Paseo"
paseo daemon status 2>&1 | head -30
paseo plugin ls 2>&1 | cut -c1-170; for _ in $(seq 25); do paseo provider ls > /tmp/providers 2>&1; grep -q loading /tmp/providers || break; sleep 3; done; cut -c1-110 /tmp/providers; paseo project ls 2>&1; paseo schedule ls 2>&1 | cut -c1-160
echo "--- a terminal"
paseo terminal create --cwd ~/personal --name rehearsal --json > /tmp/term.json 2> /tmp/term.err; t=$(jq -r '(if type == "array" then .[0] else . end) | .id // .terminalId // .terminal.id' /tmp/term.json); [ -n "$t" ] && [ "$t" != null ] || { echo "NO TERMINAL"; head -c 400 /tmp/term.json /tmp/term.err; }
sleep 3; paseo terminal send-keys "$t" 'echo terminal-$(math 40 + 2) || echo terminal-$((40+2))' Enter > /dev/null 2>&1; sleep 4; paseo terminal capture "$t" 2>&1 | grep -E 'terminal-42|rror' | head -3; paseo terminal kill "$t" 2>&1 | head -2
echo "--- Claude models"
paseo provider models claude --json 2>/dev/null | jq -r '(.models? // .)[] | [.id // .model, (.isDefault // .default // false | tostring), (.defaultThinkingOptionId // ([.thinkingOptions[]? | select(.isDefault) | .id] | first) // "-" | tostring)] | @tsv' 2>&1 | head -12
paseo provider models claude 2>&1 | head -5
echo "--- plugin errors"
for p in agent-mcp agent-context seamless-claude-accounts hopkins ink; do paseo plugin logs "$p" 2>&1 | grep -iE 'error|fail|not a function|cannot' | head -4 | sed "s/^/$p: /"; done
echo "--- editor and shell"
timeout 100 nvim --headless "+lua vim.defer_fn(function() vim.cmd([[messages]]) vim.cmd([[qa!]]) end, 20000)" 2>&1 | tail -c 600; echo; echo "nvim exit $?"
b=$(find ~/.local/share/nvim -name copilot-language-server -type f 2> /dev/null | tail -1); [ -n "$b" ] && { "$b" --version 2>&1 | tail -1 | cut -c1-200; }
timeout 30 fish -lc "functions -q nvm; and echo nvm function loaded; fish_prompt; echo; veans --version; abbr | count" 2>&1 | tail -14 | cut -c1-90
echo "--- set-up"; ls -d ~/.claude/skills/* 2> /dev/null | head -3; readlink ~/.local/state/home-manager/gcroots/current-home | cut -d- -f1 | tail -c 9; echo "${AGENTFEST_HOME_ACTIVATION##*/}" | cut -c1-8
timeout 100 festie-doctor 2>&1 | grep -E 'FAIL|failed' | head -12
