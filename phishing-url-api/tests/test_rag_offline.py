import pytest
import requests

from services.rag_service import OllamaUnavailableError, RagService


@pytest.mark.parametrize("model_available", [False, True])
def test_relevant_knowledge_is_available_without_ollama(monkeypatch, model_available):
    service = RagService()

    def unavailable(*args, **kwargs):
        raise requests.ConnectionError()

    def select_model():
        if model_available:
            return "mock-model"
        raise OllamaUnavailableError("unavailable")

    monkeypatch.setattr(service, "_select_model", select_model)
    monkeypatch.setattr(requests, "post", unavailable)
    result = service.answer("¿Qué es el smishing?")

    assert result["generation_mode"] == "knowledge_excerpt"
    assert result["model"] is None
    assert "SMS" in result["answer"]
    assert result["sources"] == ["Tipos de phishing y suplantacion"]


def test_follow_up_retrieves_context_from_last_relevant_question(monkeypatch):
    service = RagService()

    def select_model():
        raise OllamaUnavailableError("unavailable")

    monkeypatch.setattr(service, "_select_model", select_model)
    result = service.answer(
        "¿Y cómo lo evito?",
        history=[
            {"role": "user", "content": "¿Qué es el quishing?"},
            {"role": "assistant", "content": "Es un tipo de phishing."},
        ],
    )

    assert result["generation_mode"] == "knowledge_excerpt"
    assert "QR" in result["answer"]
    assert "Tipos de phishing y suplantacion" in result["sources"]


def test_generated_answer_identifies_ollama(monkeypatch):
    class Response:
        def raise_for_status(self):
            pass

        def json(self):
            return {"message": {"content": "Comprueba el dominio antes de abrirlo."}}

    service = RagService()
    monkeypatch.setattr(service, "_select_model", lambda: "modelo-local")
    monkeypatch.setattr(requests, "post", lambda *args, **kwargs: Response())

    result = service.answer("¿Cómo reconozco un código QR sospechoso?")
    assert result["generation_mode"] == "rag_ollama"
    assert result["model"] == "modelo-local"
    assert result["sources"]
