"""Save-safe daily appointments using existing food, homes and navigation."""
from app.domain.models.navigation import MovementStatus
from app.domain.models.memory import EpisodeType
from app.application.services.community_routines import safe
from app.application.services.diet import foods


def release(world, actor):
    task = actor.metadata.pop("daily_appointment", None)
    plan = world.movement_plans.get(str(actor.id))
    if task and task.get("owns_route") and plan and plan.status == MovementStatus.MOVING:
        plan.status = MovementStatus.CANCELLED
    if actor.metadata.pop("storm_indoors", False):
        actor.metadata.pop("indoors", None)
    if task:
        actor.metadata.pop("daily_activity", None)
    return task


def advance(decisions, world, actor, tick, calendar, threats, active=None):
    storm = calendar.weather.value in {"RAIN", "SNOW"} and calendar.weather_intensity >= .7
    # Cold winter evenings are indoor gatherings even without a severe storm.
    storm = storm or (getattr(getattr(calendar,'season',None),'value','') == 'WINTER'
                      and calendar.temperature_c < 3 and (calendar.hour >= 17 or calendar.hour < 8))
    if actor.metadata.get("food_task"):
        if not storm:
            return False
        from app.application.services.food_life import release as release_food
        release_food(world, actor, tick)
    task = actor.metadata.get("daily_appointment")
    if active is not None or threats or not safe(actor, tick) or actor.needs.hunger >= 45 or actor.needs.thirst >= 40 or actor.metadata.get("community_task") or any(
        actor.metadata.get(k) for k in ("in_cave", "underwater", "aboard", "carried_by", "infant_carried_by")):
        release(world, actor)
        return False
    if task and (tick >= task["expires"] or (task["kind"] == "shelter" and not storm)):
        release(world, actor)
        task = None
    known = world.entity_knowledge.get(str(actor.id))
    if known is None:
        return False
    home = world.structures.get(actor.metadata.get("assigned_home_id", ""))
    period = "breakfast" if 6 <= calendar.hour < 9 else "evening" if 17 <= calendar.hour < 20 else None
    token = f"{calendar.day}:{period}"
    if not task:
        target = None
        kind = None
        if storm and home and home.completed:
            target, kind = home, "shelter"
        elif not actor.metadata.get("village_food_shortage") and period and actor.metadata.get("last_daily_meal") != token:
            inventory = world.inventories.get(str(actor.id))
            if not inventory or actor.needs.hunger < 10 or not any(inventory.items.get(f, 0) >= 1 for f in foods(actor)):
                return False
            fires = [s for s in world.structures.values() if s.completed and s.fuel > 0
                     and s.structure_type.value == "CAMPFIRE" and str(s.id) in known.structures
                     and actor.distance_squared_to(s.x, s.y) <= 36]
            target = min(fires, key=lambda s: (actor.distance_squared_to(s.x, s.y), str(s.id)), default=home)
            kind = "meal"
        if target is None or not target.completed or str(target.id) not in known.structures:
            return False
        task = {"kind": kind, "target": str(target.id), "token": token, "expires": tick + 12}
        if kind == 'meal' and target.structure_type.value == 'CAMPFIRE':
            from app.application.services.meeting_space import destination
            point = destination(world,actor,target)
            if point is None:
                return False
            task['destination'] = point
        actor.metadata["daily_appointment"] = task
    site = world.structures.get(task["target"])
    if site is None or not site.completed:
        release(world, actor)
        return False
    destination = tuple(task.get('destination',site.entrance))
    actor.metadata["daily_activity"] = "Sheltering from the storm" if task["kind"] == "shelter" else "Meeting for a meal"
    if (actor.x, actor.y) != destination:
        plan = world.movement_plans.get(str(actor.id))
        if task.get("owns_route") and plan and plan.status == MovementStatus.MOVING:
            return True
        try:
            decisions._navigation.plan(actor.id, *destination, tick)
            if active:
                decisions._lifecycle.fail(*active, tick, "Seek shelter from severe weather.")
            task["owns_route"] = True
            actor.metadata["state"] = "move"
            return True
        except ValueError:
            release(world, actor)
            return False
    if task["kind"] == "shelter":
        if active:
            decisions._lifecycle.fail(*active, tick, "Seek shelter from severe weather.")
        actor.metadata.update(indoors=True, storm_indoors=True, sleep_home_id=str(site.id), state="rest")
        decisions._needs.rest(actor.id, 1)
        return True
    inventory = world.inventories[str(actor.id)]
    food = next((f for f in foods(actor) if inventory.items.get(f, 0) >= 1), None)
    if food:
        decisions._needs.eat(actor.id, 1, food)
        actor.metadata.update(last_daily_meal=task["token"], meal_animation_until=tick+3,
                              state="shared_meal", daily_activity="Finished a village meal")
        from app.application.services.memory_service import MemoryService
        MemoryService(decisions._repository).remember(actor.id, EpisodeType.ACTION_RESULT, tick,
                                   f"Ate {food.replace('_', ' ')} at the village meeting place.", .35,
                                   {"routine": task["token"], "structure_id": str(site.id), "meal": food})
    release(world, actor)
    return bool(food)
