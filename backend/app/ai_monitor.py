"""Owner diagnostics without exposing credentials or generating model traffic."""
from starlette.responses import HTMLResponse


def status_payload():
    from app.core.config import settings
    from app.application.services.provider_health import provider_health
    from app.application.services.inference_queue import inference_queue
    from app.application.services.recovery_service import status as recovery
    from app.application.services.instabox_lease import activity_lease
    from app.infrastructure.api.dependencies import get_entity_service
    health = provider_health.snapshot()
    providers = {}
    for name, configured in [('ollama', bool(settings.OLLAMA_MODEL)),
                             ('gemini', bool(settings.GEMINI_MODEL and settings.GEMINI_API_KEY.get_secret_value()))]:
        record = health.get(name, {})
        state = 'not configured' if not configured else 'not tested'
        if configured and record:
            state = 'cooldown' if record.get('retry_in_seconds') else 'retry on next request' if record.get('failures') else 'last request succeeded'
        providers[name] = dict(record, state=state)
    world = get_entity_service()._repository.get()
    citizens = [] if world is None else [
        {'name': entity.name, 'mode': entity.metadata.get('ai_mode', 'utility'),
         'decision': entity.metadata.get('llm_planner', {}).get('status', 'No model decision recorded')}
        for entity in world.entities.values()]
    return {**inference_queue.status(), 'providers': providers, 'citizens': citizens,
            'world_loaded': world is not None, 'recovery': dict(recovery), 'instabox_lease': dict(activity_lease.status)}


def monitor_page():
    return HTMLResponse('''<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>AI status · Aitizen Realm</title>
<style>body{margin:0;background:#0b1720;color:#e5ede9;font:16px system-ui}main{max-width:1000px;margin:auto;padding:32px 24px}a{color:#8cd6c2}header{display:flex;justify-content:space-between;align-items:center;gap:20px}button{background:#25483e;color:white;border:1px solid #659c87;border-radius:8px;padding:12px;cursor:pointer}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(240px,1fr));gap:16px}article{background:#142832;border:1px solid #30474f;padding:20px;border-radius:12px}p{color:#b6c6c8;line-height:1.6}table{width:100%;border-collapse:collapse}td,th{text-align:left;padding:14px 8px;border-bottom:1px solid #30474f;overflow-wrap:anywhere}.table{overflow:auto}h1{font-size:28px}small{color:#adc3c6}</style>
<main><header><h1>AI status</h1><a href="/admin/world">World settings</a><button id="refresh">Refresh</button></header>
<p id="notice" role="status">Loading status…</p><div id="providers" class="grid"></div>
<p id="queue"></p><p id="recovery"></p><small>Local recovery needs persistent storage to survive host replacement. Keep durable world saves. Provider checks occur only when citizens make requests; this page does not keep Ollama awake.</small>
<h2>Citizens</h2><div class="table"><table><thead><tr><th>Citizen</th><th>Assigned mode</th><th>Latest planner status</th></tr></thead><tbody id="citizens"></tbody></table></div>
<p>Assigned mode is a preference, not proof that a model is currently controlling an action. Urgent needs and unavailable models use utility decisions.</p></main>
<script>
const el=id=>document.getElementById(id);
function add(parent,tag,text){const n=document.createElement(tag);n.textContent=text;parent.append(n);return n}
async function refresh(){el('refresh').disabled=true;try{
const r=await fetch('/api/v1/entities/admin/ai-status',{cache:'no-store'});if(!r.ok)throw Error(r.status===401?'Sign in as administrator again.':'Status unavailable. Try again.');const d=await r.json();
el('notice').textContent=(d.world_loaded?'World loaded':'No world loaded')+' · Updated '+new Date().toLocaleTimeString();el('providers').replaceChildren();
for(const [name,p] of Object.entries(d.providers)){const card=add(el('providers'),'article','');add(card,'h2',name==='ollama'?'Ollama':'Gemini');add(card,'p',p.state);if(p.error)add(card,'p','Last failure: '+p.error);if(p.retry_in_seconds)add(card,'p','Retry eligible in '+p.retry_in_seconds+' seconds');if(p.last_success)add(card,'small','Last success: '+new Date(p.last_success).toLocaleString())}
el('queue').textContent='Queue: '+d.waiting+' waiting · Active: '+(d.active||'none')+' · Completed: '+d.completed+' · Failed: '+d.failed+' · InstaBox: '+d.instabox_lease.state;
el('recovery').textContent='Local recovery: '+d.recovery.state+' · Last saved tick: '+(d.recovery.last_saved_tick??'none')+' · Restored tick: '+(d.recovery.restored_tick??'none');
el('citizens').replaceChildren();for(const c of d.citizens){const row=add(el('citizens'),'tr','');for(const value of [c.name,c.mode,c.decision])add(row,'td',value)}
}catch(e){el('notice').textContent=e.message}finally{el('refresh').disabled=false}}
el('refresh').onclick=refresh;refresh();
</script></html>''', headers={'Cache-Control': 'no-store'})
