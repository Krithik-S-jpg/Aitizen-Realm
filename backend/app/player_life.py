"""Account-owned life history and directional relationship presentation."""
from app.player_dashboard import esc
from app import player_replay
from app.application.services.citizen_digest import event_digest


from app.domain.models.appearance import adult_base

def panels(user, world, entity):
    if entity is None or world is None:
        return ''
    home = getattr(world, "structures", {}).get(entity.metadata.get("assigned_home_id", ""))
    workplace = getattr(world, "structures", {}).get(entity.metadata.get("workplace_id", ""))
    def place(site):
        return esc(site.structure_type.value.replace('_', ' ').title()) + f" · ({site.x}, {site.y})" if site and site.completed else 'Not assigned'
    daily = '<section class="panel"><span class="eyebrow">Daily life</span><h2>Home and work</h2><p><strong>Home</strong> · '+place(home)+'</p><p><strong>Workplace</strong> · '+place(workplace)+'</p><p class="muted">'+esc(entity.metadata.get('daily_activity', 'Following personal needs and available work'))+'</p></section>'
    season = getattr(world, 'seasonal_life', {})
    if season:
        daily += '<section class="panel"><span class="eyebrow">Village seasons</span><h2>'+esc(str(season.get('season','')).title())+'</h2><p>'+esc(entity.metadata.get('seasonal_priority',''))+'</p></section>'
    episodes = sorted(world.episodes.get(str(entity.id), []), key=lambda e: (e.tick, str(e.id)), reverse=True)[:24]
    key = f"{user['uid']}:{getattr(world, 'seed', '')}:{entity.id}"
    rows = ''.join(
        f'<article class="memory life-event" data-tick="{e.tick}" data-kind="{esc(e.episode_type.value.replace("_", " "))}"><small class="muted">Tick {e.tick} · {esc(e.episode_type.value.title())}</small><p>{esc(e.summary)}</p></article>'
        for e in episodes
    )
    digest = '<p class="muted">'+esc(event_digest(episodes))+'</p>' if episodes else ''
    timeline = '<section class="panel" id="timeline" data-history-key="'+esc(key)+'"><span class="eyebrow">Your citizen’s story</span><h2>While you were away</h2><p id="visit-summary" class="muted">Latest recorded events · up to 24 entries</p>'+ digest + (rows or '<p class="empty">No recorded events yet.</p>')+'</section>'
    cards = []
    for bond in sorted(getattr(world, 'social_bonds', {}).values(), key=lambda b: b.last_interaction_tick, reverse=True):
        if bond.source_id != entity.id:
            continue
        other = world.entities.get(str(bond.target_id))
        if other is None:
            continue
        label = 'Friend' if bond.trust >= .35 and bond.familiarity >= .25 else 'Rival' if bond.trust <= -.15 else 'Strained' if bond.trust < 0 else 'Acquaintance'
        cards.append('<article class="relationship"><img class="bond-portrait" loading="lazy" src="/account/portrait/'+esc(adult_base(other))+'" alt=""><strong>'+esc(other.name)+'</strong><span class="badge">'+label+'</span><p class="muted">Familiarity '+str(round(bond.familiarity*100))+'% · Trust '+str(round(bond.trust*100))+'%</p><small class="muted">'+str(bond.interactions)+' recorded interactions · Tick '+str(bond.last_interaction_tick)+'</small></article>')
        if len(cards) >= 12:
            break
    from .player_legacies import journal
    return player_replay.replay(world) + journal(world, entity) + daily + timeline + '<section class="panel" id="relationships"><span class="eyebrow">People they know</span><h2>Relationships</h2><p class="muted">Your citizen’s recorded perspective</p>'+(''.join(cards) or '<p class="empty">Relationships appear after social encounters.</p>')+'</section>'


SCRIPT = player_replay.SCRIPT + r"""
(()=>{
 const slider=document.getElementById('legacy-range');
 if(!slider)return;
 const box=document.getElementById('legacy-events'),rows=[...box.children].reverse();
 function show(n){
   rows.forEach((row,i)=>row.hidden=i>=n);
   document.getElementById('legacy-number').value=rows[n-1].id.slice(7);
   box.scrollTop=0;
 }
 slider.addEventListener('input',()=>show(+slider.value));
 document.getElementById('legacies').addEventListener('click',e=>{
   const a=e.target.closest('a[href^="#legacy-"]');
   if(a){slider.value=rows.indexOf(document.getElementById(a.hash.slice(1)))+1;show(+slider.value);}
 });
})();
(()=>{const panel=document.querySelector('#timeline');if(!panel)return;try{
 const key='realm-visit:'+panel.dataset.historyKey,events=[...panel.querySelectorAll('[data-tick]')];
 const stored=localStorage.getItem(key),last=stored===null?null:Number(stored),latest=Math.max(0,...events.map(e=>Number(e.dataset.tick)));
 let count=0;const kinds={};for(const e of events){if(last!==null&&Number(e.dataset.tick)>last){e.classList.add('new-event');count++;const kind=e.dataset.kind;kinds[kind]=(kinds[kind]||0)+1;}}
 document.querySelector('#visit-summary').textContent=last===null?'Your latest recorded events · first visit on this browser':latest<last?'Earlier world checkpoint · showing recent history':count?count+' new recorded events: '+Object.entries(kinds).map(([k,n])=>n+' '+k).join(' · '):'No newer events in the latest recorded history';
 localStorage.setItem(key,String(latest));
}catch(e){}})();
"""
