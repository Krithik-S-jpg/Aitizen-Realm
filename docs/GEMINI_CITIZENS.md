# Gemini and Ollama citizens

Set GEMINI_API_KEY as a secret on the Render backend, and GEMINI_MODEL to an
Interactions-compatible model ID available in your Google AI Studio project.
Keep OLLAMA_MODEL, OLLAMA_BASE_URL and OLLAMA_API_KEY unchanged.
No Gemini key belongs in the browser export or InstaBox public port settings.

Citizens -> select citizen -> Actions & communication -> Use Gemini + fallback.
For a different citizen choose Use Ollama + fallback. Save the world to persist
these per-citizen choices. Existing worlds keep their existing AI modes.

Decisions, player chat and each speaker's generated dialogue use their selected
provider. Group expedition proposals use the group leader's provider. Urgent
survival decisions and failed/limited model calls keep utility fallback behavior.
Selecting Gemini shares that citizen's prompt, recorded context and chat with
Google. No API credentials are sent in prompts or URLs. Usage is subject to the
Google project's model access, quota and billing configuration; free use is not
guaranteed. No billing is enabled by this integration.

Integration uses the REST Interactions API (Api-Revision 2026-05-20), structured
response schemas for plans and non-stored interactions. Local mock tests do not
prove a live Google key/model combination works; verify a generated reply after
setting the environment variables.

Reference: https://ai.google.dev/gemini-api/docs/get-started
