"""One bounded inference lane shared by async HTTP handlers and planner threads."""
import asyncio
import time
from collections import deque
from contextlib import contextmanager, asynccontextmanager
from threading import Condition


class InferenceQueue:
    def __init__(self, capacity=8):
        self.capacity = capacity
        self.condition = Condition()
        self.waiting = []
        self.active = None
        self.sequence = 0
        self.completed = self.failed = self.rejected = 0
        self.durations = deque(maxlen=100)

    def enqueue(self, kind, priority):
        with self.condition:
            if len(self.waiting) >= self.capacity:
                self.rejected += 1
                raise ValueError("AI queue full; use fallback")
            self.sequence += 1
            ticket = (priority, self.sequence, time.monotonic(), kind)
            self.waiting.append(ticket)
            return ticket

    def claim(self, ticket):
        with self.condition:
            now = time.monotonic()
            # Aging prevents background requests from starving behind chat.
            first = min(self.waiting, key=lambda t: (t[0] - (now-t[2])/5, t[1]))
            if self.active is None and first == ticket:
                self.waiting.remove(ticket)
                self.active = (ticket, now)
                return True
            return False

    def abandon(self, ticket):
        with self.condition:
            if ticket in self.waiting:
                self.waiting.remove(ticket)
                self.rejected += 1
            self.condition.notify_all()

    def finish(self, success):
        with self.condition:
            self.durations.append(time.monotonic()-self.active[1])
            self.completed += int(success)
            self.failed += int(not success)
            self.active = None
            self.condition.notify_all()

    @contextmanager
    def slot(self, kind, priority=2, wait_seconds=10):
        ticket = self.enqueue(kind, priority)
        try:
            with self.condition:
                while not self.claim(ticket):
                    remaining = wait_seconds-(time.monotonic()-ticket[2])
                    if remaining <= 0:
                        raise ValueError("AI queue wait expired; use fallback")
                    self.condition.wait(remaining)
        except BaseException:
            self.abandon(ticket)
            raise
        success = False
        try:
            yield
            success = True
        finally:
            self.finish(success)

    @asynccontextmanager
    async def async_slot(self, kind, priority=0, wait_seconds=10):
        ticket = self.enqueue(kind, priority)
        try:
            while not self.claim(ticket):
                if time.monotonic()-ticket[2] >= wait_seconds:
                    raise ValueError("AI queue wait expired; use fallback")
                await asyncio.sleep(.05)
        except BaseException:
            self.abandon(ticket)
            raise
        success = False
        try:
            yield
            success = True
        finally:
            self.finish(success)

    def status(self):
        with self.condition:
            return {"active": self.active[0][3] if self.active else None,
                    "waiting": len(self.waiting), "capacity": self.capacity,
                    "completed": self.completed, "failed": self.failed,
                    "rejected_or_expired": self.rejected,
                    "mean_service_seconds": round(sum(self.durations)/len(self.durations), 2) if self.durations else None,
                    "sample_count": len(self.durations), "scope": "current backend process"}


inference_queue = InferenceQueue()
