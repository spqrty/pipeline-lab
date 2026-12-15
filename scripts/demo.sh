#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

sha=${1:-$(git rev-parse HEAD)}
if [[ $# -gt 1 || ! "$sha" =~ ^[0-9a-f]{40}$ ]]; then
    echo "Вызов: bash scripts/demo.sh [полный SHA коммита main]" >&2
    exit 2
fi
if ! jf c show pipeline-lab | grep -Eq '^Artifactory URL:[[:space:]]+http://(localhost|127\.0\.0\.1):8082/artifactory/?[[:space:]]*$'; then
    echo "Проверь локальный профиль: jf c add pipeline-lab --url=http://localhost:8082" >&2
    exit 1
fi

if ! bash scripts/release.sh preview latest "$sha"; then
    echo "Проверь SHA, доступ к пакету в GHCR и docker login localhost:8081." >&2
    echo "Если GHCR требует входа, добавь логин и PAT classic (read:packages) в UI JCR для docker-ghcr." >&2
    exit 1
fi
bash scripts/release.sh preview 0.1.0
bash scripts/release.sh promote 1.0.0
bash scripts/release.sh promote 1.0.1
bash scripts/release.sh deploy 1.0.0
