"""Village elections at dawn and local barter between settlements."""
from collections import Counter
from .family_service import adult
from .diet import foods


def council(world, group, village, day):
    from .legacies import history, life
    members = [world.entities.get(str(uid)) for uid in group.member_ids]
    adults = {str(e.id): e for e in members if e and e.active and adult(e)}
    if len(adults) < 2:
        village.pop("council", None)
        return
    previous = village.get("council", {})
    leader = previous.get("leader")
    term = previous.get("until", 0)
    if leader not in adults or day >= term:
        # Limit candidates so a large village still takes linear work.
        def rank(uid):
            person = life(world, adults[uid])
            return (-person.get("character", {}).get("reliability", 50),
                    -person.get("achievements", 0), uid)
        candidates = sorted(adults, key=rank)[:6]
        votes = Counter()
        for voter in adults:
            def preference(uid):
                bond = world.social_bonds.get(f"{voter}:{uid}")
                return (-(bond.trust if bond else 0), *rank(uid))
            votes[min(candidates, key=preference)] += 1
        winner = min(candidates, key=lambda uid: (-votes[uid], *rank(uid)))
        term = day + 7
        if winner != leader:
            history(world.legacies, day, f"{group.name} elected {adults[winner].name} to lead the council.")
        leader = winner

    policies = {}
    for uid, actor in adults.items():
        if actor.metadata.get("village_food_shortage") or actor.needs.hunger >= 45:
            policies[uid] = "Food reserve"
        elif village.get("beds", len(members)) < len(members):
            policies[uid] = "Housing"
        elif group.community_project.get("status") in ("proposed", "agreed"):
            policies[uid] = "Construction"
        else:
            policies[uid] = "Training" if actor.metadata.get("inventions") else "Exploration"
    counts = Counter(policies.values())
    policy = min(counts, key=lambda p: (-counts[p], p != policies[leader], p))
    if previous.get("policy") != policy:
        history(world.legacies, day, f"{group.name} voted for {policy.lower()} ({counts[policy]}/{len(adults)}).")
    village["council"] = dict(leader=leader, name=adults[leader].name, until=term,
                              policy=policy, votes=counts[policy], total=len(adults))
    village["knowledge"] = sorted({key for e in adults.values() for key in e.metadata.get("inventions", {})})


PLANS = {
    "Food reserve": ("gather", "Restock the village pantry"),
    "Housing": ("build", "Help build homes for residents without beds"),
    "Construction": ("build", "Work on the community project"),
    "Training": ("craft", "Practise a village craft"),
    "Exploration": ("explore", "Scout the surrounding land"),
}


def exchange(service, world, a, b, tick):
    if a.distance_squared_to(b.x, b.y) > 2:
        return False
    if not a.group_id or not b.group_id or a.group_id == b.group_id:
        return False
    villages = world.legacies.get("villages", {})
    for seller, buyer in ((a,b), (b,a)):
        origin = villages.get(str(seller.group_id))
        dest = villages.get(str(buyer.group_id))
        if not origin or not dest or "name" not in origin or "name" not in dest or origin.get("food", 0) < origin.get("target", 0)+1:
            continue
        if dest.get("food", 0) >= dest.get("target", 0):
            continue
        if any(not adult(e) or e.metadata.get("trade_after", 0) > tick or e.needs.hunger >= 40
               for e in (seller, buyer)):
            continue
        if any(bond and bond.trust < 0 for bond in
               (world.social_bonds.get(f"{a.id}:{b.id}"), world.social_bonds.get(f"{b.id}:{a.id}"))):
            continue
        packs = world.inventories
        food = next((f for f in foods(buyer) if packs[str(seller.id)].items.get(f,0) >= 2), None)
        payment = next((m for m in ("wood","stone","clay") if packs[str(buyer.id)].items.get(m,0) >= 2), None)
        if not food or not payment:
            continue
        service.barter(seller.id, buyer.id, food, payment, tick)
        origin["food"] -= 1
        dest["food"] = dest.get("food",0)+1
        for actor, village, partner, received in ((seller,origin,dest,payment),(buyer,dest,origin,food)):
            actor.metadata["trade_after"] = tick+96
            trades = village.setdefault("partners", {})
            key = str(buyer.group_id if actor is seller else seller.group_id)
            count = trades.get(key, {}).get("count", 0)+1
            trades[key] = dict(name=partner["name"], count=count, received=received, tick=tick)
            if len(trades)>12:
                del trades[min(trades, key=lambda k: trades[k]["tick"])]
        return True
    return False
