#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

usage() {
    echo 'Вызов: bash scripts/release.sh preview latest [SHA] | preview ВЕРСИЯ | promote ВЕРСИЯ | deploy ВЕРСИЯ' >&2
    exit 2
}

action=${1:-}
tag=${2:-}
case "$action" in
    preview|promote|deploy) ;;
    *) usage ;;
esac
if [[ "$action" = preview && "$tag" = latest && $# -le 3 ]]; then
    expected=${3:-$(git rev-parse HEAD)}
    [[ "$expected" =~ ^[0-9a-f]{40}$ ]] || usage
else
    [[ $# = 2 && "$tag" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || usage
    expected=$tag
fi

source_image="localhost:8081/docker/spqrty/pipeline-lab:$tag"
staging_image="localhost:8081/docker-staging-local/pipeline-lab:$tag"
compose=(docker compose -f docker-compose.deploy.yml)
export APP_VERSION="$tag"

check_app() {
    local url="$1" health index
    health=$(curl -fsS --retry 15 --retry-delay 1 --retry-all-errors --max-time 3 "$url/health")
    index=$(curl -fsS --max-time 3 "$url/")
    printf '%s/health -> %s\n%s/ -> %s\n' "$url" "$health" "$url" "$index"
    python3 - "$expected" "$health" "$index" <<'PY'
import json
import sys

version, health, index = sys.argv[1:]
if json.loads(health) != {"status": "ok"}:
    sys.exit("Ошибка проверки /health")
actual = json.loads(index).get("version")
if actual != version:
    sys.exit(f"Получена версия {actual}, ожидалась {version}")
PY
}

promote() {
    docker pull --platform linux/amd64 "$source_image"
    docker tag "$source_image" "$staging_image"
    docker push "$staging_image"
    docker pull --platform linux/amd64 "$staging_image"

    # Для проверки staging выбираем свободный порт, не останавливая текущую версию.
    candidate=$(docker run --rm -d --platform linux/amd64 -p 127.0.0.1::8000 "$staging_image")
    trap 'docker rm -f "$candidate" >/dev/null' EXIT
    check_app "http://$(docker port "$candidate" 8000/tcp)"
    docker rm -f "$candidate" >/dev/null
    trap - EXIT

    jf rt docker-promote pipeline-lab docker-staging-local docker-release-local \
        --source-tag="$tag" --copy=true --server-id=pipeline-lab
    jf rt s "docker-release-local/pipeline-lab/$tag/*" --server-id=pipeline-lab
}

run() {
    SECONDS=0
    echo "$action $tag"
    if previous=$(curl -fs --max-time 2 http://localhost:8080/); then
        echo "До переключения: $previous"
    fi
    case "$action" in
        preview)
            printf 'services:\n  app:\n    image: %s\n' "$source_image" > artifacts/preview.yml
            compose+=(-f artifacts/preview.yml)
            ;;
        promote) promote ;;
    esac

    "${compose[@]}" pull app
    "${compose[@]}" up -d --wait --wait-timeout 60 app
    "${compose[@]}" ps
    check_app http://localhost:8080
    if [[ "$action" = promote ]]; then
        staging_id=$(docker image inspect -f '{{.Id}}' "$staging_image")
        running_id=$(docker inspect -f '{{.Image}}' "$("${compose[@]}" ps -q app)")
        [[ "$staging_id" = "$running_id" ]] || { echo "Образ отличается от staging" >&2; exit 1; }
        echo "ID образа в staging и после деплоя: $running_id"
    fi
    echo "Время выполнения $action: $SECONDS с"
}

mkdir -p artifacts
run 2>&1 | tee "artifacts/$(date +%Y%m%d-%H%M%S)-$action-$tag.log"
