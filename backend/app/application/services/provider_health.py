"""Process-local provider circuit breakers; no background keep-alive requests."""
import threading
import time
from datetime import datetime, timezone


class ProviderHealth:
    def __init__(self):
        self.lock = threading.Lock()
        self.records = {}

    def begin(self, provider):
        with self.lock:
            row = self.records.get(provider, {})
            if row.get('retry_at', 0) > time.monotonic() or row.get('probing'):
                raise ValueError('Provider cooling down; simulation fallback available')
            if row.get('failures', 0):
                row['probing'] = True

    def finish(self, provider, error=None):
        with self.lock:
            row = self.records.setdefault(provider, {})
            row['probing'] = False
            now = datetime.now(timezone.utc).isoformat()
            if error is None:
                row.update(failures=0, retry_at=0, last_success=now, error=None)
            else:
                failures = min(row.get('failures', 0) + 1, 5)
                # Never retain upstream messages, URLs, credentials or prompts.
                code = getattr(getattr(error, 'response', None), 'status_code', None)
                category = 'rate_limited' if code == 429 else 'authentication' if code in (401, 403) else 'request_failed'
                row.update(failures=failures, retry_at=time.monotonic() + min(120, 10 * 2 ** (failures - 1)), last_failure=now, error=category)

    def snapshot(self):
        with self.lock:
            return {name: {key: value for key, value in row.items() if key != 'retry_at'} |
                    {'retry_in_seconds': max(0, round(row.get('retry_at', 0) - time.monotonic(), 1))}
                    for name, row in self.records.items()}


provider_health = ProviderHealth()
