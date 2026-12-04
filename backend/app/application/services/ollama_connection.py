"""Server-only Ollama endpoint configuration; preserve local defaults."""
from urllib.parse import urlsplit
from app.core.config import settings


def chat_url():
    base = settings.OLLAMA_BASE_URL.rstrip("/")
    url = urlsplit(base)
    if url.username or url.password or url.query or url.fragment or not url.hostname:
        raise ValueError("Invalid Ollama endpoint")
    local = url.hostname in {"localhost", "127.0.0.1", "::1"}
    if url.scheme != "https" and not (local and url.scheme == "http"):
        raise ValueError("Remote Ollama requires HTTPS")
    if not local and not settings.OLLAMA_API_KEY.get_secret_value():
        raise ValueError("Remote Ollama requires an access token")
    return base + "/api/chat"


def headers():
    token = settings.OLLAMA_API_KEY.get_secret_value()
    return {"Authorization": "Bearer " + token} if token else {}
