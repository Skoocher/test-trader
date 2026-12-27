"""173. The event calendar, and what the markets did around past events.

CALENDAR is a list kept by hand from published schedules (dates in realm time, Europe/Paris for the EU houses), checked against
the in-game calendar by the addon. Each past event that falls inside the price history leaves verdicts, one per item: buy in the
three days before it starts, sell during it. Verdicts keep no prices (date, paid or not, return), like the practice verdicts,
so they outlast the 30-day limit on auction data and an event's plan becomes Strong once it has paid at two events of its kind.
Announced content without a date (a test realm patch, a season) is kept as Speculative: notes only, never a buy."""
from datetime import datetime
from statistics import median
from zoneinfo import ZoneInfo

from .analysis import DAY, LOW, QTY, T

REALM = "Europe/Paris"
# start, end (exclusive), name, kind. Sources: published Darkmoon Faire and holiday schedules (kami-labs, space4games), Blizzard's posts.
CALENDAR = [
    ("2026-12-07 04:00", "2026-12-14 04:00", "Darkmoon Faire (Mulgore)", "dmf"),
    ("2026-12-15 10:00", "2027-01-02 10:00", "Feast of Winter Veil", "winterveil"),
    ("2026-12-29 04:00", "2027-01-05 04:00", "Darkspear Islands", "darkspear"),
    ("2027-01-04 04:00", "2027-01-11 04:00", "Darkmoon Faire (Elwynn Forest)", "dmf"),
    ("2027-01-05 04:00", "2027-01-12 04:00", "Arathi Basin featured", "bg"),
    ("2027-01-12 04:00", "2027-01-19 04:00", "Warsong Gulch featured", "bg"),
    ("2027-01-19 04:00", "2027-01-26 04:00", "Darkspear Islands", "darkspear"),
    ("2027-02-02 04:00", "2027-02-16 04:00", "Lunar Festival", "lunar"),
    ("2027-02-05 04:00", "2027-02-06 04:00", "Hardcore realms open", "hardcore"),
    ("2027-02-08 04:00", "2027-02-15 04:00", "Darkmoon Faire (Mulgore)", "dmf"),
]
# Announced, no date yet: shown as Speculative until a date is known.
ANNOUNCED = [
    ("Patch 1.60.2 (on the test realm since 16 December)", "patch"),
    ("Spring 2027 update: two raids and two dungeons", "patch"),
]
BEFORE, MARGIN, NEED = 3 * DAY, 10, 2


def _ts(s):
    return int(datetime.strptime(s, "%Y-%m-%d %H:%M").replace(tzinfo=ZoneInfo(REALM)).timestamp())


def calendar(now, ahead=45 * DAY, behind=2 * DAY):
    """[(start, end, name, kind)] for events running now or starting within `ahead`."""
    out = []
    for a, b, name, kind in CALENDAR:
        s, e = _ts(a), _ts(b)
        if e >= now - behind and s <= now + ahead: out.append((s, e, name, kind))
    return sorted(out)


def learn(record, full, now, cut=.05, sold=None):
    """Once per past event inside the history: a verdict for each item that sells (sold: {id: a day's sales}, 100 or more),
    buying at the middle price of the 3 days before and selling at the middle price during it."""
    done = set(record.setdefault("events_learned", []))
    v = record.setdefault("event_verdicts", {})
    for a, b, name, kind in CALENDAR:
        s, e = _ts(a), _ts(b)
        key = f"{kind}:{a}"
        if key in done or e > now: continue
        end = min(e, s + 4 * DAY)                                     # the first days of it, when demand is at its height
        for i, rows in full.items():
            if sold is not None and (sold.get(i) or 0) < 100: continue
            before = [r[LOW] for r in rows if s - BEFORE <= r[T] < s and r[QTY] and r[LOW]]
            during = [r[LOW] for r in rows if s <= r[T] < end and r[QTY] and r[LOW]]
            if len(before) < 24 or len(during) < 24: continue
            buy, sell = median(before), median(during)
            ret = round((sell * (1 - cut) / buy - 1) * 100, 1)
            if ret > 150: continue                                    # far more is a thin market's spike, not the event
            v.setdefault(f"{kind}:{i}", []).append([int(s // DAY), 1 if ret >= MARGIN else 0, ret])
        done.add(key)
    record["events_learned"] = sorted(done)
    return v


def plans(record, now, top=12):
    """{kind: [(id, n, won, ret, strong)]} for the kinds of event coming up: items that rose by more than the margin."""
    v = record.get("event_verdicts", {})
    kinds = {k for _, _, _, k in calendar(now, 14 * DAY, 0)}
    out = {}
    for key, vs in v.items():
        kind, i = key.rsplit(":", 1)
        if kind not in kinds: continue
        won = sum(x[1] for x in vs)
        if not won: continue
        ret = round(sum(x[2] for x in vs) / len(vs), 1)
        if ret < MARGIN: continue
        out.setdefault(kind, []).append((int(i), len(vs), won, ret, won >= NEED and won == len(vs)))
    return {k: sorted(x, key=lambda t: (-t[4], -t[3]))[:top] for k, x in out.items()}
