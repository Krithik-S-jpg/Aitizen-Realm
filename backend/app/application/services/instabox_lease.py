"""Short activity leases tied to a running world with Ollama citizens."""
import asyncio
import time
from uuid import uuid4
from urllib.parse import quote

import httpx
from app.core.config import settings


def needs_ollama():
    from app.infrastructure.api.dependencies import get_engine_service, get_entity_service
    from app.domain.models.engine import EngineState
    world = get_entity_service()._repository.get()
    return bool(settings.OLLAMA_MODEL and world is not None
                and get_engine_service().get_simulation_state() == EngineState.RUNNING
                and any(e.metadata.get('ai_mode') == 'local_llm' for e in world.entities.values()))


class ActivityLease:
    def __init__(self):
        self.task_id = 'aitizen-' + uuid4().hex
        self.held = False
        self.next_request = 0.0
        self.status = {'state': 'not configured'}

    async def update(self, client, needed):
        key = settings.INSTABOX_API_KEY.get_secret_value()
        machine = settings.INSTABOX_MACHINE_ID.strip()
        if not key or not machine:
            self.status = {'state': 'not configured'}
            return
        if not needed and not self.held:
            self.status = {'state': 'idle; no lease needed'}
            return
        if not needed and self.held and self.status['state'].startswith('active'):
            self.next_request = 0
        if time.monotonic() < self.next_request:
            return
        url = 'https://api.instabox.sh/v1/machines/' + quote(machine, safe='') + '/activity-leases/' + self.task_id
        try:
            if needed:
                # Mark before sending: a lost response may still have created it.
                self.held = True
                response = await client.put(url, headers={'X-API-Key': key}, json={'ttlSeconds': 300})
            else:
                response = await client.delete(url, headers={'X-API-Key': key})
            if not needed and response.status_code == 404:
                pass
            else:
                response.raise_for_status()
        except httpx.HTTPError:
            self.status = {'state': 'lease request failed; retry pending'}
            self.next_request = time.monotonic() + 120
            return
        self.held = needed
        self.next_request = time.monotonic() + 120 if needed else 0
        self.status = {'state': 'active; renews while Ollama citizens run' if needed else 'released', 'ttl_seconds': 300 if needed else 0}

    async def run(self):
        async with httpx.AsyncClient(timeout=50) as client:
            try:
                while True:
                    needed = needs_ollama()
                    await self.update(client, needed)
                    await asyncio.sleep(15)
            finally:
                if self.held:
                    self.next_request = 0
                    try:
                        await asyncio.wait_for(self.update(client, False), timeout=5)
                    except (TimeoutError, httpx.HTTPError):
                        pass  # Last lease expires in at most five minutes.


activity_lease = ActivityLease()
