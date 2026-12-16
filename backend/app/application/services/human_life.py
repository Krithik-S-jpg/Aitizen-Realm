"""Private, checkpointed personal development driven by observed outcomes."""
from app.domain.models.calendar import calendar_at_tick
from app.domain.models.society import SocialBond
from .family_service import adult, stage

WORK = {"building":"build", "crafting":"craft", "exploration":"explore",
        "foraging":"gather", "woodcutting":"gather", "mining":"gather"}


def profile(world, actor):
    person = world.legacies.setdefault("people", {}).setdefault(str(actor.id), {})
    if "character" not in person:
        person["character"] = dict(confidence=50, courage=50, curiosity=50, reliability=50)
    return person


def change(person, trait, amount):
    traits = person["character"]
    traits[trait] = max(0, min(100, traits[trait]+amount))


def milestone(person, tick, text):
    rows = person.setdefault("biography", [])
    rows.append([calendar_at_tick(tick).day, text])
    if len(rows)>40:
        del rows[1]  # Preserve the first recorded day.


def daily(world, actor, tick):
    person = profile(world, actor)
    age = stage(actor)
    if person.get("age_band") != age:
        person["age_band"] = age
        milestone(person,tick,"Life stage · "+age)
        for key in actor.metadata.get("parent_ids",[]):
            parent = world.entities.get(str(key))
            if parent:
                milestone(profile(world,parent),tick,f"{actor.name} · {age}")
    job = actor.profession.value.lower()
    if adult(actor) and person.get("occupation") != job:
        person["occupation"] = job
        if job != "generalist":
            milestone(person,tick,"Became a "+job+".")
    if person.get("scar",{}).get("until")==calendar_at_tick(tick).day:
        change(person,"courage",3)


def experience(world, actor, skill, tick, success):
    if skill not in WORK:
        return
    person = profile(world,actor)
    # A long walk should not count as dozens of accomplishments.
    timers = person.setdefault("reflection_timers", {})
    if tick < timers.get(skill, -1):
        return
    timers[skill] = tick + 24
    change(person,"confidence",1 if success else -3)
    if skill=="exploration":
        change(person,"courage",1 if success else -2)
    if not success:
        if tick >= person.get("setback_after",-1):
            person["setback_after"]=tick+240
            milestone(person,tick,f"Had a setback in {skill}.")
        return
    course = person.get("course")
    if course and course["skill"]==skill and course["practice"] < 2 and not course.get("qualified"):
        course["practice"]+=1
        graduate(person,tick)
    level = int(actor.skills.get(skill,0)//10)
    best = person.setdefault("best",{})
    if level>best.get(skill,0):
        best[skill]=level
        milestone(person,tick,f"Reached level {level*10} in {skill}.")


def graduate(person,tick):
    course=person["course"]
    if course["lessons"]>=3 and course["practice"]>=2 and not course.get("qualified"):
        course["qualified"]=True
        change(person,"confidence",5)
        milestone(person,tick,f"Finished a {course['skill']} apprenticeship with {course['mentor']}.")


def teach(world, mentor, pupil, skill, tick, *, family=False):
    if not adult(mentor) or skill not in WORK or mentor.id==pupil.id or mentor.distance_squared_to(pupil.x,pupil.y)>2:
        return False
    bond=world.social_bonds.get(f"{pupil.id}:{mentor.id}")
    if not family and (not bond or bond.trust<.2 or bond.familiarity<.12):
        return False
    current=pupil.skills.get(skill,0)
    if mentor.skills.get(skill,0)<max(5,current+1):
        return False
    person=profile(world,pupil)
    if tick<person.get("lesson_after",-1):
        return False
    course=person.get("course")
    if course and course.get("qualified") and course["skill"]==skill:
        return False
    if course and not course.get("qualified") and (course["skill"]!=skill or course["teacher"]!=str(mentor.id)):
        if tick-course["last"]<1800:
            return False
        milestone(person,tick,f"Left an unfinished {course['skill']} apprenticeship.")
        course=None
    if not course or course.get("qualified"):
        course=dict(mentor=mentor.name,teacher=str(mentor.id),skill=skill,lessons=0,practice=0)
        person["course"]=course
        milestone(person,tick,f"Started learning {skill} from {mentor.name}.")
        milestone(profile(world,mentor),tick,f"Began teaching {pupil.name} {skill}.")
    course["last"]=tick
    course["lessons"]+=1
    person["lesson_after"]=tick+96
    change(person,"curiosity",1)
    if not family:
        pupil.skills[skill]=min(mentor.skills[skill],current+.5)
    mentor.metadata["teaching_animation_until"]=tick+3
    graduate(person,tick)
    return True


def apprentice(service,world,a,b,tick):
    from .community_routines import safe
    if not all(safe(e,tick) and adult(e) and str(e.id) not in world.active_actions
               and e.needs.hunger<40 and e.needs.thirst<40 for e in (a,b)):
        return False
    for mentor,pupil in ((a,b),(b,a)):
        for skill in sorted(mentor.skills,key=lambda s:(-mentor.skills[s],s)):
            if teach(world,mentor,pupil,skill,tick):
                service.send(pupil.id,mentor.id,f"Could you show me how you approach {skill}?",tick)
                service.send(mentor.id,pupil.id,"Watch the first step, then try it yourself.",tick)
                return True
    return False


def relationship(world, bond, tick, previous):
    actor = world.entities[str(bond.source_id)]
    other = world.entities[str(bond.target_id)]
    if bond.trust <= -.15 < previous[0]:
        milestone(profile(world, actor), tick, f"Began a rivalry with {other.name}.")
    elif bond.trust >= .35 and bond.familiarity >= .25 and (previous[0] < .35 or previous[1] < .25):
        milestone(profile(world, actor), tick, f"Became friends with {other.name}.")


def promise(world,donor,task,status,tick):
    receiver=world.entities.get(task["recipient_id"])
    if not receiver:
        return
    person=profile(world,donor)
    other=profile(world,receiver)
    if status=="Delivered":
        change(person,"reliability",3)
        milestone(person,tick,f"Kept a promise to bring {task['item']} to {receiver.name}.")
        milestone(other,tick,f"{donor.name} brought the promised {task['item']}.")
    elif status=="Expired":
        change(person,"reliability",-5)
        bond=world.social_bonds.setdefault(f"{receiver.id}:{donor.id}",
            SocialBond(source_id=receiver.id,target_id=donor.id))
        previous = bond.trust, bond.familiarity
        bond.interact(tick,-.15)
        relationship(world, bond, tick, previous)
        milestone(other,tick,f"{donor.name} missed a promised delivery.")
        milestone(person,tick,f"Missed a delivery to {receiver.name}.")


def preferences(world,actor,options):
    from .adaptive_learning import safe_to_pursue
    from .legacies import life
    person=life(world,actor)
    traits=person.get("character")
    if not traits or not adult(actor) or not safe_to_pursue(actor):
        return
    course=person.get("course",{})
    focus=WORK.get(course.get("skill")) if not course.get("qualified") else None
    for option in options:
        work=option.goal_type.value.lower()
        if not 0<option.score<.79 or work not in WORK.values():
            continue
        delta=(traits["confidence"]-50)*.0006
        if work=="explore":
            delta+=(traits["courage"]-50)*.0016+(traits["curiosity"]-50)*.0006
        if focus==work:
            delta+=.065
            option.reason+=" Practise "+course["skill"]+" with what I learned."
        if delta:
            option.score=max(.01,min(.79,option.score+delta))
    options.sort(key=lambda o:-o.score)
