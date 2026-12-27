#!/usr/bin/env bash
# Starts the image as two workers and a client, and runs dotfiles' own tests of
# `offload` between them: over the real sshd, with the real profile.
#   tests/worker.sh <image archive> <dotfiles checkout>
set -euo pipefail
image=$(docker load -q < "$1" | sed 's/^Loaded image: //')
offload=$2/configs/offload
keys=$(mktemp -d)
ssh-keygen -q -t ed25519 -N '' -C '' -f "$keys/client"
ssh-keygen -q -t ed25519 -N '' -C '' -f "$keys/host_key"
printf '{"workers": "workers:2222", "hostKey": "%s", "key": "~/client", "keepHere": ["~/work"]}' "$(cut -d' ' -f1,2 "$keys/host_key.pub")" > "$keys/offload.json"
chmod -R a+rX "$keys"  # (the containers' user is another one)

docker network create workers > /dev/null
# As in the chart: an empty home and /tmp of its own, and no root anywhere.
run() { docker run --network workers --mount type=tmpfs,dst=/home/rounak,tmpfs-mode=1777 --mount type=tmpfs,dst=/tmp --cap-drop ALL --security-opt no-new-privileges "$@"; }
for name in red blue; do
  run -d --name "$name" --network-alias workers -v "$keys:/run/secrets/agentfest-worker:ro" \
    -e OFFLOAD_NAME="$name" -e AGENTFEST_WORKER_KEY="$(cat "$keys/client.pub")" "$image" agentfest-worker > /dev/null
done
# shellcheck disable=SC2016  # (expands in the container)
run --rm -v "$keys:/keys:ro" -v "$offload:/src:ro" -e LIVE=offload "$image" bash -c '
  mkdir -p ~/.config ~/.local/state/nix/profiles && ln -s "$AGENTFEST_HOME_ACTIVATION" ~/.local/state/nix/profiles/home-manager
  cp /keys/offload.json ~/.config/ && install -m 600 /keys/client ~/client
  offload --status && python3 /src/test_offload.py -v' && ok=0 || { ok=$?; docker logs red; }
docker rm -f red blue > /dev/null; docker network rm workers > /dev/null; rm -r "$keys"
exit "$ok"
