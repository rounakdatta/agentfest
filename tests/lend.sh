#!/usr/bin/env bash
# Starts the image as the two computers, home and the work computer, and lets dotfiles' `lend`
# connect them: over the real sshd, with both real profiles, and throwaway passwords and notes.
#   tests/lend.sh <image archive>
set -euo pipefail
image=$(docker load -q < "$1" | sed 's/^Loaded image: //')
keys=$(mktemp -d)
for key in lend door_host_key; do ssh-keygen -q -t ed25519 -N '' -C '' -f "$keys/$key"; done
chmod -R a+rX "$keys"  # (the containers' user is another one)

docker network create two > /dev/null
# As in the chart: an empty home and /tmp of its own, and no root anywhere.
start() {
  docker run -d --network two --tmpfs /home/rounak:exec,mode=1777 --tmpfs /tmp:exec,mode=1777 --cap-drop ALL \
    --security-opt no-new-privileges -v "$keys:/run/secrets/agentfest:ro" "$@" > /dev/null
}
# shellcheck disable=SC2016  # (here and below: it expands in the container)
work() {
  start --name work -e AGENTFEST_DOOR_KEY="$(cat "$keys/lend.pub")" "$image" bash -c '
    mkdir -p ~/.local/state/nix/profiles
    for p in /nix/store/*-home-manager-generation; do
      [ ! -e "$p/home-path/bin/lend-notes" ] || ln -s "$p" ~/.local/state/nix/profiles/home-manager
    done
    exec /nix/store/*-agentfest-door/bin/agentfest-door'
}
work
# shellcheck disable=SC2016
start --name home -e LEND_TO=rounak@work:2222 -e LEND_HOST_KEY="$(cut -d' ' -f1,2 "$keys/door_host_key.pub")" -e LEND_KEY=/run/secrets/agentfest/lend -e LEND_KEPT=/tmp/kept "$image" bash -c '
  set -e
  mkdir -p ~/.local/state/nix/profiles ~/.config ~/.claude/projects/-home-rounak-{work,personal}/memory
  ln -s "$AGENTFEST_HOME_ACTIVATION" ~/.local/state/nix/profiles/home-manager
  jq "{paseo}" "$AGENTFEST_HOME_ACTIVATION/home-files/.config/lend.json" > ~/.config/lend.json  # (its other settings are about browsers and a disk, and neither is here)
  gpg --batch --quiet --passphrase "" --quick-gen-key throwaway@example.com default default never
  pass init throwaway@example.com
  echo of-work | pass insert -m work/token; echo of-the-bank | pass insert -m bank/main; echo bank | pass insert -m lend/never
  for d in work personal; do echo "from home" > ~/.claude/projects/-home-rounak-$d/memory/home.md; done
  exec lend run'

on() { docker exec "$1" bash -c "$2"; }
on work 'mkdir -p ~/work/plan ~/.codex && git init -q ~/work/plan && echo only-here > ~/work/plan/a && echo signed-in > ~/.codex/auth.json'
bad=0
check() {  # what it shows, and a command that comes true within two minutes
  for _ in $(seq 120); do if eval "$2" > /dev/null 2>&1; then echo "ok   $1"; return; fi; sleep 1; done
  echo "BAD  $1"; bad=1
}
note=.claude/projects/-home-rounak
check "a password goes over" "[ \"\$(on work 'pass show work/token')\" = of-work ]"
check "one that stays home does not, nor its name" "! on work 'pass show bank/main' && ! on work 'pass ls' | grep -i bank"
check "notes come over" "on work 'cat ~/$note-work/memory/home.md && cat ~/$note-personal/memory/home.md'"
on work "for d in work personal; do echo 'from there' > ~/$note-\$d/memory/there.md; done"
check "those on work come back" "on home 'cat ~/$note-work/memory/there.md'"
check "personal ones don't" "! on home 'cat ~/$note-personal/memory/there.md'"
check "work that exists only there is copied" "on home 'cd ~/.local/share/lend/from-there/.local/share/lend/spare && test -s work%2Fplan.bundle && test -s work%2Fplan.json'"
docker exec -d work node -e 'require("http").createServer((_, r) => r.end("of the Paseo there")).listen(6767, "127.0.0.1")'
# shellcheck disable=SC2016
ask='printf "GET / HTTP/1.0\r\n\r\n" | timeout 20 ssh -F "$AGENTFEST_HOME_ACTIVATION/home-files/.ssh/config" -o BatchMode=yes -W'
check "home gets to the Paseo there, by the name that Paseo has for the door" "on home '$ask 127.0.0.1:6767 puffin-door' | grep 'of the Paseo there'"
check "and to nothing else there" "! on home '$ask 127.0.0.1:2222 puffin-door' | grep SSH"
docker kill home > /dev/null; docker start home > /dev/null  # (its connection still stands at the door, for half a minute)
check "home was killed and starts anew: it is back by itself" "[ \"\$(on work 'timeout 20 pass show work/token')\" = of-work ]"
check "all that changed there comes home when asked" "on home 'lend now && grep -q signed-in ~/.local/share/lend/moving/.codex/auth.json'"
docker rm -f work > /dev/null; work
check "a new work computer is signed in like the one before it" "[ \"\$(on work 'cat ~/.codex/auth.json')\" = signed-in ]"
check "and has its work again" "[ \"\$(on work 'cat ~/work/plan/a')\" = only-here ]"
docker stop -t 5 home > /dev/null
check "nothing is lent once home hangs up" "! on work 'pass show work/token' && ! on work 'cat ~/.password-store'"

[ $bad = 0 ] || { docker logs home; docker logs work; }
docker rm -f home work > /dev/null; docker network rm two > /dev/null; rm -r "$keys"
exit $bad
