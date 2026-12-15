"""Render only the signed-in citizen's private pages, plus public history."""
from .player_dashboard import esc
from .application.services.legacies import WORK, life


def journal(world, actor):
    state = getattr(world, "legacies", {})
    person = life(world, actor)
    parts = ['<section class="panel" id="legacies"><span class="eyebrow">Lives &amp; Legacies</span>']
    if not person:
        return parts[0] + '<p>The journal opens at the next dawn.</p></section>'
    parts.append(f'<h2>{esc(actor.name)} · {esc(person.get("mood", "settling in").title())}</h2>')
    ambition = actor.metadata.get("ambition")
    if ambition:
        parts.append(f'<p>{esc(ambition["title"])} · {ambition["progress"]:g} / {ambition["target"]:g}</p>')
    for label, value in [
        ("Dream", WORK.get(person.get("dream"))), ("Next plan", person.get("plan")),
        ("Family influence", person.get("legacy")), ("Regret", person.get("regret")),
        ("Confidant", person.get("confidant")), ("Goals reached", person.get("achievements")),
        ("Fear", "Returning to the site of the "+person["scar"].get("kind","crop_loss").replace("_"," ") if person.get("scar") else None)
    ]:
        if value:
            parts.append(f'<p><strong>{label}</strong> · {esc(value)}</p>')
    village = state.get("villages", {}).get(str(actor.group_id))
    if village:
        parts.append(f'<h3>{esc(village["name"])}</h3><p>Home territory · {village["radius"]} tiles around ({village["x"]}, {village["y"]})</p>')
        if "food" in village:
            parts.append(f'<p>Food reserves · {village["food"]:g} / {village["target"]:g}</p>')
        if village.get("tradition"):
            parts.append('<p>Harvest reserve · one extra unit per resident</p>')
    frames = getattr(world, "ecology", {}).get("census", [])
    if frames:
        peak = max(1, max(max(f[2],f[3]) for f in frames))
        parts.append('<details><summary>Realm census · last '+str(len(frames))+' days</summary>'
                     '<p class="muted">Residents in green · completed structures in gold</p>')
        for day, tick, count, built, _ in reversed(frames):
            parts.append(f'<div title="Tick {int(tick)}">Day {int(day)} · {int(count)} residents · {int(built)} structures'
                         f'<div style="background:#7fceaa;height:5px;width:{count*100/peak:.2f}%;margin:5px 0 2px"></div>'
                         f'<div style="background:#dfba73;height:5px;width:{built*100/peak:.2f}%;margin-bottom:12px"></div></div>')
        parts.append('</details>')
    events = state.get("history", [])
    ids = {e["id"] for e in events}
    parts.append('<details open><summary>Private diary</summary>')
    for entry in reversed(person.get("diary", [])):
        cause = entry.get("cause")
        link = f' <a href="#legacy-{cause}">Event #{cause}</a>' if cause in ids else ""
        parts.append(f'<p><small>Day {entry["day"]}</small> · {esc(entry["text"])}{link}</p>')
    parts.append('</details><details><summary>Landmarks</summary>')
    for place in state.get("places", {}).values():
        parts.append(f'<p>{esc(place["name"])} · ({place["x"]}, {place["y"]})</p>')
    parts.append('</details>')
    if events:
        parts.append(f'<h3>Realm history</h3><label>Replay through event <output id="legacy-number">{events[-1]["id"]}</output><input type="range" aria-label="Replay events" min="1" max="{len(events)}" value="{len(events)}" id="legacy-range" style="width:100%"></label>')
        parts.append('<div id="legacy-events" style="max-height:18rem;overflow:auto">')
        for event in reversed(events):
            cause = event.get("cause")
            link = f' <a href="#legacy-{cause}">From #{cause}</a>' if cause in ids else ""
            parts.append(f'<p id="legacy-{event["id"]}"><small>#{event["id"]} · Day {event["day"]}</small> {esc(event["text"])}{link}</p>')
        parts.append('</div>')
    return "".join(parts) + '</section>'
