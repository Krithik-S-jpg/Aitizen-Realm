import asyncio
import threading
import pytest
from app.application.services.inference_queue import InferenceQueue


def test_priority_capacity_and_metrics():
    q = InferenceQueue(capacity=2)
    background = q.enqueue('dialogue', 2)
    chat = q.enqueue('chat', 0)
    with pytest.raises(ValueError):
        q.enqueue('overflow', 2)
    assert not q.claim(background)
    assert q.claim(chat)
    assert not q.claim(background)
    q.finish(True)
    assert q.claim(background)
    q.finish(False)
    assert q.status()['completed'] == 1
    assert q.status()['failed'] == 1
    assert q.status()['waiting'] == 0


def test_async_cancel_releases_waiter_and_sync_exceptions_release_lane():
    q = InferenceQueue()
    async def run():
        with q.slot('planner'):
            async def wait():
                async with q.async_slot('chat'):
                    pytest.fail('Concurrent inference')
            task = asyncio.create_task(wait())
            await asyncio.sleep(.01)
            task.cancel()
            with pytest.raises(asyncio.CancelledError):
                await task
            assert q.status()['waiting'] == 0
        async with q.async_slot('chat'):
            assert q.status()['active'] == 'chat'
    asyncio.run(run())
    with pytest.raises(RuntimeError):
        with q.slot('broken'):
            raise RuntimeError('test')
    assert q.status()['active'] is None


def test_wait_timeout_does_not_steal_active_lane():
    q = InferenceQueue()
    with q.slot('held'):
        with pytest.raises(ValueError):
            with q.slot('waiting', wait_seconds=.01):
                pass
        assert q.status()['active'] == 'held'
        assert q.status()['waiting'] == 0
