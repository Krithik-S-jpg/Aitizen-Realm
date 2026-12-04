"""Material-backed experiments, local teaching and useful installed inventions.

No model-generated claim can unlock technology. Progress, rolls, costs and
provenance are persisted, and only nearby personally known sites are used.
"""
import hashlib
from app.application.services.community_routines import safe
from app.domain.models.navigation import MovementStatus
from app.application.services.family_service import stage

RECIPES = {
    "drying": dict(name="Food drying", sites={"SHELTER", "TENT", "WORKBENCH"}, cost={"wood": 3, "fiber": 2, "raw_fish": 1}, evidence="Test a fish on a ventilated rack", unlock="Drying rack: raw fish becomes dried fish"),
    "pottery": dict(name="Fired pottery", sites={"CAMPFIRE"}, cost={"clay": 3, "wood": 2}, evidence="Fire local clay beside a fueled hearth", unlock="Clay vessels reduce carried food spoilage"),
    "nets": dict(name="Knotted fishing nets", sites={"WORKBENCH"}, cost={"fiber": 4, "wood": 1}, evidence="Test knots and mesh with local fibers", unlock="Fishing net: faster catches, still limited by fish stock"),
    "irrigation": dict(name="Irrigation", sites={"FARM"}, cost={"stone": 3, "wood": 2}, evidence="Test a channel from adjacent fresh water", unlock="A connected channel improves crop growth"),
    "mill": dict(name="Water-powered milling", sites={"WORKBENCH"}, cost={"wood": 6, "stone": 4, "fiber": 2}, evidence="Test a wheel beside flowing fresh water", unlock="Watermill: process food into meal"),
}


def water(world, site, flowing=False):
    return any((t := world.retrieve_tile(site.x+dx, site.y+dy)) is not None
               and t.terrain.value == "WATER"
               and (not flowing or bool(t.metadata.get("river")) or bool(t.metadata.get("flow_direction")))
               for dx, dy in ((1,0),(-1,0),(0,1),(0,-1)))


def eligible(world, site, key):
    return site.completed and site.structure_type.value in RECIPES[key]["sites"] and (
        key != "irrigation" or water(world, site)) and (key != "mill" or water(world, site, True)) and (
        key != "pottery" or site.fuel >= 1)


def log(world, actor, tick, key, outcome, site, **extra):
    record = dict(id=f"{actor.id}:{tick}:{key}:{outcome}", tick=tick, citizen=actor.name,
                  citizen_id=str(actor.id), technology=key, name=RECIPES[key]["name"], outcome=outcome,
                  x=actor.x, y=actor.y, site_id=str(site.id), evidence=RECIPES[key]["evidence"],
                  unlock=RECIPES[key]["unlock"], **extra)
    world.invention_history.append(record)
    del world.invention_history[:-300]
    actor.metadata["speech"] = dict(id=record["id"], text={
        "discovered": f"It worked. I can demonstrate {RECIPES[key]['name'].lower()}.",
        "failed": "That trial failed. I will need fresh materials to try again.",
        "taught": f"Let me show you {RECIPES[key]['name'].lower()}.",
        "produced": "The batch is ready.",
    }.get(outcome, "I am testing an idea."))


def cancel(world, actor, tick):
    task = actor.metadata.pop("invention_task", None)
    if task:
        if task.get("paid") and not task.get("finished"):
            site = world.structures.get(task["site"])
            if site:
                log(world,actor,tick,task["key"],"interrupted",site,cost=task.get("cost",{}))
        plan = world.movement_plans.get(str(actor.id))
        if task.get("owns_route") and plan and plan.status == MovementStatus.MOVING:
            plan.status = MovementStatus.CANCELLED
        actor.metadata["invention_next_tick"] = tick+24
        if actor.metadata.get("state") in {"craft", "teach"}:
            actor.metadata["state"] = "idle"


def advance(decisions, world, actor, tick, calendar, threats, active=None):
    task = actor.metadata.get("invention_task")
    if active or threats or not safe(actor,tick) or actor.needs.hunger >= 40 or actor.needs.thirst >= 40 or actor.needs.energy < 50 or stage(actor) not in {"adult", "elder"} or any(actor.metadata.get(k) for k in ("food_task", "community_task", "daily_appointment", "in_cave", "underwater", "aboard", "carried_by", "infant_carried_by")) or (calendar.weather.value in {"RAIN","SNOW"} and calendar.weather_intensity >= .7):
        cancel(world,actor,tick)
        return False
    known = world.entity_knowledge.get(str(actor.id))
    inv = world.inventories.get(str(actor.id))
    if known is None or inv is None:
        return False
    learned = actor.metadata.setdefault("inventions", {})
    sites = [s for s in world.structures.values() if str(s.id) in known.structures and s.completed and actor.distance_squared_to(s.x,s.y) <= 64]
    if not task:
        if tick < actor.metadata.get("invention_next_tick",0):
            return False
        actor.metadata["invention_next_tick"] = tick+24
        # Lessons require a nearby learner, time together and a physical demonstration.
        for site in sites:
            for key in site.inventions:
                if key not in learned:
                    continue
                pupil = next((p for p in world.entities.values() if p.id != actor.id and p.active and p.kind.value == "AGENT" and safe(p,tick) and p.distance_squared_to(*site.entrance) <= 4 and key not in p.metadata.get("inventions",{}) and not p.metadata.get("indoors")),None)
                if pupil:
                    task = dict(kind="teach", key=key, site=str(site.id), pupil=str(pupil.id))
                    break
            if task:
                break
        if not task:
            for key, recipe in RECIPES.items():
                site = next((s for s in sites if eligible(world,s,key) and key not in s.inventions),None)
                if site and inv.has(recipe["cost"]):
                    task = dict(kind="install" if key in learned else "experiment", key=key, site=str(site.id))
                    break
        if not task:
            for site in sites:
                for key, ingredients, output in (("drying", {"raw_fish":1}, "dried_fish"), ("mill", {"food":2}, "meal"), ("pottery", {"clay":3,"wood":1}, "clay_pot"), ("nets", {"fiber":3}, "fishing_net")):
                    if key in learned and key in site.inventions and inv.has(ingredients) and (output not in {"clay_pot","fishing_net"} or inv.items.get(output,0)<1) and (key != "mill" or water(world,site,True)):
                        task = dict(kind="produce",key=key,site=str(site.id),cost=ingredients,output=output)
                        break
                if task:
                    break
        if not task:
            return False
        task.update(expires=tick+40, progress=0, last_tick=-1, paid=False)
        actor.metadata["invention_task"] = task
    site = world.structures.get(task["site"])
    key = task["key"]
    if site is None or not eligible(world,site,key) or tick >= task["expires"]:
        cancel(world,actor,tick)
        return False
    if (actor.x,actor.y) != site.entrance:
        plan = world.movement_plans.get(str(actor.id))
        if task.get("owns_route") and plan and plan.status == MovementStatus.MOVING:
            return True
        try:
            decisions._navigation.plan(actor.id,*site.entrance,tick)
            task["owns_route"] = True
            actor.metadata["state"] = "move"
            return True
        except ValueError:
            cancel(world,actor,tick)
            return False
    if task["last_tick"] == tick:
        return True
    pupil = world.entities.get(task.get("pupil"))
    if task["kind"] == "teach" and (not pupil or not pupil.active or not safe(pupil,tick) or pupil.distance_squared_to(actor.x,actor.y)>4):
        cancel(world,actor,tick)
        return False
    if not task["paid"] and task["kind"] != "teach":
        cost = task.get("cost",RECIPES[key]["cost"])
        if not inv.has(cost):
            cancel(world,actor,tick)
            return False
        inv.consume(cost)
        task["paid"] = True
        task["cost"] = cost.copy()
        if key == "pottery":
            site.fuel -= 1
    task["last_tick"] = tick
    task["progress"] += 1
    actor.needs.energy = max(0,actor.needs.energy-.3)
    actor.metadata.update(state="craft",last_decision_reason=f"{task['kind'].capitalize()}: {RECIPES[key]['name']}")
    if task["progress"] < (3 if task["kind"] == "teach" else 6):
        return True
    if task["kind"] == "teach":
        pupil.metadata.setdefault("inventions",{})[key] = dict(tick=tick,source=str(actor.id))
        log(world,actor,tick,key,"taught",site,pupil=pupil.name)
    elif task["kind"] == "produce":
        if inv.capacity-inv.carried < 1:
            return True  # Keep the paid batch until space is available, without duplication.
        inv.add(task["output"],1)
        log(world,actor,tick,key,"produced",site,output=task["output"],cost=task["cost"])
    else:
        attempts = actor.metadata.setdefault("invention_attempts",{})
        attempts[key] = attempts.get(key,0)+1
        roll = hashlib.sha256(f"{world.seed}:{actor.id}:{key}:{attempts[key]}".encode()).digest()[0]/256
        inspired = any(r.data.get("inspected") and r.data.get("invention") == key for r in known.discoveries.values())
        success = task["kind"] == "install" or roll < min(.9,.45+.15*(attempts[key]-1)+(.15 if inspired else 0))
        if success:
            learned.setdefault(key,dict(tick=tick,source="experiment"))
            site.inventions[key] = dict(tick=tick,inventor=str(actor.id),name=actor.name)
        log(world,actor,tick,key,"installed" if task["kind"] == "install" else "discovered" if success else "failed",site,cost=task["cost"],attempt=attempts[key])
    task["finished"] = True
    cancel(world,actor,tick)
    return True
