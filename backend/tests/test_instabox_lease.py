import asyncio
import httpx
from pydantic import SecretStr
from app.application.services import instabox_lease as lease


def test_lease_only_when_needed_renews_and_releases(monkeypatch):
    monkeypatch.setattr(lease.settings, 'INSTABOX_API_KEY', SecretStr('private'))
    monkeypatch.setattr(lease.settings, 'INSTABOX_MACHINE_ID', 'm_test')
    now = [0]
    monkeypatch.setattr(lease.time, 'monotonic', lambda: now[0])
    requests = []
    def handle(request):
        requests.append(request)
        assert request.headers['X-API-Key'] == 'private'
        return httpx.Response(200)
    async def scenario():
        worker = lease.ActivityLease()
        async with httpx.AsyncClient(transport=httpx.MockTransport(handle)) as client:
            await worker.update(client, False)
            assert not requests
            await worker.update(client, True)
            await worker.update(client, True)
            assert len(requests) == 1
            now[0] = 121
            await worker.update(client, True)
            await worker.update(client, False)
            assert [r.method for r in requests] == ['PUT', 'PUT', 'DELETE']
            assert requests[0].url == requests[1].url == requests[2].url
            assert not worker.held
            assert 'private' not in str(worker.status)
    asyncio.run(scenario())


def test_unconfigured_does_not_contact_instabox(monkeypatch):
    monkeypatch.setattr(lease.settings, 'INSTABOX_API_KEY', SecretStr(''))
    worker = lease.ActivityLease()
    asyncio.run(worker.update(None, True))
    assert worker.status['state'] == 'not configured'


def test_failed_request_backoff_then_cleanup(monkeypatch):
    monkeypatch.setattr(lease.settings, 'INSTABOX_API_KEY', SecretStr('private'))
    monkeypatch.setattr(lease.settings, 'INSTABOX_MACHINE_ID', 'm_test')
    now = [0]
    monkeypatch.setattr(lease.time, 'monotonic', lambda: now[0])
    requests = []
    def handle(request):
        requests.append(request)
        return httpx.Response(403 if request.method == 'PUT' else 404)
    async def scenario():
        worker = lease.ActivityLease()
        async with httpx.AsyncClient(transport=httpx.MockTransport(handle)) as client:
            await worker.update(client, True)
            await worker.update(client, True)
            assert len(requests) == 1
            now[0] = 121
            await worker.update(client, False)
            assert not worker.held
    asyncio.run(scenario())


def test_demand_requires_running_world_and_ollama_citizen(monkeypatch):
    from types import SimpleNamespace as NS
    from app.infrastructure.api import dependencies as deps
    monkeypatch.setattr(lease.settings, 'OLLAMA_MODEL', 'test')
    world = NS(entities={'one': NS(metadata={'ai_mode': 'gemini'})})
    state = ['RUNNING']
    monkeypatch.setattr(deps, 'get_entity_service', lambda: NS(_repository=NS(get=lambda: world)))
    monkeypatch.setattr(deps, 'get_engine_service', lambda: NS(get_simulation_state=lambda: state[0]))
    assert not lease.needs_ollama()
    world.entities['one'].metadata['ai_mode'] = 'local_llm'
    assert lease.needs_ollama()
    state[0] = 'PAUSED'
    assert not lease.needs_ollama()
