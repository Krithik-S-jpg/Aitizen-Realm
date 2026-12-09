# AI status and recovery

Sign in as owner, then open `/admin/ai`. The page reports provider outcomes,
assigned citizen modes, latest planner decisions, queue load and local recovery.
Use Refresh for an updated snapshot. No model calls or periodic pings are made.

A failed provider request starts a 10-second cooldown, doubling up to 120 seconds.
During cooldown callers use their existing fallback behavior. Once eligible,
the next real request tests recovery; a successful response clears the cooldown.
Ollama and Gemini have independent cooldowns. A recovered provider does not
change citizen assignments. Statistics reset when the backend restarts.

This does not prevent InstaBox sleep or extend hosting limits. Local recovery
already restores paused and needs persistent storage to survive host replacement.
Durable world saves remain necessary. The monitor never starts, loads or overwrites
a world. An assigned model is not proof that it supplied the current action.

## Optional InstaBox activity lease

Set `INSTABOX_API_KEY` (workspace API key, not the published-port token) and
`INSTABOX_MACHINE_ID` in the Render backend environment, then redeploy.
The backend requests a 300-second lease only when the simulation is RUNNING
and at least one citizen is assigned `local_llm`, with an Ollama model configured.
It renews every 120 seconds, checks demand every 15 seconds, and releases on
pause/stop or shutdown. Failed requests back off for 120 seconds. If the backend
dies, the last lease expires automatically. Each backend process owns a unique lease.
The admin AI status panel reports configuration, active lease and request failures.

This uses InstaBox's documented activity lease API, not a dummy ping loop.
It does not change plan limits, auto-start manually stopped machines or extend
maximum runtime. Render must itself be running to renew leases.
Reference: https://instabox.sh/docs/machines/auto-pause
