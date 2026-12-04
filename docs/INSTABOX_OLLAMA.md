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
