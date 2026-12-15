FROM python:3.12-slim

WORKDIR /app

# Раз в сутки проверяем обновления даже при попадании в кэш BuildKit.
ARG PATCH_DAY
RUN apt-get update \
    && apt-get -y upgrade --no-install-recommends \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
# pip нужен только при сборке. Вместе с ним убирается его копия setuptools.
RUN python -m pip install --no-cache-dir -r requirements.txt \
    && python -m pip uninstall -y pip

COPY app.py .
ARG APP_VERSION=dev
ENV APP_VERSION=${APP_VERSION} PYTHONDONTWRITEBYTECODE=1

USER 10001:10001
EXPOSE 8000
CMD ["python", "-m", "flask", "--app", "app", "run", "--host", "0.0.0.0", "--port", "8000"]
