import pytest

from app import app


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setitem(app.config, "TESTING", True)
    monkeypatch.setitem(app.config, "HEALTH_STATUS", 200)
    return app.test_client()


def test_index_returns_200(client):
    assert client.get("/").status_code == 200


@pytest.mark.parametrize("version", ["dev", "f7b801a" + "0" * 33, "1.0.0", "1.0.1"])
def test_index_contains_version(client, monkeypatch, version):
    monkeypatch.setitem(app.config, "APP_VERSION", version)
    response = client.get("/")
    assert response.json == {"service": "demo-app", "version": version, "health": "/health"}


def test_health_is_ok(client):
    response = client.get("/health")
    assert response.status_code == 200
    assert response.json == {"status": "ok"}


def test_failed_health_check(client, monkeypatch):
    monkeypatch.setitem(app.config, "HEALTH_STATUS", 500)
    response = client.get("/health")
    assert response.status_code == 500
    assert response.json == {"status": "error"}
