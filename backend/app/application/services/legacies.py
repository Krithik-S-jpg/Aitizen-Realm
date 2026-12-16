"""Save-local history. Only daily changes and witnessed events write entries."""
from app.domain.models.entity import EntityKind
from .adaptive_learning import safe_to_pursue
from .family_service import adult

# feeling, preferred work, thought
REACTIONS = {
    "wildfire": ("alarmed", "build", "Avoid the fire and help rebuild"),
    "eruption": ("afraid", "explore", "Find safe ground away from the vent"),
    "quake": ("shaken", "build", "Check damaged homes"),
    "landslide": ("wary", "build", "Help repair damaged routes"),
    "channel": ("cautious", "explore", "Scout a new crossing"),
    "storm": ("concerned", "gather", "Gather supplies for the storm"),
    "ore_exposed": ("curious", "gather", "Look for exposed ore"),
    "ruin": ("reflective", "build", "Restore unused buildings"),
    "drought": ("concerned", "gather", "Find food away from dry banks"),
    "crop_loss": ("worried", "gather", "Find food before the next harvest"),
    "food_shortage": ("anxious", "gather", "Replenish the village stores"),
    "crossing_closed": ("wary", "build", "Help restore the crossing"),
    "crossing_reopened": ("relieved", "explore", "Scout beyond the bridge"),
    "food_recovery": ("relieved", "craft", "Prepare for the next lean season"),
    "new_resident": ("curious", "build", "Make room for new neighbours"),
    "build_market": ("hopeful", "gather", "Bring produce to market"),
}
NAMES = {"wildfire":"The Burn", "landslide":"The Slide", "quake":"Fracture Ridge",
         "eruption":"Ash Peak", "channel":"The Cut", "ore_exposed":"Prospector’s Ridge",
         "ruin":"Old Foundations", "drought":"Dry Reach", "storm":"Storm Hollow","crop_loss": "The Lean Fields", "crossing_closed": "Broken Crossing",
         "crossing_reopened": "Second Crossing", "build_market": "Market Green"}
WORK = {"build": "Raise a lasting home", "gather": "Keep a full pantry",
        "explore": "Chart unfamiliar paths", "craft": "Make useful tools"}


def life(world, actor):
    return getattr(world, "legacies", {}).get("people", {}).get(str(actor.id), {})


def remember(person, day, text, cause=None):
    entries = person.setdefault("diary", [])
    entries.append(dict(day=day, text=text, cause=cause))
    del entries[:-24]


def history(state, day, text, cause=None):
    state["serial"] = state.get("serial", 0) + 1
    events = state.setdefault("history", [])
    events.append(dict(id=state["serial"], day=day, text=text, cause=cause))
    del events[:-96]
    return state["serial"]


def react(person, report, day, source=None):
    feeling, work, plan = REACTIONS[report["kind"]]
    person.update(mood=feeling, work=work, plan=plan, report=report, source=source)
    prefix = f"{source} brought word" if source else "I saw it"
    remember(person, day, f"{prefix} at {report['x']}, {report['y']}. {report['text']} My plan — {plan}.", report["id"])


def witness(world, event, group):
    kind = event["kind"]
    if kind not in REACTIONS:
        return
    state = world.legacies
    from app.domain.models.calendar import calendar_at_tick
    day = calendar_at_tick(event["tick"]).day
    x, y = event["x"], event["y"]
    key = f"{x},{y}"
    places = state.setdefault("places", {})
    old = places.get(key, {})
    cause = old.get("id") if (old.get("kind"), kind) in {
        ("crossing_closed", "crossing_reopened"), ("food_shortage", "food_recovery")} else None
    if cause and old.get("repair"):
        cause = old["repair"]
    number = history(state, day, f"({key}) {event['text']}", cause)
    report = dict(id=number, kind=kind, day=day, text=event["text"], x=x, y=y)
    places[key] = dict(report, name=NAMES.get(kind, group.name if group else key))
    if len(places) > 48:
        del places[min(places, key=lambda k: places[k]["id"])]
    for actor in world.entities.values():
        if actor.active and actor.kind == EntityKind.AGENT and (
            actor.distance_squared_to(x, y) <= 64 or (group and actor.id in group.member_ids)
        ):
            person = state.setdefault("people", {}).setdefault(str(actor.id), {})
            react(person, report, day)
            if kind in {"crop_loss","wildfire","landslide","quake","eruption"}:
                from .human_life import profile, change
                if person.get("shock_day") != day:
                    change(profile(world,actor),"courage",-6)
                    person["shock_day"]=day
                person["scar"] = dict(x=x, y=y, kind=kind, until=day+6)


def contribution(world, actor, site, kind, amount):
    """Credit actual work once per citizen, per response, per day."""
    person = life(world, actor)
    report = person.get("report", {})
    state = world.legacies
    day = world.seasonal_life.get("day", 1)
    if not report or day-report["day"] > 3 or person.get("credit") == [day, report["id"]]:
        return
    if kind == "repair" and report["kind"] == "crossing_closed" and (site.x, site.y) == (report["x"], report["y"]):
        action = "repaired the crossing"
    elif kind in {"stockpile", "market"} and report["kind"] in {"food_shortage", "crop_loss", "build_market"}:
        action = f"delivered {amount:g} units to the stores"
    elif kind == "harvest" and report["kind"] in {"crop_loss", "food_shortage"}:
        action = f"harvested {amount:g} units of crops"
    else:
        return
    number = history(state, day, f"{actor.name} {action} at ({site.x}, {site.y}).", report["id"])
    remember(person, day, f"I {action}.", number)
    person.update(credit=[day, report["id"]], mood="encouraged")
    if kind == "repair":
        place = state.get("places", {}).get(f"{site.x},{site.y}")
        if place and place["id"] == report["id"]:
            place["repair"] = number


def news(world, speaker, listener):
    person = life(world, speaker)
    report = person.get("report")
    if not report or person.get("source") or world.seasonal_life.get("day", 1)-report["day"] > 2:
        bond = world.social_bonds.get(f"{speaker.id}:{listener.id}")
        if person.get("regret") and not person.get("confidant") and bond and bond.trust >= .55:
            return ("confidence", "Can we talk privately?", "Of course. I'll keep it between us.", {})
        return
    if life(world, listener).get("report", {}).get("id", 0) >= report["id"]:
        return
    bond = world.social_bonds.get(f"{listener.id}:{speaker.id}")
    if bond and bond.trust < 0:
        return
    return (f"news:{report['id']}", report["text"], "I'll keep that in mind when I plan my day.", {})


def hear(world, speaker, listener, topic):
    state = world.legacies
    person = state["people"].setdefault(str(listener.id), {})
    report = life(world, speaker).get("report")
    day = world.seasonal_life.get("day", 1)
    if topic == "confidence":
        origin = life(world, speaker)
        origin.update(confidant=listener.name, mood="reassured")
        remember(origin, day, f"I told {listener.name} about my setback.")
        remember(person, day, f"{speaker.name} confided in me. {origin['regret']}")
        person.update(mood="supportive", work="gather", plan="Gather supplies to help "+speaker.name)
        return
    react(person, report, day, speaker.name)
    remember(life(world, speaker), day, f"I warned {listener.name} about the news.", report["id"])


def dawn(world, tick, day):
    state = world.legacies
    if state.get("day") == day:
        return
    state["day"] = day
    people = state.setdefault("people", {})
    from .civic_life import council, PLANS
    villages = state.setdefault("villages", {})
    for stale in villages.keys() - world.groups.keys():
        del villages[stale]
    for stale in people.keys() - world.entities.keys():
        del people[stale]
    for key, group in world.groups.items():
        village = villages.setdefault(key, {})
        shortage = world.seasonal_life.get("shortage:"+str(group.id), 0)
        if shortage >= 3 and not village.get("tradition"):
            village["tradition"] = "Harvest reserve"
            history(state, day, f"{group.name} adopted a harvest reserve after three lean days.",
                    state.get("places", {}).get(f"{group.home_x},{group.home_y}", {}).get("id"))
        village.update(name=group.name, x=group.home_x, y=group.home_y,
                       radius=min(12, 4+len(group.member_ids)), shortage=shortage,
                       target=group.reserve_target)
        council(world, group, village, day)
    for key, actor in world.entities.items():
        if not actor.active or actor.kind != EntityKind.AGENT:
            continue
        person = people.setdefault(key, {})
        from .human_life import daily
        daily(world,actor,tick)
        if "dream" not in person:
            parent = next((world.entities[p] for p in actor.metadata.get("parent_ids", [])
                           if p in world.entities), None)
            dream = ("gather", "explore", "build")[actor.id.int % 3]
            if parent:
                dream = parent.metadata.get("ambition", {}).get("kind", life(world, parent).get("dream", dream))
                person["legacy"] = parent.name
                remember(person, day, f"I want to follow {parent.name} and {WORK[dream].lower()}.")
                if not actor.metadata.get("ambition"):
                    actor.metadata["next_ambition"] = dream
            person["dream"] = dream
        ambition = actor.metadata.get("ambition", {})
        if ambition.get("status") == "completed":
            person["achievements"] = person.get("achievements", 0)+1
            number = history(state, day, actor.name+" completed a goal — "+ambition["title"])
            remember(person, day, "I did it! "+ambition["title"], number)
            from .human_life import milestone, change
            milestone(person,tick,"Achieved my goal · "+ambition["title"])
            change(person,"confidence",5)
            actor.metadata.pop("ambition")
            actor.metadata["next_ambition"] = person["dream"]
            person["proud_day"] = day
        village = villages.get(str(actor.group_id), {})
        if person.get("scar", {}).get("until", day) < day:
            person.pop("scar")
        report = person.get("report", {})
        if day-report.get("day", -10) <= 2:
            continue
        person.pop("source", None)
        mood, work = "determined", person["dream"]
        plan = WORK[work]
        lesson = actor.metadata.get("last_learned_outcome", {})
        person.pop("destination", None)
        if actor.metadata.get("village_food_shortage"):
            mood, work, plan = "concerned", "gather", "Find supplies for the village"
        elif lesson.get("failures") and lesson.get("tick", -1) > person.get("lesson_tick", -1):
            person.pop("confidant", None)
            person["lesson_tick"] = lesson["tick"]
            person["regret"] = "My attempt to "+lesson["action"].lower()+" failed."
            mood, work, plan = "cautious", "gather", "Gather supplies before trying again"
        elif person.get("proud_day") == day:
            mood = "proud"
        elif village.get("tradition") and day % 3 == 0:
            mood, work, plan = "protective", "gather", "Restock the harvest reserve"
        elif adult(actor) and village.get("council") and (actor.id.int + day) % 2 == 0:
            work, plan = PLANS[village["council"]["policy"]]
        elif not actor.group_id and adult(actor):
            homes = [v for v in villages.values() if not v["shortage"] and
                     actor.distance_squared_to(v["x"], v["y"]) <= (v["radius"]+8)**2]
            if homes:
                home = min(homes, key=lambda v: actor.distance_squared_to(v["x"], v["y"]))
                person["destination"] = [home["x"], home["y"]]
                mood, work, plan = "hopeful", "explore", "Seek a home near "+home["name"]
        if person.get("plan") != plan or person.get("mood") != mood:
            remember(person, day, f"I feel {mood}. Tomorrow I want to {plan.lower()}.")
        person.update(mood=mood, work=work, plan=plan)


def weigh(world, actor, options):
    person = life(world, actor)
    if not person or not safe_to_pursue(actor) or not adult(actor):
        return
    for option in options:
        if option.goal_type.value.lower() == person.get("work") and 0 < option.score < .79:
            option.score = min(.79, option.score + (.05 if person.get("source") else .12))
            option.reason += " "+person["plan"]+"."
            options.sort(key=lambda item: -item.score)
            break


def route_preference(world, actor):
    person = life(world, actor)
    scar = person.get("scar")
    destination = person.get("destination") if not actor.group_id and person.get("work") == "explore" else None

    def rank(x, y):
        if scar and (x-scar["x"])**2+(y-scar["y"])**2 <= 4:
            return -10000
        return -((x-destination[0])**2+(y-destination[1])**2) if destination else 0
    return rank
