"""Small factual memory digest; no model calls or invented events."""
from collections import Counter


def memory_digest(world, entity_id, limit=6):
    episodes = world.episodes.get(str(entity_id), []) if world else []
    ordered = sorted(episodes, key=lambda e: (e.importance, e.tick), reverse=True)
    selected, seen = [], set()
    for episode in ordered:
        summary = episode.summary.strip()[:240]
        if summary and summary not in seen:
            seen.add(summary)
            selected.append({"tick": episode.tick, "event": summary})
        if len(selected) >= limit:
            break
    return sorted(selected, key=lambda e: e['tick'])


def event_digest(episodes):
    counts = Counter(e.episode_type.value.replace('_', ' ') for e in episodes)
    return ' · '.join(f'{count} {kind}' for kind, count in counts.most_common(5))
