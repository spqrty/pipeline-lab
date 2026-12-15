import os

from flask import Flask, jsonify

app = Flask(__name__)
app.config.update(
    APP_VERSION=os.getenv("APP_VERSION", "dev"),
    HEALTH_STATUS=int(os.getenv("HEALTH_STATUS", "200")),
)


@app.get("/")
def index():
    return jsonify(service="demo-app", version=app.config["APP_VERSION"], health="/health")


@app.get("/health")
def health():
    code = app.config["HEALTH_STATUS"]
    return jsonify(status="ok" if code == 200 else "error"), code
