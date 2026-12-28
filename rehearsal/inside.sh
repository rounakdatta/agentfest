#!/usr/bin/env bash
# What the running computer says about itself.
v() { printf '%-14s %s\n' "$1" "$(timeout 60 "${@:2}" 2>&1 | grep -m1 -E '[0-9]+\.[0-9]+' | cut -c1-90)"; }
echo "--- versions"
v node node --version; v claude claude --version; v codex codex --version; v paseo paseo --version; v opencode opencode --version
v agy agy --version; v agent-browser agent-browser --version; v bw bw --version; v uv uv --version; v gh gh --version; v fish fish --version
v nvim nvim --version; v tmux tmux -V; v chrome google-chrome-stable --version; v kubectl kubectl version --client; v helm helm version
v kustomize kustomize version; v aws aws --version; v gcloud gcloud --version; v az az version; v git git --version; v atuin atuin --version
echo "--- Paseo"
paseo daemon status 2>&1 | head -30
paseo plugin ls 2>&1; paseo provider ls 2>&1; paseo project ls 2>&1; paseo schedule ls 2>&1 | cut -c1-160
echo "--- Claude models"
paseo provider models claude --json 2>/dev/null | jq -r '(.models? // .)[] | [.id // .model, (.isDefault // .default // false | tostring), (.defaultThinkingOptionId // ([.thinkingOptions[]? | select(.isDefault) | .id] | first) // "-" | tostring)] | @tsv' 2>&1 | head -12
paseo provider models claude 2>&1 | head -14
echo "--- plugin errors"
for p in agent-mcp agent-context seamless-claude-accounts hopkins ink; do paseo plugin logs "$p" 2>&1 | grep -iE 'error|fail|not a function|cannot' | head -4 | sed "s/^/$p: /"; done
