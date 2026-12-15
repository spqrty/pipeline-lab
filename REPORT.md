# Отчёт по лабораторной работе

15 декабря 2026 г. · [Условия](https://github.com/vladoky/pipeline-lab-students) · [Запуски CI](https://github.com/spqrty/pipeline-lab/actions/workflows/ci.yml) · [Образы GHCR](https://github.com/spqrty/pipeline-lab/pkgs/container/pipeline-lab)

## Занятие 1. От коммита до запуска приложения

| Этап | Результат | Подтверждение |
| --- | --- | --- |
| [Первый коммит](https://github.com/spqrty/pipeline-lab/tree/011eef65bf6fd9895f42381bfbca486cdbf778e9) | Flask, два маршрута | [Репозиторий](report/initial.jpg) |
| [Ruff и pytest](https://github.com/spqrty/pipeline-lab/actions/runs/49600069272) | `All checks passed!`, `3 passed in 0.19s` | [Скриншот](report/first-run.jpg) |
| [Сборка на python:3.8-slim](https://github.com/spqrty/pipeline-lab/actions/runs/49600219726/job/152741460633) | В Debian 12.7 найдено 9 CRITICAL. Trivy завершился с кодом 1 | [Скриншот](report/trivy-old.jpg) · [Вывод Trivy](report/trivy.txt) |
| [Сборка на python:3.12-slim после обновления пакетов](https://github.com/spqrty/pipeline-lab/actions/runs/49600919075) | Проверки прошли, образ опубликован и проверен на другом раннере | [Скриншот](report/cache-before.jpg) |
| [Публикация в GHCR](https://github.com/spqrty/pipeline-lab/pkgs/container/pipeline-lab) | У образа ветки есть теги с SHA и `latest`. Отдельно опубликованы три версии | [Список тегов](report/package.jpg) |

Локально можно проверить изменение до отправки коммита. В CI те же команды выполняются в чистом окружении. Для проверки готового образа контейнер запускается уже после публикации.

Пример из [журнала smoke](https://github.com/spqrty/pipeline-lab/actions/runs/49600919075/job/152744721099) для коммита `ca3a4f6`.

```text
Digest: sha256:01450747874b5e3f2577e2cabaac42793ba03f5c03eff62d1836981fe7210a5e
{"status":"ok"}
{"service":"demo-app","version":"ca3a4f6c59f327fee8804a031d4147dbf05b8a19"}
```

![Уязвимости в первом образе](report/trivy-log.jpg)

При запуске через Artifactory команда `docker compose -f docker-compose.deploy.yml ps` показала работающий контейнер. Ответы приложения на порту 8080 получены с помощью curl.

```text
NAME                     IMAGE                                              COMMAND                  SERVICE   CREATED         STATUS                   PORTS
pipeline-lab-app-app-1   localhost:8081/docker/spqrty/pipeline-lab:latest   "python -m flask --a…"   app       3 seconds ago   Up 2 seconds (healthy)   127.0.0.1:8080->8000/tcp
http://localhost:8080/health -> {"status":"ok"}
http://localhost:8080/ -> {"health":"/health","service":"demo-app","version":"8cb638a127879d4d1d84671d3af05d73b5e308f6"}
```

[Скриншот первого запуска через Artifactory](report/deploy-log.jpg)

## Занятие 2

### 1. Кэш зависимостей и слоёв

Файл `requirements-dev.txt` включает `requirements.txt`, поэтому в ключ кэша входят оба файла. Кэш pip и слоёв образа настроен в [ci.yml](.github/workflows/ci.yml).

```yaml
- uses: actions/setup-python@v5
  with:
    python-version: "3.12"
    cache: pip
    cache-dependency-path: |
      app/requirements-dev.txt
      app/requirements.txt
```

```yaml
cache-from: type=gha
cache-to: type=gha,mode=max
```

| Прогон | Установка зависимостей внутри образа | Шаг Buildx | Вся задача docker |
| --- | --- | ---: | ---: |
| [После изменения Dockerfile](https://github.com/spqrty/pipeline-lab/actions/runs/49600919075/job/152743802756) | `#11 DONE 2.9s` | 10 с | [69 с](report/cache-before.jpg) |
| [Повторная сборка](https://github.com/spqrty/pipeline-lab/actions/runs/49601146113/job/152745053082) | `#11 CACHED` | 8 с | [56 с](report/cache-after.jpg) |

При втором запуске Buildx повторно использовал слои с зависимостями и кодом приложения. Общая разница в 13 секунд включает также время сканирования и передачи образа в реестр.

Сборка выполняется один раз с `load: true`. После проверки Trivy команда `docker push` отправляет тот же локальный образ по каждому тегу из metadata-action.

### 2. Версия из git-тега

```yaml
- uses: docker/metadata-action@v5
  id: meta
  with:
    images: ghcr.io/${{ github.repository }}
    flavor: latest=false
    tags: |
      type=sha,format=long,priority=1000,suffix=${{ steps.version.outputs.suffix }}
      type=semver,pattern={{version}},enable=${{ github.ref_type == 'tag' }}
      type=raw,value=latest,enable=${{ github.event_name == 'push' && github.ref == 'refs/heads/main' }}
```

В условиях задания есть два варианта для `latest`. Здесь этот тег обновляет только ветка `main`, как указано в пункте 2. Релиз получает номер без префикса `v` и собственный тег с хешем. При создании тегов из GitHub Actions для каждого тега отдельно запущен `ci.yml` через `workflow_dispatch`. Для обычного `git push origin v1.0.2` предусмотрено событие `push` с маской `v*`.

| Тег | Коммит | Версия в ответе / | Начало digest |
| --- | --- | --- | --- |
| [v0.1.0](https://github.com/spqrty/pipeline-lab/actions/runs/49602028826) | `fec0e88` | `0.1.0` | `43351e75b83b` |
| [v1.0.0](https://github.com/spqrty/pipeline-lab/actions/runs/49602038716) | `8b8378e` | `1.0.0` | `bef4ce236c11` |
| [v1.0.1](https://github.com/spqrty/pipeline-lab/actions/runs/49602048622) | `7246f62` | `1.0.1` | `02f7b6e01236` |

При [проверке образа с тегом 0.1.0](report/deploy.txt#L10-L16) приложение вернуло версию без префикса `v`.

```console
$ curl -fsS http://localhost:8080/
{"service":"demo-app","version":"0.1.0"}
```

![Публичный пакет в GHCR и теги трёх версий](report/package.jpg)

### 3. Результаты Trivy

В [первой проверке с HIGH](https://github.com/spqrty/pipeline-lab/actions/runs/49600400774/job/152741963005) было 56 HIGH и 0 CRITICAL. У большинства находок пустая колонка Fixed Version. Пока в репозитории дистрибутива нет исправленной версии, обычное обновление пакета не устраняет такую находку.

В [Dockerfile](app/Dockerfile) перед установкой зависимостей выполняется обновление пакетов Debian. Например, для `libssl3t64` сканер указал CVE-2026-107494 и обновление с `3.5.9-1~deb13u1` до `3.5.10-1~deb13u1`.

После обновления Debian и фильтра `ignore-unfixed` [осталась одна находка](https://github.com/spqrty/pipeline-lab/actions/runs/49600531526/job/152742413249).

| CVE | Пакет | Найдено | Исправлено |
| --- | --- | --- | --- |
| CVE-2025-47273 | setuptools | 70.3.0 | 78.1.1 |

Эта копия setuptools входила в pip. Установка пакетов во время работы приложения не нужна, поэтому в конце установки pip удаляется.

```dockerfile
RUN python -m pip install --no-cache-dir -r requirements.txt \
    && python -m pip uninstall -y pip
```

В [повторной проверке](https://github.com/spqrty/pipeline-lab/actions/runs/49600919075/job/152743802756) остались 47 HIGH без доступного исправления и 0 CRITICAL. В [.trivyignore](.trivyignore) исключений нет. В артефакте `trivy-1` хранятся полная таблица и отдельный результат с фильтром. Любая оставшаяся HIGH или CRITICAL с доступным исправлением прерывает публикацию.

### 4. Исправление broken.yml

| Ошибка | Исправление |
| --- | --- |
| [Файл не проходил разбор YAML](https://github.com/spqrty/pipeline-lab/actions/runs/49600617963) | Выровнен отступ у шага `ruff check app` в списке `steps`. |
| [repository name must be lowercase](https://github.com/spqrty/pipeline-lab/actions/runs/49600684878/job/152742984007) | Имя `DEMO-APP` заменено на `pipeline-lab`. |
| [403 Forbidden при публикации](https://github.com/spqrty/pipeline-lab/actions/runs/49600976763/job/152744177450) | Перед отправкой добавлен `docker/login-action@v3` с `GITHUB_TOKEN`. |

[Исправленный запуск](https://github.com/spqrty/pipeline-lab/actions/runs/49601274263) прошёл обе задачи, образ опубликован с тегом `diagnostic`. Затем [временный workflow удалён](https://github.com/spqrty/pipeline-lab/commit/fec0e882503edc8caa1c519eda8f35747781615b).

![Успешная публикация диагностического образа](report/diagnostic.jpg)

### 5. Smoke-тест

Задача [smoke](.github/workflows/ci.yml#L142) зависит от `docker`. Она скачивает образ по тегу с SHA и сверяет его digest с результатом публикации. После старта контейнера проверяются оба маршрута.

```yaml
smoke:
  needs: docker
  runs-on: ubuntu-latest
  permissions:
    packages: read
  steps:
    - uses: docker/login-action@v3
      with:
        registry: ghcr.io
        username: ${{ github.actor }}
        password: ${{ secrets.GITHUB_TOKEN }}
    - name: Запуск по тегу коммита и проверка ответов
      shell: bash
      env:
        TAG: ${{ needs.docker.outputs.tag }}
        DIGEST: ${{ needs.docker.outputs.digest }}
        VERSION: ${{ needs.docker.outputs.version }}
        HEALTH_STATUS: ${{ inputs.unhealthy && '500' || '200' }}
      run: |
        docker pull "$TAG"
        docker image inspect "$TAG" --format '{{range .RepoDigests}}{{println .}}{{end}}' \
          | grep -Fx "${TAG%:*}@$DIGEST"
        docker run -d --name demo-app -p 127.0.0.1:8000:8000 -e HEALTH_STATUS "$TAG"
        curl --retry 8 --retry-delay 1 --retry-all-errors --max-time 3 \
          --fail-with-body -sS http://127.0.0.1:8000/health -o health.json
        cat health.json
        jq -e '. == {"status":"ok"}' health.json
        curl -fsS http://127.0.0.1:8000/ | tee index.json
        jq -e --arg v "$VERSION" '.service == "demo-app" and .version == $v' index.json
    - if: failure()
      run: docker logs demo-app
```

Для отрицательной проверки контейнер запущен с `HEALTH_STATUS=500`. В [журнале](https://github.com/spqrty/pipeline-lab/actions/runs/49601453048/job/152746734866) видны повторные HTTP 500, код завершения curl — 22. При обычном запуске [проверка прошла](https://github.com/spqrty/pipeline-lab/actions/runs/49601832525/job/152747782899).

| Ошибка на /health | Штатный ответ |
| --- | --- |
| ![Ошибка smoke](report/smoke-failed.jpg) | ![Успешный запуск](report/smoke-ok.jpg) |

### 6. Перенос из staging в release

Клиент скачивает образ через виртуальный репозиторий `docker` на localhost:8081. За обращение к GHCR и кэш отвечает `docker-ghcr`. В [сценарии деплоя](scripts/release.sh) образ получает тег в `docker-staging-local`. Из staging запускается отдельный контейнер на свободном порту. Команда переноса выполняется только после проверки версии и `/health`.

```bash
jf rt docker-promote pipeline-lab docker-staging-local docker-release-local \
  --source-tag=1.0.0 --copy=true --server-id=pipeline-lab
jf rt s "docker-release-local/pipeline-lab/1.0.0/*" --server-id=pipeline-lab
```

Три аргумента команды — имя образа, исходный репозиторий и целевой репозиторий. Параметр `--source-tag` ограничивает операцию одной версией, а `--copy` оставляет копию в staging.

При прямом push в release можно по ошибке отправить другую локальную сборку. При promotion Artifactory копирует уже проверенный образ внутри реестра. Повторно загружать слои с рабочей машины не нужно. После переключения скрипт дополнительно сравнивает ID запущенного образа с ID из staging.

В [docker-compose.deploy.yml](docker-compose.deploy.yml) задано `image: localhost:8081/docker-release-local/pipeline-lab:${APP_VERSION:-1.0.0}`. Во время проверки кэша используется отдельный временный override-файл. При штатном деплое источник всегда один — release.

Для каждой из двух версий в release найдено по 11 файлов, включая `manifest.json`. [Результаты поиска для 1.0.0](report/deploy.txt#L23-L36) и [для 1.0.1](report/deploy.txt#L49-L62) содержат полный список.

```text
17:48:21 [Info] Promoted image pipeline-lab to: docker-release-local repository.
17:48:21 [Info] Searching artifacts...
17:48:22 [Info] Found 11 artifacts.
```

### 7. Изменение версии и откат

В [версии 1.0.1](https://github.com/spqrty/pipeline-lab/compare/v1.0.0...v1.0.1) у корневого маршрута появилось поле `health`. По нему и номеру версии видно, какой образ обслуживает запрос.

```bash
bash scripts/release.sh promote 1.0.0
bash scripts/release.sh promote 1.0.1
curl -fsS http://localhost:8080/
bash scripts/release.sh deploy 1.0.0
curl -fsS http://localhost:8080/
```

Команда отката устанавливает `APP_VERSION=1.0.0`, выполняет `docker compose pull` и `up -d --wait`, затем проверяет ответы приложения.

Если бы сервер собирал приложение заново, потребовалось бы найти старый коммит и восстановить состояние зависимостей. Базовый образ мог измениться, а загрузка пакетов увеличила бы время простоя. Тег `latest` следует за веткой и не указывает, какая сборка нужна для отката. Версии можно использовать, пока их не перезаписывают. Для однозначной идентификации подходит digest.

На [временном стенде](https://github.com/spqrty/pipeline-lab/actions/runs/49605824835) перенос и запуск версии `1.0.1` заняли **19 секунд**. Откат на `1.0.0` занял **13 секунд**. Разница составила 6 секунд, поскольку при откате образ уже был в release. Отдельно [CI для v1.0.1](https://github.com/spqrty/pipeline-lab/actions/runs/49602048622) занял 1 минуту 23 секунды. При откате повторная сборка не потребовалась.

```text
До переключения: {"health":"/health","service":"demo-app","version":"1.0.1"}
http://localhost:8080/health -> {"status":"ok"}
http://localhost:8080/ -> {"service":"demo-app","version":"1.0.0"}
Время выполнения deploy: 13 с
```

![Версия до и после отката, ответы сервиса и время переключения](report/rollback.jpg)

### 8. Полный цикл

[Сборка ветки main](https://github.com/spqrty/pipeline-lab/actions/runs/49605824208) прошла все проверки. На отдельной машине GitHub Actions запустились PostgreSQL и JFrog Container Registry. Сценарий [demo.sh](scripts/demo.sh) последовательно проверил пять запусков приложения.

| Этап | Источник образа | Версия в ответе сервиса | Время |
| --- | --- | --- | ---: |
| Проверка latest | docker | `8cb638a…` | 8 с |
| Проверка первого тега | docker | `0.1.0` | 17 с |
| Первый релиз | docker-release-local | `1.0.0` | 19 с |
| Обновление | docker-release-local | `1.0.1` | 19 с |
| Откат | docker-release-local | `1.0.0` | 13 с |

У обеих версий совпали [списки файлов в кэше и в release](report/deploy.txt#L78-L81). После каждого переключения Compose показывал `Up (healthy)`, а `/health` возвращал `{"status":"ok"}`. После проверки временный стенд и его тома удалены.

[Скриншот успешного запуска](report/jcr-run.jpg) · [Протокол развёртывания с выводом команд](report/deploy.txt)

#### Самопроверка

| Что проверить | Подтверждение |
| --- | --- |
| В каталоге workflows остался только ci.yml | [Содержимое .github/workflows](report/workflows.jpg) |
| Никакие CVE не подавлены вручную | [Содержимое .trivyignore](report/ignore.jpg) |
| Успешные сборки ветки и тега | [main](report/smoke-ok.jpg) · [v1.0.1](report/v101.jpg) |
| Деплой из docker-release-local | [Конфигурация Compose](report/deploy.jpg) |
| Откат к 1.0.0 быстрее минуты | [13 секунд](report/rollback.jpg) |

Для повторения на локальной машине нужны настройки JCR из [README](README.md). После настройки командой `bash scripts/demo.sh` можно запустить все стадии подряд.
