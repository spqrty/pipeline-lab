#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

umask 077
mkdir -p jcr-keys
if [[ ! -e jcr-keys/master.key ]]; then
    openssl rand -hex 32 > jcr-keys/master.key
    # Каталог доступен только владельцу. Файл внутри контейнера читает пользователь JCR.
    chmod 700 jcr-keys
    chmod 444 jcr-keys/master.key
fi
if [[ ! -e .env ]]; then
    password=$(openssl rand -hex 24)
    printf 'POSTGRES_PASSWORD=%s\n' "$password" > .env
fi

docker compose up -d --wait --wait-timeout 660
docker compose ps
echo "Открой http://localhost:8082 и заверши настройку JCR по README."
