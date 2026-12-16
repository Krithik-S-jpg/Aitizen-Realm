"""Account replay uses only public regional totals and recorded world events."""
import json
from html import escape


def replay(world):
    frames = getattr(world, "ecology", {}).get("census", [])[-32:]
    if not frames:
        return ""
    events = getattr(world, "legacies", {}).get("history", [])[-96:]
    data = dict(frames=frames, villages=world.ecology.get("village_census", [])[-32:],
                events=[[e["day"], e["text"], e.get("id"), e.get("cause")] for e in events],
                width=max(1, getattr(world, "width", 0) or 0),
                height=max(1, getattr(world, "height", 0) or 0))
    return '<section class="panel" id="realm-replay" data-record="'+escape(json.dumps(data,separators=(",",":")))+'">'+r"""
<style>
#realm-replay .controls{display:flex;align-items:center;gap:8px;flex-wrap:wrap}
#realm-replay button{padding:9px 13px;min-height:40px}
#realm-replay button:disabled{opacity:.45}
#realm-replay canvas{display:block;width:100%;height:auto;margin:14px 0;border-radius:12px;background:#0b1e21;cursor:crosshair}
#realm-replay input{width:100%;padding:0;accent-color:#e5bc74;margin:12px 0}
#realm-replay output{font-variant-numeric:tabular-nums}
#realm-replay .news{max-height:10rem;overflow:auto}
</style>
<span class="eyebrow">Civilization replay</span>
<h2>Realm atlas</h2>
<output id="atlas-day"></output>
<canvas width="800" height="440" tabindex="0" aria-label="Historical map. Select a region or use arrow keys to inspect it."></canvas>
<small style="color:#86cea0">Forest</small> · <small style="color:#f2c37d">Structures</small> · <small style="color:#c8ecff">Residents</small>
<p class="muted" id="atlas-region" aria-live="polite">Select a region to inspect it.</p>
<input type="range" aria-label="Recorded day" min="0" step="1">
<div class="controls">
<button class="quiet" type="button">Previous</button>
<button class="primary" type="button">Play</button>
<button class="quiet" type="button">Next</button>
<button class="quiet" type="button">Latest</button>
</div>
<p><label>Compare with <select id="atlas-base"><option value="">Previous record</option></select></label></p>
<p id="atlas-report" aria-live="polite"></p>
<details><summary>Village profiles</summary><div id="atlas-villages"></div></details>
<h3>Recorded events</h3>
<div class="news"></div>
<small class="muted">Daily samples · 8 × 8 tiles per region · playback leaves the live world running.</small>
</section>"""


SCRIPT = r"""
(()=>{
 const root=document.getElementById('realm-replay');
 if(!root)return;
 const {frames,events,villages,width,height}=JSON.parse(root.dataset.record);
 const byId=new Map(events.filter(e=>e[2]!=null).map(e=>[e[2],e]));
 const profiles=new Map(villages.map(([d,n,rows])=>[d,{n,rows}]));
 const base=root.querySelector('#atlas-base'),report=root.querySelector('#atlas-report');
 const settlements=root.querySelector('#atlas-villages');
 frames.forEach(([d],i)=>base.add(new Option('Day '+d,i)));
 function append(parent,tag,text){
   const el=document.createElement(tag);el.textContent=text;parent.append(el);return el;
 }
 function describe(i){
   const [d,,p,b]=frames[i],j=base.value===''?i-1:Number(base.value);
   const signed=n=>n>0?'+'+n:String(n);
   if(j<0||i===j)report.textContent=j<0?'First available census.':'Select a different day to compare.';
   else{
     const [start,,pop,built]=frames[j];
     report.textContent='Day '+start+' → '+d+' · Residents '+signed(p-pop)+' · Structures '+signed(b-built);
   }
   settlements.replaceChildren();
   const sample=profiles.get(d);
   if(!sample||!sample.n){
     append(settlements,'p',sample?'No settlements recorded.':'Village records unavailable for this day.');
     return;
   }
   if(sample.n>sample.rows.length)append(settlements,'small','Largest '+sample.rows.length+' of '+sample.n+' settlements');
   for(const [name,count,food,target,beds,policy,skills,partners] of sample.rows){
     append(settlements,'h3',name);
     append(settlements,'p',count+' residents · '+beds+' beds · Food '+food+' / '+target+
       (food<target?' (below reserve)':''));
     append(settlements,'p',(policy?policy+' · ':'')+skills+' discoveries · '+partners+' trading partners');
   }
 }
 function trace(event){
   const panel=append(news,'details','');
   append(panel,'summary',event[1]+' · Why?');
   const seen=new Set([event[2]]);
   let cause=event[3];
   if(cause==null)append(panel,'p','No cause recorded.');
   while(cause!=null){
     const prior=byId.get(cause);
     if(!prior||seen.has(cause)||prior[0]>event[0]){
       append(panel,'p','Earlier evidence unavailable.');break;
     }
     seen.add(cause);
     append(panel,'p','Day '+prior[0]+' · '+prior[1]);
     event=prior;cause=prior[3];
   }
 }
 const canvas=root.querySelector('canvas'),ctx=canvas.getContext('2d');
 const [prev,play,next,latest]=root.querySelectorAll('button');
 const range=root.querySelector('input'),day=root.querySelector('output');
 const detail=root.querySelector('#atlas-region'),news=root.querySelector('.news');
 const cols=Math.ceil(width/8),rows=Math.ceil(height/8);
 const step=Math.min(760/cols,400/rows),x0=(800-step*cols)/2,y0=(440-step*rows)/2;
 let chosen=null,timer=null,revision=0,cells=null;
 const cache=new Map();
 range.max=frames.length-1;
 function pause(){clearInterval(timer);timer=null;play.textContent='Play'}
 async function unpack(i){
   if(cache.has(i))return cache.get(i);
   const bytes=Uint8Array.from(atob(frames[i][4]),c=>c.charCodeAt(0));
   const stream=new Blob([bytes]).stream().pipeThrough(new DecompressionStream('deflate'));
   const data=await new Response(stream).json();
   const table=new Map(data.map(([x,y,p,b,t])=>[x+','+y,[p,b,t]]));
   cache.set(i,table);
   if(cache.size>4)cache.delete(cache.keys().next().value);
   return table;
 }
 function paint(){
   ctx.clearRect(0,0,800,440);
   if(!cells)return;
   ctx.fillStyle='#183638';ctx.fillRect(x0,y0,step*cols,step*rows);
   if(step>=10){
     ctx.strokeStyle='#234344';ctx.beginPath();
     for(let i=1;i<cols;i++){ctx.moveTo(x0+i*step,y0);ctx.lineTo(x0+i*step,440-y0)}
     for(let i=1;i<rows;i++){ctx.moveTo(x0,y0+i*step);ctx.lineTo(800-x0,y0+i*step)}
     ctx.stroke();
   }
   for(const [key,[p,b,t]] of cells){
     const [x,y]=key.split(',').map(Number),u=x0+x*step,v=y0+y*step;
     if(t){ctx.fillStyle='rgba(111,185,124,'+Math.min(.9,.17+Math.sqrt(t)*.14)+')';ctx.fillRect(u,v,step,step)}
     if(b){const s=Math.min(.72,.26+Math.sqrt(b)*.12)*step;ctx.fillStyle='#f2c37d';ctx.fillRect(u+.5*(step-s),v+.5*(step-s),s,s)}
     if(p){ctx.fillStyle='#c8ecff';ctx.strokeStyle='#143449';ctx.lineWidth=1.5;ctx.beginPath();ctx.arc(u+step*.5,v+step*.5,Math.max(2,Math.min(.35,.1+Math.sqrt(p)*.06)*step),0,2*Math.PI);ctx.fill();ctx.stroke()}
   }
   if(chosen){
     const [x,y]=chosen,counts=cells.get(chosen.join(','));
     ctx.strokeStyle='#fff5cf';ctx.lineWidth=2;ctx.strokeRect(x0+x*step,y0+y*step,step,step);
     const [p,b,t]=counts||[0,0,0];
     detail.textContent='Region '+(x+1)+', '+(y+1)+' · '+(!counts&&cells.size>=1024?'No region data':p+' residents · '+b+' structures · '+t+' trees');
   }
 }
 async function show(i){
   const token=++revision;
   range.value=i;prev.disabled=i===0;next.disabled=latest.disabled=i===frames.length-1;
   play.disabled=frames.length<2;
   if(next.disabled)pause();
   const [d,tick,p,b]=frames[i];
   range.setAttribute('aria-valuetext','Day '+d);
   day.textContent='Day '+d+' · '+p+' residents · '+b+' structures';
   news.replaceChildren();
   describe(i);
   for(const event of events)if(event[0]===d)trace(event);
   if(!news.childElementCount)append(news,'p','No retained events for this day.');
   try{
     const table=await unpack(i);if(token!==revision)return;
     cells=table;paint();
     if(!chosen)detail.textContent=cells.size>=1024?'Map may be partial · 1,024 region limit':'Select a region to inspect it.';
   }catch(e){
     if(token!==revision)return;
     pause();cells=null;paint();detail.textContent='Map unavailable for this day. Census totals are shown above.';
   }
 }
 function seek(n){pause();show(n)}
 base.onchange=()=>{pause();describe(+range.value)};
 news.onclick=()=>pause();
 settlements.parentElement.onclick=()=>pause();
 prev.onclick=()=>seek(+range.value-1);next.onclick=()=>seek(+range.value+1);
 latest.onclick=()=>seek(frames.length-1);range.oninput=()=>seek(+range.value);
 play.onclick=()=>{
   if(timer!==null){pause();return}
   if(next.disabled)show(0);
   play.textContent='Pause';timer=setInterval(()=>show(+range.value+1),1100);
 };
 canvas.onclick=e=>{
   const rect=canvas.getBoundingClientRect();
   const x=Math.floor(((e.clientX-rect.left)*800/rect.width-x0)/step);
   const y=Math.floor(((e.clientY-rect.top)*440/rect.height-y0)/step);
   if(x>=0&&x<cols&&y>=0&&y<rows){chosen=[x,y];paint()}
 };
 canvas.onkeydown=e=>{
   const delta={ArrowLeft:[-1,0],ArrowRight:[1,0],ArrowUp:[0,-1],ArrowDown:[0,1]}[e.key];
   if(!delta)return;
   e.preventDefault();e.stopPropagation();
   chosen=chosen?chosen.map((v,i)=>Math.max(0,Math.min((i?rows:cols)-1,v+delta[i]))):[0,0];paint();
 };
 document.addEventListener('visibilitychange',()=>{if(document.hidden)pause()});
 show(frames.length-1);
})();
"""
