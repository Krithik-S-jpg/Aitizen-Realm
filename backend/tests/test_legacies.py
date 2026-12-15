from types import SimpleNamespace as NS
from app.application.services import legacies as l
from app.application.services.seasonal_life import record
from app.application.services.conversation_topics import discuss
from app.domain.models.society import SocialBond, SocialGroup
from app.domain.models.world import World
from app.player_legacies import journal
from tests.test_community_routines import community


def test_witness_news_and_urgent_needs():
    w,a,b,d,service = community()
    l.dawn(w,0,1)
    record(w,1,'crop_loss','Flooded field',0,0)
    assert l.route_preference(w,a)(0,1)<0
    assert not l.life(w,b).get('report')
    discuss(service,w,a,b,2)
    assert l.life(w,b)['source']==a.name
    assert not l.news(w,b,a)
    opt=NS(goal_type=NS(value='GATHER'),score=.5,reason='')
    a.needs.health=a.needs.energy=a.needs.safety=100
    a.needs.hunger=a.needs.thirst=0
    l.weigh(w,a,[opt])
    assert opt.score==.62
    a.needs.thirst=98
    l.weigh(w,a,[opt])
    assert opt.score==.62
    l.dawn(w,10000,9)
    assert l.route_preference(w,a)(0,1)==0


def test_inheritance_and_bounded_checkpoint():
    w,a,b,*_=community()
    b.metadata['parent_ids']=[str(a.id)]
    a.metadata['ambition']=dict(status='active',kind='build',title='Build',progress=1,target=10)
    l.dawn(w,1,1)
    assert b.metadata['next_ambition']=='build'
    for i in range(110):
        record(w,i,'crossing_closed','<script>',5,5)
    record(w,111,'crossing_reopened','Open',5,5)
    restored=World.model_validate_json(w.model_dump_json())
    l.dawn(restored,112,1)
    assert restored.legacies==w.legacies
    assert len(w.legacies['history'])==96
    assert w.legacies['history'][-1]['cause']==110
    assert len(l.life(w,a)['diary'])==24
    assert '<script>' not in journal(w,a)


def test_trusted_confidence_is_private():
    w,a,b,*_=community()
    a.metadata['last_learned_outcome']=dict(failures=1,tick=8,action='CRAFT')
    l.dawn(w,9,1)
    assert not l.news(w,a,b)
    assert 'craft failed' not in journal(w,b)
    w.social_bonds[f'{a.id}:{b.id}']=SocialBond(source_id=a.id,target_id=b.id,trust=.7)
    assert l.news(w,a,b)[0]=='confidence'
    l.hear(w,a,b,'confidence')
    assert 'craft failed' in journal(w,b)
    assert not w.legacies.get('history')


def test_territory_and_shortage():
    w,a,b,*_=community()
    g=SocialGroup(name="Vale",founder_id=a.id,member_ids=[a.id],home_x=5,home_y=5,formed_at_tick=1)
    a.group_id=g.id
    w.groups[str(g.id)]=g
    l.dawn(w,1,1)
    assert l.route_preference(w,b)(5,5)>l.route_preference(w,b)(9,9)
    w.seasonal_life['shortage:'+str(g.id)]=3
    l.dawn(w,5000,4)
    assert w.legacies['villages'][str(g.id)]['tradition']=='Harvest reserve'
    assert 'destination' not in l.life(w,b)


def test_repair_chain_and_daily_credit():
    w,a,*_=community()
    l.dawn(w,0,1)
    record(w,1,'crossing_closed','Bridge closed',5,5)
    for _ in range(2):
        l.contribution(w,a,NS(x=5,y=5),'repair',1)
    record(w,3,'crossing_reopened','Bridge open',5,5)
    assert [e['cause'] for e in w.legacies['history']]==[None,1,2]
    assert 'Second Crossing' in journal(w,a)
