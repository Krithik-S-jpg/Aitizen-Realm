"""Player-only dashboard presentation and shared landscape arrival scene."""
from pathlib import Path
import re
import secrets
from starlette.responses import HTMLResponse, RedirectResponse
from app.player_dashboard import esc

CSS = '''
h1:focus{outline:none}.looks{display:grid;grid-template-columns:repeat(auto-fit,minmax(95px,1fr));gap:10px;margin:18px 0}.look{display:flex;align-items:center;flex-direction:column;padding:10px;border:1px solid #38524a;border-radius:12px;cursor:pointer}.look:has(input:checked){background:#304b3d;border-color:#c7d8a5}.look img{object-fit:contain;image-rendering:pixelated}.profile-input{display:block;width:100%;padding:10px;border-radius:8px;border:1px solid #48605b;background:#0c1d20;color:#e4ebe5;margin-top:8px}*{box-sizing:border-box}body{margin:0;background:#0b1519;color:#e4ebe5;font:14px/1.6 system-ui,sans-serif}a{color:inherit;text-decoration:none}button,textarea{font:inherit}button,a.primary{cursor:pointer}button:focus-visible,a:focus-visible,textarea:focus-visible{outline:2px solid #e7c88f;outline-offset:4px}.shell{display:grid;grid-template-columns:220px 1fr;min-height:100vh}.sidebar{padding:32px 24px;border-right:1px solid #ffffff10;background:#101e22;display:flex;flex-direction:column;gap:36px}.brand{letter-spacing:.18em;font-size:12px;color:#e4cf9f}.brand b{font-size:28px;display:block;letter-spacing:-.04em;color:#e2ebe1}.sidebar nav{display:grid;gap:8px}.sidebar nav a{padding:12px 15px;border-radius:9px;color:#92aaa5}.sidebar nav a:hover,.sidebar nav a:first-child{background:#213b38;color:#d6e9cc}.owner{margin-top:auto;color:#839a97;font-size:12px}.content{min-width:0;padding:26px clamp(20px,4vw,64px) 60px}.top{display:flex;justify-content:space-between;align-items:center;gap:16px;border-bottom:1px solid #ffffff12;padding-bottom:20px}.top span{color:#8fa6a1}.quiet{background:transparent;color:#b6c8c2;border:1px solid #ffffff20;border-radius:8px;padding:8px 14px}.hero{position:relative;overflow:hidden;padding:38px;margin:30px 0 24px;border:1px solid #48615b;border-radius:20px;background:radial-gradient(ellipse at 100% 0,#46634e66,transparent 60%),linear-gradient(120deg,#1c3435,#142326)}.hero:after{content:'';position:absolute;right:-40px;bottom:-100px;width:400px;height:220px;border:1px solid #a5bb8630;border-radius:50%;transform:rotate(-18deg);pointer-events:none}.eyebrow{text-transform:uppercase;letter-spacing:.18em;font-size:10px;color:#c8b98e}h1{font:clamp(30px,4vw,48px)/1.15 Georgia,serif;margin:12px 0}h2{font:25px Georgia,serif;margin:0 0 8px}h3{font-size:14px;margin:0}.muted{color:#92aaa5}p{margin:8px 0 18px}.primary{display:inline-block;background:#d0dfb0;color:#1c3027;border:0;border-radius:9px;padding:12px 20px;font-weight:600}.badge{display:inline-flex;align-items:center;gap:8px;border:1px solid #60786555;background:#283f32;color:#c8dcae;border-radius:30px;padding:5px 12px;font-size:11px}.badge:before{content:'';width:6px;height:6px;background:currentColor;border-radius:50%}.waiting{background:#3b3325;color:#dec491}.metrics{display:grid;grid-template-columns:repeat(4,1fr);gap:14px}.metric,.panel{border:1px solid #ffffff12;background:#132329;border-radius:14px}.metric{padding:20px}.metric small{display:block;color:#8fa7a2;font-size:10px;letter-spacing:.12em;text-transform:uppercase}.metric strong{display:block;font-size:22px;font-weight:500;margin:9px 0;overflow-wrap:anywhere}.metric span{font-size:12px;color:#809b92}.columns{display:grid;grid-template-columns:minmax(0,1.6fr) minmax(280px,1fr);gap:22px;margin-top:24px}.panel{padding:24px;margin-bottom:22px;min-width:0;scroll-margin-top:20px}.panel-head{display:flex;align-items:center;justify-content:space-between;gap:12px;margin-bottom:20px}.avatar{width:46px;height:46px;display:grid;place-items:center;border-radius:50%;background:#344d42;color:#e6d5ab;font:24px Georgia}.identity{display:flex;align-items:center;gap:14px}.map{width:100%;height:610px;border:0;border-radius:12px;background:#0c191c}.needs{display:grid;grid-template-columns:1fr 1fr;gap:18px;margin-top:22px}.need label{display:flex;justify-content:space-between;font-size:12px;color:#b5c7bf}.track{height:6px;background:#24373b;border-radius:6px;margin-top:8px;overflow:hidden}.fill{height:100%;background:#93bba5;border-radius:6px}.memory{padding:14px 0 14px 18px;border-left:1px solid #60715a;position:relative}.memory:before{content:'';position:absolute;left:-4px;top:23px;width:7px;height:7px;border-radius:50%;background:#b8c494}.memory p{margin:0}.chat-log{max-height:440px;overflow:auto;padding:4px 0;display:flex;flex-direction:column;gap:12px}.message{max-width:92%;padding:12px 15px;border-radius:14px 14px 14px 3px;background:#20373c;overflow-wrap:anywhere}.message.user{align-self:flex-end;background:#314b3c;border-radius:14px 14px 3px 14px}.message small{color:#a9c4b3;font-size:10px}.message p{margin:4px 0}.compose{margin-top:22px}textarea{display:block;width:100%;resize:vertical;min-height:90px;color:#e4ebe5;background:#0b1a1e;border:1px solid #3e5755;border-radius:10px;padding:12px;margin:8px 0 12px}.empty{padding:28px 8px;text-align:center;color:#9bb0a8}.empty .symbol{font-size:34px;color:#d2c194;margin-bottom:14px}.arrival{position:fixed;inset:0;z-index:100;background:#091b23;transition:opacity .6s}.arrival iframe{width:100%;height:100%;border:0}.arrival .skip{position:absolute;right:24px;top:20px;background:#182e31;color:#e5d6ac;border:1px solid #8c9678;border-radius:30px;padding:10px 18px}.arrival.leaving{opacity:0;pointer-events:none}.footnote{font-size:11px;color:#8ba198}.world-status{display:flex;gap:12px;align-items:center}.reveal{animation:arrive .6s ease both}@keyframes arrive{from{opacity:0;transform:translateY(8px)}to{opacity:1;transform:none}}@media(max-width:1050px){.shell{grid-template-columns:170px 1fr}.sidebar{padding:26px 16px}.columns{grid-template-columns:1fr}.metrics{grid-template-columns:1fr 1fr}.map{height:580px}}@media(max-width:600px){.shell{display:block}.sidebar{padding:16px 20px;gap:14px;border-right:0}.brand b{font-size:20px;display:inline;margin-right:12px}.sidebar nav{display:flex;overflow:auto;gap:4px}.sidebar nav a{padding:8px 12px;white-space:nowrap}.owner{display:none}.content{padding:18px 16px}.hero{padding:24px;margin-top:20px}.panel{padding:18px}.metric{padding:14px}.metric strong{font-size:18px}.map{height:560px}.top{font-size:12px}}@media(prefers-reduced-motion:reduce){*,*:before,*:after{animation:none!important;transition:none!important}}

.bond-portrait{width:46px;height:62px;object-fit:contain;float:left;margin-right:14px;image-rendering:pixelated}.relationship{min-height:104px}.relationship .badge{float:none;margin-left:10px}.hero .primary{box-shadow:0 4px 18px #0003}.needs .track{height:8px}.panel-head .identity{min-width:0}.identity h2{overflow-wrap:anywhere}.memory{overflow-wrap:anywhere}
'''
CSS += """
.relationship{padding:16px 0;border-bottom:1px solid #ffffff16}.relationship .badge{float:right}.new-event{border-left:3px solid #d8c78f;background:#a9bc7510}.new-event:after{content:"NEW";font-size:9px;color:#d8c78f}body{background:radial-gradient(ellipse at 90% 0,#23392b55,transparent 45%),#0b1417}.content{max-width:1600px;width:100%;margin:auto}.sidebar{position:sticky;top:0;height:100vh}.hero.citizen-hero{display:grid;grid-template-columns:220px 1fr;gap:36px;padding:24px 36px;background:linear-gradient(125deg,#243b32,#112225 65%);min-height:290px}.hero:after{display:none}.portrait-stage{position:relative;display:flex;align-items:center;justify-content:center;min-height:230px;border-radius:50% 50% 14px 14px;background:radial-gradient(ellipse at 50% 75%,#9eae6540,transparent 65%);border-bottom:1px solid #c9d9a950}.citizen-portrait{height:210px;width:170px;object-fit:contain;image-rendering:pixelated;filter:drop-shadow(0 15px 12px #0007)}.stage-caption{position:absolute;bottom:0;font-size:9px;letter-spacing:.2em;color:#c4cfa9}.hero-copy{align-self:center}.hero h1{font-size:clamp(32px,4vw,52px);margin:12px 0}.studio-link{display:inline-block;margin-top:18px;font-size:12px;color:#d4c79c}.world-status{flex-wrap:wrap}.metrics{gap:12px}.metric{border-top:2px solid #718c67;padding:16px 20px}.metric strong{font-size:18px}.map{height:460px}.panel{background:linear-gradient(145deg,#172a2c,#102023)}.sidebar nav a:first-child{background:transparent;color:#92aaa5}.sidebar nav a.active{background:#29453b;color:#e0e9ce;border-left:2px solid #d4c28f}.connection-note{font-size:12px;color:#b6c8b5;padding:12px 0}.waiting-orbit{width:100px;height:100px;border:1px solid #b8c99a55;border-radius:50%;display:grid;place-items:center}.waiting-orbit span{width:48px;height:48px;border:1px solid #c9d9a9;transform:rotate(45deg);animation:orbit 18s linear infinite}.studio-preview{display:flex;gap:22px;align-items:center;padding:18px;background:#0b1b1d;border-radius:14px;margin:18px 0}.studio-preview img{width:100px;height:140px;object-fit:contain;image-rendering:pixelated}.look{transition:background .18s,transform .18s}.look:hover{transform:translateY(-3px);background:#294338}.look img{filter:drop-shadow(0 7px 5px #0005)}.studio-actions{display:flex;gap:12px;align-items:center;margin-top:18px}.fill{transition:width .4s}.fill.warning{background:#dfad70}.fill.danger{background:#de8276}@keyframes orbit{to{transform:rotate(405deg)}}@media(max-width:700px){.sidebar{position:static;height:auto}.hero.citizen-hero{grid-template-columns:100px 1fr;padding:20px;gap:16px;min-height:220px}.portrait-stage{min-height:180px}.citizen-portrait{width:100px;height:155px}.hero h1{font-size:30px}.stage-caption{font-size:7px}.map{height:400px}}@media(prefers-reduced-motion:reduce){.waiting-orbit span{animation:none}.look{transition:none}}
"""
PORTAL_JS = r"""
(()=>{
 const links=[...document.querySelectorAll('.sidebar nav a')];
 const activate=()=>links.forEach(a=>a.classList.toggle('active',a.hash===(location.hash||'#overview')));
 activate();addEventListener('hashchange',activate);
 const form=document.querySelector('form[action="/account/customize"]');
 if(form){const img=document.querySelector('#studio-image'),name=document.querySelector('#studio-name');
 const sources=new Map();
 const faces=new Map();
 function express(node,closed){
  const f=faces.get(node);
  if(!f)return;
  const {ctx,original,w,h}=f;
  ctx.putImageData(original,0,0,0,0,w,Math.ceil(h*.15));
  const x=w*.55,y=h*.074;
  ctx.strokeStyle='#51392b';ctx.lineWidth=1.3;
  if(closed){
   ctx.fillStyle='#ab8061';ctx.fillRect(x-4,y-2,8,3);
   ctx.beginPath();ctx.moveTo(x-3,y);ctx.lineTo(x+3,y);ctx.stroke();
  }
  const mood=node.dataset.mood||0;
  ctx.beginPath();ctx.moveTo(x-2,h*.108);ctx.quadraticCurveTo(x+1,h*.108+Number(mood),x+4,h*.108);ctx.stroke();
 }
 setInterval(()=>{
  if(document.hidden||matchMedia('(prefers-reduced-motion: reduce)').matches)return;
  faces.forEach((f,n)=>{if(f.ctx.canvas.getBoundingClientRect().bottom>0)express(n,true);});
  setTimeout(()=>faces.forEach((f,n)=>express(n,false)),125);
 },4100);
 function paint(node,base,v){
  if(!node)return;
  const src='/account/portrait/'+base;
  let pic=sources.get(src);
  if(!pic){pic=new Image();sources.set(src,pic);pic.src=src;}
  node.dataset.render=JSON.stringify([base,v]);
  const ticket=node.dataset.render;
  const draw=()=>{
   if(node.dataset.render!==ticket)return;
   const cv=document.createElement('canvas'),w=cv.width=pic.naturalWidth,h=cv.height=pic.naturalHeight,ctx=cv.getContext('2d');
   ctx.drawImage(pic,0,0);
   const pixels=ctx.getImageData(0,0,w,h),d=pixels.data;
   const rgb=hex=>hex.slice(1).match(/../g).map(n=>parseInt(n,16));
   const hair=rgb(v.hair_color),cloth=rgb(v.clothing_color);
   for(let i=0;i<d.length;i+=4){

    const x=(i/4%w)/w-.52,y=Math.floor(i/4/w)/h,L=Math.min(1.7,Math.max(.23,(d[i]*.3+d[i+1]*.59+d[i+2]*.11)/109));
    const strand=x+.037+.022*Math.sin(y*14)+.006*Math.sin(y*42)+.003*Math.sin(y*77);
    const tail=v.hair=='long'?.295:v.hair=='tied'?.218:0;
    if(y>.03&&y<tail&&x<-.04&&Math.abs(strand)<(v.hair=='long'?.035:.019)*Math.min(1,(y-.03)*22,(tail-y)*10)){
     for(let k=0;k<3;k++)d[i+k]=hair[k]*(.75+.3*Math.cos(strand*95)+.18*Math.sin(strand*712+y*30));
     d[i+3]=255;continue;
    }
    if(v.clothing=='dress'&&y>.47&&y<.76&&Math.abs(x+.025)<.105+(y-.47)*.3){
     for(let k=0;k<3;k++)d[i+k]=cloth[k]*(.8+.13*Math.sin(x*79+y*5)+.08*Math.cos(x*133-y*9));
     d[i+3]=255;continue;
    }
    if(!d[i+3])continue;
    let c=null;
    if(v.hair!='bald'&&(y<(v.hair=='cropped'?.036:.061)||(x<-.045&&y<(v.hair=='long'?.31:v.hair=='tied'?.21:.11))))c=hair;
    else if(y<.16||(d[i]>d[i+1]*1.18&&d[i+1]>d[i+2]*1.1&&Math.abs(x)>.14&&y<.55)){
     const tone=({fair:1.28,light:1.14,medium:1,tan:.87,brown:.68,deep:.48})[v.skin];
     for(let k=0;k<3;k++)d[i+k]*=tone*(y>.09&&y<.14?(v.face=='round'?1.09:v.face=='angular'?.86:1):1);
     if(v.hair=='bald'&&y<.06)c=[204,145,102].map(n=>n*tone);
     if(v.facial_hair!='none'&&y>.105&&y<.149&&x>-.038)c=v.facial_hair=='beard'?hair:hair.map((n,k)=>(n+d[i+k])/2);
     if(y>.072&&y<.085&&Math.abs(x-.04)<.013)c=rgb(({brown:'#402810',green:'#337744',blue:'#3377bb',grey:'#888888',hazel:'#89662d'})[v.eyes]);
    }else if(y<(v.clothing=='dress'?.78:v.clothing=='workwear'?.48:.55)){
     c=cloth;
     if(v.clothing=='workwear'&&(Math.abs(Math.abs(x)-.07)<.018||Math.abs(y-.42)<.015))c=[84,54,33];
     if(v.clothing=='dress'&&Math.abs(y-.72)<.015)c=cloth.map(n=>n*1.6);
    }else if(y>(v.footwear=='boots'?.8:.92))c=[82,51,31].map(n=>n*(v.footwear=='sandals'?1.7:v.footwear=='shoes'?.65:1));
    if(c)for(let k=0;k<3;k++)d[i+k]=c[k]*L;
   }
   ctx.putImageData(pixels,0,0);
   cv.className=node.className;cv.setAttribute('role','img');cv.setAttribute('aria-label',node.alt||'Citizen preview');
   if(node.id==='studio-image'){cv.style.width='112px';cv.style.height='auto';}
   if(node.preview)node.preview.remove();
   node.hidden=true;node.style.display='none';node.after(cv);node.preview=cv;
   faces.set(node,{ctx,original:pixels,w,h});express(node,false);
  };
  if(pic.naturalWidth)draw();else pic.addEventListener('load',draw,{once:true});
 }
 const preview=()=>{const v=Object.fromEntries(new FormData(form));paint(img,v.avatar_id,v);name.textContent=v.name||'Your citizen';};
 form.addEventListener('input',preview);form.addEventListener('reset',()=>setTimeout(preview,0));preview();
 const initial=Object.fromEntries(new FormData(form));paint(document.querySelector('.citizen-portrait'),initial.avatar_id,initial);}
 const chat=document.querySelector('.compose');if(chat)chat.addEventListener('submit',()=>{const b=chat.querySelector('button');b.disabled=true;b.textContent='Waiting for reply…';});
 let pending=false;
 const poll=async()=>{if(document.hidden||pending)return;pending=true;try{const r=await fetch('/account/status?details=1',{credentials:'same-origin',cache:'no-store'});if(r.status===401){document.querySelector('#live-status').textContent='Session expired · sign in again';return;}if(!r.ok)throw Error();const d=await r.json();document.querySelector('#live-status').textContent=d.status;
 if(d.citizen){const c=d.citizen,p=document.querySelector('.citizen-portrait');if(p){p.dataset.mood=c.needs&&(c.needs.energy<30||c.needs.hunger>65||c.needs.health<50)?-3:2;express(p,false);if(c.appearance){const key=JSON.stringify([c.avatar,c.appearance]);if(p.dataset.render!==key)paint(p,c.avatar,c.appearance);}else if(!p.dataset.render)p.src='/account/portrait/'+encodeURIComponent(c.avatar);p.alt=c.name;}document.querySelector('.hero h1').textContent=c.name;
 const metrics=document.querySelectorAll('.metric strong');if(metrics.length===4){metrics[1].textContent=c.name;metrics[2].textContent=c.activity;metrics[3].textContent=c.memories;}
 for(const [key,value] of Object.entries(c.needs)){const n=document.querySelector('[data-need="'+key+'"]');if(!n)continue;n.querySelector('label span').textContent=Math.round(value)+'/100';n.querySelector('[role="meter"]').setAttribute('aria-valuenow',value);const fill=n.querySelector('.fill');fill.style.width=value+'%';const risk=(key==='hunger'||key==='thirst')?value:100-value;fill.classList.toggle('warning',risk>=50&&risk<75);fill.classList.toggle('danger',risk>=75);}}
 let n=document.querySelector('#availability-note');if(!n){n=document.createElement('div');n.id='availability-note';n.className='connection-note';document.querySelector('.hero-copy').append(n);}n.textContent=d.joined?'Updated just now':d.accepting?'The world is open. Refresh to join.':d.loaded?'World loaded · new players are not being accepted yet.':'Waiting for the administrator to load a world.';if(d.accepting&&!document.querySelector('form[action="/account/join"]')&&!d.joined){const a=document.createElement('a');a.href='/account';a.className='quiet';a.textContent='World ready · refresh';n.append(' ',a);}}catch(e){document.querySelector('#live-status').textContent='Reconnecting…';}finally{pending=false;}};
 setInterval(poll,15000);document.addEventListener('visibilitychange',()=>{if(!document.hidden)poll();});
})();
"""



from app.domain.models.appearance import adult_base

def dashboard(user, world=None, entity=None, notice=''):
    ready = world is not None
    joined = entity is not None
    world_name = esc(world.shared_world.name) if ready else 'Shared world not set'
    name = esc(entity.name) if joined else esc(user['name'])
    state = esc(str(entity.metadata.get('state', 'Idle')).replace('_', ' ').title()) if joined else 'Waiting'
    action = world.actions.get(world.active_actions.get(str(entity.id), '')) if joined else None
    if action:
        state = esc(action.action_type.value.replace('_', ' ').title())
    status = ('Citizen active' if entity.active else 'Citizen inactive') if joined else ('Ready to join' if ready and world.shared_world.accepting_players else ('World closed to new players' if ready else 'Awaiting world'))
    if joined:
        cta = '<a class="primary" href="/game/">Follow my citizen ↗</a>'
    elif ready and world.shared_world.accepting_players:
        cta = '<form method="post" action="/account/join"><button class="primary">Join this world →</button></form>'
    else:
        cta = '<a class="quiet" href="/account">Check availability</a>'
    from app.player_customization import form
    customization = form(entity) if joined else ''
    needs = ''
    if joined and entity.needs:
        for key in ('health', 'energy', 'hunger', 'thirst'):
            value = max(0, min(100, float(getattr(entity.needs, key))))
            needs += f'<div class="need" data-need="{key}"><label>{key.title()}<span>{value:.0f}/100</span></label><div class="track" role="meter" aria-label="{key}" aria-valuemin="0" aria-valuemax="100" aria-valuenow="{value}"><div class="fill" style="width:{value}%"></div></div></div>'
    episodes = sorted(world.episodes.get(str(entity.id), []), key=lambda e: e.importance, reverse=True)[:6] if joined else []
    memories = ''.join('<div class="memory"><p>'+esc(e.summary)+'</p></div>' for e in episodes)
    history = ''.join('<div class="message '+('user' if m.get('role') == 'user' else '')+'"><small>'+('You' if m.get('role') == 'user' else name)+'</small><p>'+esc(m.get('content', ''))+'</p></div>' for m in entity.metadata.get('player_chat', [])[-12:]) if joined else ''
    map_panel = '<iframe class="map" title="Citizen map and live needs" src="/account/view"></iframe><p class="footnote">Live local map · refreshes every 5 seconds · gold marks your citizen. Surface terrain is shown for all observation layers.</p>' if joined else '<div class="empty"><div class="symbol">◇</div><h2>'+('Your place in the realm' if ready else 'The realm is being prepared')+'</h2><p>'+esc(notice or ('Join to meet your citizen.' if ready and world.shared_world.accepting_players else 'The administrator will open the shared world here.'))+'</p>'+cta+'</div>'
    chat = '<div class="chat-log">'+(history or '<div class="empty">Start a conversation with '+name+'.</div>')+'</div><form class="compose" method="post" action="/account/chat"><label for="message">Message your citizen</label><textarea id="message" name="message" maxlength="1000" required placeholder="What did you discover today?"></textarea><button class="primary">Send message →</button></form><p class="footnote">Chat does not issue commands. Replies fall back to simulation status when the model is unavailable.</p>' if joined and entity.active else '<div class="empty">'+('This citizen is inactive.' if joined else 'Chat opens when you join the shared world.')+'</div>'
    metrics = [('World', world_name, 'One shared realm'), ('Citizen', name if joined else 'Not linked yet', status), ('Activity', state, 'Live activity'), ('Memories', str(len(world.episodes.get(str(entity.id), []))) if joined else '—', 'Significant experiences')]
    portrait = '<img class="citizen-portrait" src="/account/portrait/'+esc(adult_base(entity))+'" alt="'+name+'">' if joined else '<div class="waiting-orbit" aria-hidden="true"><span></span></div>'
    hero = '<section class="hero citizen-hero"><div class="portrait-stage">'+portrait+'<span class="stage-caption">'+('YOUR CITIZEN' if joined else 'YOUR NEXT CHAPTER')+'</span></div><div class="hero-copy"><span class="eyebrow">'+world_name+'</span><h1>'+name+'</h1><p class="muted">'+(state+' · '+esc(entity.gender.title())+' · '+esc(entity.diet.title()) if joined else 'Your citizen will join when the shared world opens.')+'</p><div class="world-status"><span id="live-status" class="badge '+('' if joined else 'waiting')+'" role="status">'+status+'</span>'+cta+'</div><a class="studio-link" href="#customize">'+('Edit appearance & name' if joined else 'Explore appearances')+' →</a></div></section>'
    if not joined:
        from app.player_customization import APPEARANCES
        customization = '<section class="panel" id="customize"><span class="eyebrow">Character studio</span><h2>Find your character</h2><p class="muted">Preview the available appearances. Saving opens after you join.</p><div class="looks">'+''.join('<div class="look"><img loading="lazy" src="/account/portrait/'+key+'" alt="'+label+'" width="70" height="90"><span>'+label+'</span></div>' for key,label in APPEARANCES)+'</div></section>'
    from app.player_life import panels, SCRIPT
    life_panels = panels(user, world, entity)
    replay_link = '<a href="#realm-replay">Realm atlas</a>' if 'id="realm-replay"' in life_panels else ""
    nonce = secrets.token_urlsafe(24)
    body = '<div class="shell"><aside class="sidebar"><a class="brand" href="/account"><b>AR.</b>AITIZEN REALM</a><nav aria-label="Dashboard"><a href="#overview">Overview</a><a href="#citizen">My citizen</a><a href="#customize">Customize</a>' + replay_link + '<a href="#legacies">Lives &amp; Legacies</a><a href="#timeline">Life story</a><a href="#relationships">Relationships</a><a href="#memories">Memories</a><a href="#conversation">Conversation</a></nav><div class="owner">Your citizen, their own story.<br>World settings are managed by the administrator.</div></aside><div class="content"><div class="top"><span>Player space / Overview</span><form method="post" action="/account/logout"><button class="quiet">Sign out</button></form></div><main id="overview" class="reveal">'+('<p role="status" class="badge">'+esc(notice)+'</p>' if notice else '')+hero+'<div class="metrics">'+''.join('<div class="metric"><small>'+k+'</small><strong>'+v+'</strong><span>'+sub+'</span></div>' for k,v,sub in metrics)+'</div><div class="columns"><div><section class="panel" id="citizen"><div class="panel-head"><div class="identity"><div class="avatar">'+esc((entity.name if joined else user['name'])[:1])+'</div><div><h2>'+('Your citizen' if joined else 'Shared world')+'</h2><span class="muted">'+name+'</span></div></div></div>'+map_panel+'</section>'+customization+life_panels+'<section class="panel" id="memories"><h2>What stays with them</h2><p class="muted">Recorded experiences, ordered by importance</p>'+(memories or '<div class="empty">Discoveries and meaningful experiences will appear here.</div>')+'</section></div><div><section class="panel"><h2>At a glance</h2><p class="muted">'+state+'</p><div class="needs">'+needs+'</div><p class="footnote">'+('Hunger and thirst: lower is better. Updates every 15 seconds while this page is visible.' if joined else 'Needs appear when your citizen joins.')+'</p></section><section class="panel" id="conversation"><span class="eyebrow">Talk to your citizen</span><h2>A word with '+name+'</h2>'+chat+'</section></div></div></main></div></div>'
    script = SCRIPT + PORTAL_JS + '''(()=>{try{if(sessionStorage.getItem('realm-dashboard-arrived'))return;}catch(e){}document.querySelector('.shell').inert=true;const cover=document.createElement('div');cover.className='arrival';cover.innerHTML='<iframe title="Animated realm arrival" src="/account/arrival"></iframe><button class="skip">Enter dashboard →</button>';document.body.append(cover);const button=cover.querySelector('button');button.focus();button.onclick=()=>{try{sessionStorage.setItem('realm-dashboard-arrived','1');}catch(e){}cover.classList.add('leaving');setTimeout(()=>{cover.remove();document.querySelector('.shell').inert=false;document.querySelector('h1').tabIndex=-1;document.querySelector('h1').focus();},600);};})();'''
    return HTMLResponse('<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Your citizen · Aitizen Realm</title><style>'+CSS+'</style><body>'+body+'<script nonce="'+nonce+'">'+script+'</script></body></html>',headers={'Cache-Control':'no-store','Content-Security-Policy':"default-src 'none'; style-src 'unsafe-inline'; script-src 'nonce-"+nonce+"'; connect-src 'self'; img-src 'self'; frame-src 'self'; form-action 'self'; frame-ancestors 'self'",'Referrer-Policy':'same-origin'})


async def arrival(request):
    from app.player_accounts import identity
    if not identity(request):
        return RedirectResponse('/account', status_code=303)
    # Use the shipped scene without loading the Godot engine or game assets.
    source = (Path(__file__).resolve().parents[1] / 'web' / 'index.html').read_text(encoding='utf-8')
    source = re.split(r'<script src="[^"]+"></script><script>', source, maxsplit=1)[0]
    source = source.replace('Connecting…', 'Your realm awaits').replace('<span id="amount">—</span>', '')
    source = re.sub(r'<progress[^>]*></progress>', '', source)
    source += '</body></html>'
    return HTMLResponse(source, headers={'Cache-Control':'no-store','Content-Security-Policy':"default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; frame-ancestors 'self'"})
