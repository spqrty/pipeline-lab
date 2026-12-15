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

# Ответ GET может содержать настройки доступа. Разбираем его только в памяти.
python3 - <<'PY'
import json
import subprocess
import sys


def request(key, data=None):
    cmd = ["jf", "rt", "curl", f"/api/repositories/{key}", "--server-id=pipeline-lab",
           "-sS", "--max-time", "30", "-w", r"\n%{http_code}"]
    if data:
        cmd += ["-XPUT", "-H", "Content-Type: application/json", "-d", json.dumps(data)]
    result = subprocess.run(cmd, capture_output=True, text=True)
    body, _, code = result.stdout.rstrip().rpartition("\n")
    if result.returncode or not code.isdigit() or code == "000":
        sys.exit(f"Нет ответа от JCR для {key}. Проверь jf rt ping --server-id=pipeline-lab")
    return code, body


def ensure(key, kind, **settings):
    code, body = request(key)
    if code == "404":
        data = dict(rclass=kind, packageType="docker", repoLayoutRef="simple-default", **settings)
        code, body = request(key, data)
        if code in ("200", "201"):
            print(f"Создан {key}")
            return
    elif code == "200":
        current = json.loads(body)
        valid = current.get("rclass") == kind and current.get("packageType") == "docker"
        if kind == "remote":
            valid &= current.get("url", "").rstrip("/") == settings["url"]
            valid &= bool(current.get("enableTokenAuthentication"))
        if kind == "virtual":
            valid &= "docker-ghcr" in current.get("repositories", [])
        if not valid:
            sys.exit(f"Проверь параметры {key} в JCR по README. Настройки оставлены без изменений.")
        print(f"Уже настроен {key}")
        return
    if code == "400":
        for error in json.loads(body).get("errors", []):
            print(error.get("message", "")[:400], file=sys.stderr)
    sys.exit(f"JCR вернул HTTP {code} для {key}. Проверь права администратора и настройки JCR.")


ensure("docker-ghcr", "remote", url="https://ghcr.io", enableTokenAuthentication=True,
       storeArtifactsLocally=True, retrievalCachePeriodSecs=1, missedRetrievalCachePeriodSecs=1)
ensure("docker", "virtual", repositories=["docker-ghcr"])
ensure("docker-staging-local", "local")
ensure("docker-release-local", "local")
PY

if ! bash scripts/release.sh preview latest "$sha"; then
    echo "Проверь SHA, доступ к пакету в GHCR и docker login localhost:8081." >&2
    echo "Если GHCR требует входа, добавь логин и PAT classic (read:packages) в UI JCR для docker-ghcr." >&2
    exit 1
fi
bash scripts/release.sh preview 0.1.0
bash scripts/release.sh promote 1.0.0
bash scripts/release.sh promote 1.0.1
bash scripts/release.sh deploy 1.0.0
