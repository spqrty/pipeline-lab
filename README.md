# Pipeline Lab

[![ci](https://github.com/spqrty/pipeline-lab/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/spqrty/pipeline-lab/actions/workflows/ci.yml)

[Отчёт и результаты проверок](REPORT.md)

Сервис на Flask возвращает свою версию на `/` и состояние на `/health`.
GitHub Actions собирает образ, проверяет его в Trivy и публикует в [GHCR](https://github.com/spqrty/pipeline-lab/pkgs/container/pipeline-lab).
Для локального деплоя используется JFrog Container Registry (JCR).

## Проверка приложения

Выполните команды из корня репозитория с Python 3.12.

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r app/requirements-dev.txt
ruff check app
pytest -v
python -m flask --app app/app.py run --port 8000
```

Проверьте оба маршрута во втором терминале.

```bash
curl -fsS http://localhost:8000/health
curl -fsS http://localhost:8000/
```

Без переменной окружения `APP_VERSION` версия равна `dev`.

## Выпуск

В [ci.yml](.github/workflows/ci.yml) три задания. Сначала выполняются Ruff и pytest, затем Buildx, Trivy и публикация в GHCR. Последнее задание скачивает образ на отдельную машину, сверяет digest, проверяет HTTP-код и JSON обоих маршрутов.

| Событие | Теги образа | Значение version |
| --- | --- | --- |
| Push в main | `sha-<SHA>`, `latest` | Полный SHA |
| Push тега v1.0.0 | `sha-<SHA>-v1.0.0`, `1.0.0` | `1.0.0` |

У одного коммита могут быть разные сборки для ветки и релиза. Суффикс версии сохраняет обе. Для нового релиза достаточно поставить тег на проверенный коммит и отправить его. Так можно выпустить следующую версию.

```bash
git tag v1.0.2
git push origin v1.0.2
```

В Actions → ci → Run workflow можно выбрать ветку main и включить параметр `unhealthy`. Тогда при проверке контейнера `/health` вернёт HTTP 500. Такой запуск использует отдельный тег и не меняет `latest`.

## Первый запуск JCR

Понадобятся Docker с Compose v2, JFrog CLI (`jf`), Python 3, OpenSSL, curl 7.71+ и свободные порты 8080–8082. На Mac с Apple Silicon для образов приложения и JCR используется платформа `linux/amd64`.

```bash
bash scripts/stand.sh
```

Скрипт один раз создаёт пароль PostgreSQL и ключ JCR. Файлы `.env` и `jcr-keys/master.key` остаются локально. Сохраняйте их, пока используете данные стенда.

1. Войдите в [JCR](http://localhost:8082) с начальной парой `admin` / `password`, смените пароль и ознакомьтесь с условиями лицензии.
2. Завершите мастер настройки. Для Base URL укажите `http://localhost:8081`. Создание стандартных репозиториев пропустите.
3. В Administration → Repositories создайте четыре Docker-репозитория из таблицы по порядку. В виртуальном репозитории в Included добавьте только `docker-ghcr`.

| Репозиторий JCR | Назначение |
| --- | --- |
| `docker-ghcr` | Remote для `https://ghcr.io` с Enable Token Authentication |
| `docker` | Virtual поверх `docker-ghcr` |
| `docker-staging-local` | Local для проверки кандидата на свободном порту |
| `docker-release-local` | Local для хранения версий и отката |

Для подключения к закрытому пакету или при ошибке входа в GHCR укажите в настройках `docker-ghcr` логин GitHub и токен classic с правом `read:packages`. В файлы проекта токен записывать не нужно.

Подключите клиент к стенду. Для обеих команд авторизации нужны учётные данные локального JCR.

```bash
jf c add pipeline-lab --url=http://localhost:8082
jf rt ping --server-id=pipeline-lab
docker login localhost:8081
```

## Деплой и откат

Когда сборки ветки и трёх тегов прошли проверку, запустите сценарий в актуальной копии `main`.

```bash
bash scripts/demo.sh
```

Скрипт проверяет `latest` и `0.1.0`, выкладывает `1.0.0`, затем `1.0.1` и возвращает `1.0.0`. Протоколы команд и время каждого переключения сохраняются в `artifacts/`.

После настройки репозиториев шаги можно выполнить по отдельности.

```bash
bash scripts/release.sh preview latest
bash scripts/release.sh preview 0.1.0
bash scripts/release.sh promote 1.0.0
bash scripts/release.sh promote 1.0.1
bash scripts/release.sh deploy 1.0.0
curl -fsS http://localhost:8080/health
curl -fsS http://localhost:8080/
docker compose -f docker-compose.deploy.yml ps
```

`promote` копирует проверенный образ из staging в release с помощью `jf rt docker-promote --copy`. После запуска сверяются идентификаторы образов. Команда `deploy` берёт указанную версию из release. Во время отката сборка и публикация не запускаются.

Эти команды останавливают стенд и сохраняют тома.

```bash
docker compose -f docker-compose.deploy.yml down
docker compose down
```

[Условия лабораторной](https://github.com/vladoky/pipeline-lab-students)
