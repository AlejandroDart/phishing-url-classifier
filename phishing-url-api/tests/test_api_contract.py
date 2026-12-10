import pytest
from psycopg2 import OperationalError

from app import app
from routes import stats_routes
from services import feature_extractor_top25


@pytest.fixture
def client(monkeypatch):
    monkeypatch.setitem(app.config, "API_KEY", "local-test-key")
    return app.test_client()


PROTECTED_ROUTES = [
    ("POST", "/predict"),
    ("POST", "/explain-features"),
    ("GET", "/models"),
    ("GET", "/model/info"),
    ("POST", "/chat"),
    ("GET", "/chat/health"),
    ("GET", "/stats/count"),
    ("GET", "/stats/phishing-ratio"),
    ("GET", "/stats/recent"),
    ("GET", "/stats/daily"),
]


@pytest.mark.parametrize("method,path", PROTECTED_ROUTES)
def test_protected_routes_require_the_service_key(client, method, path):
    assert client.open(path, method=method).status_code == 403
    result = client.open(path, method=method, headers={"X-API-KEY": "incorrecta"})
    assert result.status_code == 403


def test_empty_service_key_fails_closed(client, monkeypatch):
    monkeypatch.setitem(app.config, "API_KEY", "")
    assert client.get("/").status_code == 200
    assert client.get("/models").status_code == 403


@pytest.mark.parametrize("body", [[1], 123, {"url": 123}, {"url": " "}])
def test_prediction_rejects_bad_request_bodies(client, body):
    result = client.post("/predict", json=body, headers={"X-API-KEY": "local-test-key"})
    assert result.status_code == 400
    assert result.json["error"]


def test_cors_preflight_respects_the_local_allowlist(client):
    preflight = {
        "Access-Control-Request-Method": "POST",
        "Access-Control-Request-Headers": "Content-Type, X-API-KEY",
    }
    allowed = client.options("/predict", headers={**preflight, "Origin": "http://127.0.0.1:8005"})
    assert allowed.status_code == 200
    assert allowed.headers["Access-Control-Allow-Origin"] == "http://127.0.0.1:8005"
    denied = client.options("/predict", headers={**preflight, "Origin": "https://third-party.example"})
    assert "Access-Control-Allow-Origin" not in denied.headers


def test_database_outage_returns_controlled_stats_response(client, monkeypatch):
    def unavailable():
        raise OperationalError("internal test detail")

    monkeypatch.setattr(stats_routes, "get_total_analysis", unavailable)
    result = client.get("/stats/count", headers={"X-API-KEY": "local-test-key"})
    assert result.status_code == 503
    assert result.json == {"error": "Estadísticas globales temporalmente no disponibles"}
    assert client.get("/").status_code == 200


def test_offline_extraction_does_not_fetch_external_data(monkeypatch):
    def unexpected(*args, **kwargs):
        pytest.fail("Offline extraction accessed the network")

    for method in ("fetch_html", "get_domain_age_and_registration_length", "get_google_index"):
        monkeypatch.setattr(feature_extractor_top25, method, unexpected)
    result = feature_extractor_top25.extract_top25_features(
        "https://example.test/reference", use_network_features=False
    )
    assert len(result.columns) == 25
    assert result.iloc[0]["domain_age"] == 0


def test_authenticated_model_catalog_returns_all_models(client):
    result = client.get("/models", headers={"X-API-KEY": "local-test-key"})

    assert result.status_code == 200
    assert len(result.json["models"]) == 14


def test_preview_chat_explains_the_selected_result_without_a_new_prediction(
    client, monkeypatch,
):
    from multiagent.orchestrator import multiagent_orchestrator
    from services.prediction_service import PredictionResult, prediction_service

    monkeypatch.setenv("MULTI_AGENT_CHAT_ENABLED", "true")
    requests = []

    def predict(url, **kwargs):
        requests.append(url)
        return PredictionResult(
            url=url, label="phishing", probability=.82,
            explanation={"features": {}, "shap": {}},
            model_id="hybrid_ensemble", model_name="Modelo que hizo el análisis",
            sensitivity_profile="balanced", base_threshold=.5,
            effective_threshold=.5, stored_global=False,
            analyzed_at="2026-11-29T00:00:00+00:00",
        )

    monkeypatch.setattr(prediction_service, "analyze", predict)
    headers = {"X-API-KEY": "local-test-key"}
    result = client.post(
        "/predict",
        json={"url": "https://example.test", "include_chat_context": True},
        headers=headers,
    )
    assert result.status_code == 200
    scan_reference = result.json["scan_reference"]
    conversation_id = "test-conversacion-con-qr"
    try:
        reply = client.post(
            "/chat", headers=headers,
            json={
                "question": "¿Lo abro?",
                "scan_reference": scan_reference,
                "conversation_id": conversation_id,
            },
        )
        assert reply.status_code == 200
        assert "No abras" in reply.json["answer"]
        assert reply.json["analysis"]["url"] == "https://example.test"
        assert reply.json["analysis"]["probability"] == .82

        follow_up = client.post(
            "/chat", headers=headers,
            json={
                "question": "¿Con qué modelo lo analizaste?",
                "conversation_id": conversation_id,
            },
        )
        assert follow_up.status_code == 200
        assert "Modelo que hizo el análisis" in follow_up.json["answer"]
        assert requests == ["https://example.test"]
    finally:
        multiagent_orchestrator.scan_contexts.clear(scan_reference)
        multiagent_orchestrator.memory.clear(conversation_id)


def test_expired_scan_reference_returns_actionable_error(client, monkeypatch):
    monkeypatch.setenv("MULTI_AGENT_CHAT_ENABLED", "true")
    result = client.post(
        "/chat",
        headers={"X-API-KEY": "local-test-key"},
        json={
            "question": "¿Por qué el modelo dio este resultado?",
            "scan_reference": "0" * 32,
        },
    )
    assert result.status_code == 409
    assert "Vuelve a analizar" in result.json["error"]
