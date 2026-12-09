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
