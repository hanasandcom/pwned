#!/bin/sh
set -eu

repo_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd "$repo_dir"

test "$(git branch --show-current)" = main || {
    echo "Deploy Pwned from main only." >&2
    exit 1
}
git diff --quiet && git diff --cached --quiet || {
    echo "Deploy Pwned only when tracked files are clean." >&2
    exit 1
}
git pull --ff-only ssh://git@git.hanasand.com/hanasandcom/pwned.git main

PWNED_DATA_DIR=${PWNED_DATA_DIR:-$repo_dir/hashes}
export PWNED_DATA_DIR
test -s "$PWNED_DATA_DIR/master.pwnidx" || {
    echo "The production master index is missing." >&2
    exit 1
}
test -s "$PWNED_DATA_DIR/deduplicated/sources.pwnidx" || {
    echo "The production source overlay is missing." >&2
    exit 1
}
if ! docker network inspect pwned-private >/dev/null 2>&1; then
    PWNED_NETWORK_SUBNET=${PWNED_NETWORK_SUBNET:-10.250.2.0/24}
    docker network create --driver bridge --internal --subnet "$PWNED_NETWORK_SUBNET" pwned-private >/dev/null
fi
docker compose --project-name pwned -f compose.prefix.yml config --quiet
docker compose --project-name pwned -f compose.prefix.yml up -d --wait pwned

docker exec pwned python3 -c 'import urllib.request; response=urllib.request.urlopen("http://127.0.0.1:8099/health", timeout=5); assert response.read()==b"{\"ok\":true}"'
docker exec pwned python3 -c 'import urllib.request; response=urllib.request.urlopen("http://127.0.0.1:8099/range/5BAA6", timeout=15); assert response.headers.get_content_type()=="application/vnd.hanasand.pwned-prefix"'

echo "Standalone Pwned service deployed and its health and range endpoints passed."
