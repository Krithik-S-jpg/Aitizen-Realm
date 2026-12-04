import pytest
from pydantic import SecretStr
from app.application.services import ollama_connection as connection


def test_local_default(monkeypatch):
    monkeypatch.setattr(connection.settings, "OLLAMA_BASE_URL", "http://127.0.0.1:11434")
    monkeypatch.setattr(connection.settings, "OLLAMA_API_KEY", SecretStr(""))
    assert connection.chat_url() == "http://127.0.0.1:11434/api/chat"
    assert connection.headers() == {}


def test_private_cloud_endpoint(monkeypatch):
    monkeypatch.setattr(connection.settings, "OLLAMA_BASE_URL", "https://example.com/")
    monkeypatch.setattr(connection.settings, "OLLAMA_API_KEY", SecretStr("private-test"))
    assert connection.chat_url() == "https://example.com/api/chat"
    assert connection.headers() == {"Authorization": "Bearer private-test"}


@pytest.mark.parametrize("url,token", [("http://example.com","key"),("https://example.com", ""),("https://name:secret@example.com","key"),("https://example.com?token=secret","key")])
def test_reject_insecure_remote(monkeypatch,url,token):
    monkeypatch.setattr(connection.settings, "OLLAMA_BASE_URL", url)
    monkeypatch.setattr(connection.settings, "OLLAMA_API_KEY", SecretStr(token))
    with pytest.raises(ValueError):
        connection.chat_url()
