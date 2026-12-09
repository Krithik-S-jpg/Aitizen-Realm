import asyncio
import httpx
import pytest
from app.application.services import ai_provider as ai
from app.application.services import provider_health as health


def test_failure_cooldown_and_real_request_recovery(monkeypatch):
    clock = [100.0]
    monkeypatch.setattr(health.time, 'monotonic', lambda: clock[0])
    circuit = health.ProviderHealth()
    monkeypatch.setattr(ai, 'provider_health', circuit)
    calls = []
    def handle(request):
        calls.append(request)
        return httpx.Response(503 if len(calls) == 1 else 200, json={'message': {'content': 'Hello'}})
    with httpx.Client(transport=httpx.MockTransport(handle)) as client:
        payload = {'model': 'test', 'messages': []}
        with pytest.raises(httpx.HTTPStatusError):
            ai.post(client, payload)
        with pytest.raises(ValueError):
            ai.post(client, payload)
        assert len(calls) == 1
        circuit.begin('gemini')  # Ollama failure does not block Gemini.
        clock[0] += 11
        assert ai.post(client, payload).status_code == 200
    record = circuit.snapshot()['ollama']
    assert record['failures'] == 0 and record['last_success']
    assert record['error'] is None


def test_only_one_recovery_probe_and_bounded_backoff(monkeypatch):
    clock = [0]
    monkeypatch.setattr(health.time, 'monotonic', lambda: clock[0])
    circuit = health.ProviderHealth()
    for _ in range(10):
        circuit.finish('ollama', ValueError('SECRET'))
        assert circuit.snapshot()['ollama']['retry_in_seconds'] <= 120
        clock[0] += 121
    circuit.begin('ollama')
    with pytest.raises(ValueError):
        circuit.begin('ollama')
    assert 'SECRET' not in str(circuit.snapshot())


def test_cancelled_probe_releases_probe_flag(monkeypatch):
    circuit = health.ProviderHealth()
    monkeypatch.setattr(ai, 'provider_health', circuit)
    class Client:
        async def post(self, *args, **kwargs):
            raise asyncio.CancelledError()
    with pytest.raises(asyncio.CancelledError):
        asyncio.run(ai.apost(Client(), {'model': 'test', 'messages': []}))
    assert circuit.snapshot()['ollama']['probing'] is False


def test_monitor_uses_safe_text_and_no_periodic_keepalive():
    from app.ai_monitor import monitor_page
    markup = monitor_page().body.decode()
    assert 'textContent' in markup and 'innerHTML' not in markup
    assert 'setInterval' not in markup
    assert monitor_page().headers['cache-control'] == 'no-store'
