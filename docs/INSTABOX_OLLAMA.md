# Private InstaBox Ollama

The backend supports a private remote Ollama endpoint through OLLAMA_BASE_URL
and OLLAMA_API_KEY (Bearer authentication). The default remains localhost.
Remote connections require HTTPS and a token; credentials never enter the browser.
This uses direct authenticated requests, not an outbound job worker.

InstaBox service: ollama.service, model qwen2.5:1.5b, persistent models under
/data/ollama/models, one parallel request, queue limited to two. Its 11434 port
is published privately by InstaBox. Restart with sudo systemctl restart ollama.

Configure the existing Render service with:
- OLLAMA_MODEL=qwen2.5:1.5b
- OLLAMA_BASE_URL=the private port's HTTPS URL, without token query parameters
- OLLAMA_API_KEY=the private port's token

The generated local .local-build/instabox-render.env contains these values for
Render's Import from .env UI. It is ignored by Git. Never commit it or share it.
The remote /data/realm-ollama-port.json is also credential-bearing (mode 600).

Free-plan suspensions/cooldowns still apply. Model timeouts retain existing
utility/status fallbacks. Changing hosts does not enable local_llm mode on all
citizens automatically; use the game's existing AI mode control where desired.

Verified on setup: anonymous /api/tags 401, authenticated 200, small chat 200
in 3.69 seconds. This does not measure a populated world's sustained AI load.

## Shared inference scheduling and diagnostics

All chat, dialogue, citizen planning and expedition inference share one lane per
backend process. Up to eight calls wait; player chat has priority and waiting
requests age to reduce starvation. Queue waits expire after ten seconds. Existing
utility/status fallbacks remain active. Run one backend worker as configured.

An administrator can open `/api/v1/entities/admin/ai-status` on the hosted backend
while signed in. It reports active request category, queue depth, completions,
failures, rejected/expired requests and recent average service time. It exposes no
prompts, citizen identities, endpoint URLs or tokens. Counters reset on restart.
This measures backend requests, not the InstaBox host's CPU or memory; use the
InstaBox Metrics tab for host resource usage.

Citizen chat receives at most six distinct personal recorded memories. The player
away timeline groups the newest 24 recorded events and highlights new event types
since that browser's previous visit. These are factual, extractive digests; no
extra model calls or invented history. They do not cover events outside retained
history and are not a cross-device last-login record.
