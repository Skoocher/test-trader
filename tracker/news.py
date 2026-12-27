"""Blizzard's own posts about WoW Forever, read once an hour and matched to the goods this tracker follows.

Only the forum's public topic pages are read (the /t/<id>.json form, which its robots.txt allows). The rolling "WoW: Forever Hotfixes"
topic is one long post that Blizzard edits, with a bold date line above each day's changes. Each bullet is kept once, with the time it
was first seen, and sorted by keywords: which goods it names or covers, and whether it means more or fewer of them, or more demand.

A strong change (doubled, a percentage, now drops, no longer drops...) makes the goods' older prices meaningless, so for those goods
the tracker forgets prices from before the post and pauses buy-and-hold suggestions for a week. Goods made from them are paused too."""
import html.parser, json, re, statistics, time, urllib.request
from datetime import datetime, timezone

FORUM = "https://us.forums.blizzard.com/en/wow/t/{}.json"
TOPICS = [2403040]                       # WoW: Forever Hotfixes
STAFF = {"kaivax", "linxy", "aggrend", "kalviery", "kaivax-1", "blizzard"}
EVERY, KEEP, PAUSE, ADVICE = 3300, 60 * 86400, 7 * 86400, 14 * 86400
MONTHS = "january|february|march|april|may|june|july|august|september|october|november|december"
DATE = re.compile(rf"^\s*({MONTHS})\s+(\d{{1,2}}),\s*(20\d\d)\s*$", re.I)
CATEGORY = [(r"\bherb(s|alism)?\b|\bherb nodes?\b", "Herb"), (r"\b(ore|ores|mining|veins?|deposits?)\b", "Ore, bars and stone"), (r"\b(leathers?|hides?|skinning)\b", "Leather and hides"),
            (r"\bcloth\b", "Cloth"), (r"\bflasks?\b", "Flask"), (r"\belixirs?\b", "Elixir"), (r"\bgems?\b", "Gems"), (r"\benchanting (materials|reagents)\b|\bdisenchant", "Enchanting"),
            (r"\belementals?\b", "Elemental")]
KIND = [r"(\w+) potions\b", r"(\w+) elixirs\b", r"(\w+) scrolls\b", r"(\w+) bandages\b"]
STOP = {"salt", "loom", "coal", "anvil", "blight", "bleach", "serenity", "snowball", "ankh", "okra", "hops", "fire oil", "bug eye", "bat ear"}
MARKET = {"Herb", "Ore, bars and stone", "Gems", "Leather and hides", "Cloth", "Elemental", "Enchanting", "Flask", "Potion", "Elixir"}
MORE = r"(increased|more often|twice|doubled|\d+% more|now (also )?(drop|contain|be found|sold|grant|give|yield)|can now|chance to (also )?(contain|drop|grant)|added|no longer (bind|require|soulbound)|reduced (the )?(cost|price|cooldown|requirement))"
LESS = r"(no longer (drop|be found|sold|contain|available)|removed|reduced|decreased|lowered|less often|fewer)"
SUPPLY = r"(drop|harvest|gather|nodes?|give|grant|yield|loot|contain|chance|vendor|sold|found|recipe|cooldown|craft|reward|bind|soulbound)"
DEMAND = r"(now also requires|raids? (are |is )?(now )?(open|available|unlock))"
STRONG = r"(\d+ ?%|twice|doubled|halved|now (also )?(drop|contain|be found|sold)|no longer (drop|be found|sold|available)|chance to (also )?(contain|drop|grant)|removed)"


class Post(html.parser.HTMLParser):
    """Bullets under each date line: [(date, section, text)]. Developers' notes are left out."""
    def __init__(self):
        super().__init__(); self.out, self.date, self.section, self.stack, self.bold, self.para, self.em = [], None, "", [], False, None, 0
    def handle_starttag(self, tag, a):
        if tag == "li": self.stack.append([])
        elif tag in ("ul", "ol") and self.stack: self.stack[-1].append(None)          # a heading for the bullets under it
        elif tag == "p": self.para = []
        elif tag in ("strong", "b"): self.bold = True
        elif tag == "em": self.em += 1
    def handle_endtag(self, tag):
        if tag == "li" and self.stack:
            part = self.stack.pop()
            own = " ".join("".join(x for x in part if x).split())
            parents = [" ".join("".join(x for x in s if x).split()) for s in self.stack]
            if own and (None not in part or len(own.split()) >= 5) and self.date and not own.lower().startswith("developers"): self.out.append((self.date, " › ".join(p for p in [self.section, *parents] if p), own))
        elif tag == "p" and self.para is not None:
            t = " ".join("".join(self.para).split()); self.para = None
            if not self.stack and t:
                m = DATE.match(t)
                if m: self.date, self.section = datetime.strptime(f"{m[1]} {m[2]} {m[3]}", "%B %d %Y").strftime("%Y-%m-%d"), ""
                elif len(t) < 40: self.section = t
        elif tag in ("strong", "b"): self.bold = False
        elif tag == "em": self.em = max(0, self.em - 1)
        elif tag in ("ul", "ol") and self.stack: pass
    def handle_data(self, d):
        if self.em: return
        if self.stack: self.stack[-1].append(d)
        elif self.para is not None: self.para.append(d)


def bullets(cooked, date=None):
    """date: for posts without date lines (patch and test realm notes), the date they were posted."""
    p = Post(); p.date = date; p.feed(cooked or ""); return p.out


# 173. Official patch notes and test realm (PTR) notes for WoW Forever: the topics Blizzard's community managers start, from
# their public topic lists (/topics/created-by/<name>.json, which the forum's robots.txt allows). Test realm changes aren't live,
# so they never pause anything: they're kept as Speculative notes until a live post covers them.
CREATED = "https://us.forums.blizzard.com/en/wow/topics/created-by/{}.json"
AUTHORS = ("kaivax", "linxy")
NOTES = re.compile(r"\b(ptr|test realm|patch notes|development notes)\b", re.I)


def discover(state, now, get=None):
    """WoW Forever patch and test realm topics from the last 60 days: {id: dict(title, ts, ptr)}. Read every 6 hours."""
    get = get or fetch
    found = dict(state.get("notes") or {})
    if now - state.get("notes_read", 0) < 6 * 3600: return found
    for who in AUTHORS:
        try:
            for t in ((get(CREATED.format(who)).get("topic_list") or {}).get("topics") or []):
                title = t.get("title") or ""
                if "forever" not in title.lower() or not NOTES.search(title): continue
                ts = int(datetime.strptime((t.get("created_at") or "")[:19], "%Y-%m-%dT%H:%M:%S").replace(tzinfo=timezone.utc).timestamp())
                if now - ts > 60 * 86400: continue
                found[str(t["id"])] = dict(title=title[:160], ts=ts, ptr=bool(re.search(r"\b(ptr|test realm)\b", title, re.I)))
        except Exception as e:
            print("Couldn't read Blizzard's patch note topics this time:", f"{type(e).__name__}: {e}"[:200])
    state["notes_read"] = now
    return {k: v for k, v in found.items() if now - v["ts"] <= 60 * 86400}


class Matcher:
    """Finds the goods a line is about. names: {id: (name, category)}."""
    def __init__(self, names):
        self.by, self.cat = {}, {}
        for i, (n, c) in names.items():
            low = n.lower()
            if low in STOP or (len(low) < 6 and " " not in low and c not in MARKET) or c.startswith("Made with"): continue
            self.by.setdefault(low, int(i)); self.cat.setdefault(c, set()).add(int(i))
        self.all = {i: (n.lower(), c) for i, (n, c) in names.items()}
        words = sorted(self.by, key=len, reverse=True)
        self.rx = re.compile(r"(?<![\w'])(" + "|".join(map(re.escape, words)) + r")(e?s)?(?![\w'])", re.I) if words else None
    def __call__(self, text, context=""):
        low, ids = text.lower(), set()
        if self.rx: ids |= {self.by[m[1].lower()] for m in self.rx.finditer(low)}
        if not ids:                                            # "herbs" means all of them, unless it names some
            for rx, c in CATEGORY:
                if re.search(rx, low) or re.search(rx, context.lower()) and re.search(SUPPLY, low): ids |= self.cat.get(c, set())
        for rx in KIND:
            for m in re.finditer(rx, low):
                word, kind = m[1], rx.split(") ")[1].split("s\\b")[0]
                ids |= {int(i) for i, (n, c) in self.all.items() if f"{word} {kind}" in n}
        if re.search(r"(not apply|except|excluding|excluded).{0,40}scarce|scarce.{0,30}(not affected|unaffected|excluded|exempt)", low): ids -= self.cat.get("scarce", set())
        return ids


def classify(text, context=""):
    """Which way it should push prices: 'more' (more supply), 'less' (less supply), 'demand' (more demand), 'need' (less demand)
    or 'change', and whether it's strong."""
    low = (context + " " + text).lower()
    if re.match(r"\s*(fixed|corrected|resolved)\b", text.lower()) and not re.search(SUPPLY, text.lower()): return None, False
    way, own = "change", text.lower()
    # "Now requires 20 Gromsblood (was 30)": fewer needed is less demand, more needed is more. Without the old amount, it's just a change.
    if re.search(r"\brequires?\b", own) and not re.search(r"now also requires", own):
        pairs = [(int(a), int(b)) for a, b in re.findall(r"(\d+)\s[^()\d]*?\(\s*(?:was|from)\s+(\d+)\s*\)", own)]
        if not pairs: return "change", False
        if all(a < b for a, b in pairs): way = "need"
        elif all(a > b for a, b in pairs): way = "demand"
        else: return "change", False
        return way, any(abs(a / b - 1) >= .2 for a, b in pairs if b)
    more = re.search(MORE, low) and re.search(SUPPLY, low)
    less = re.search(LESS, own) and re.search(SUPPLY, own) and not re.search(r"reduced (the )?(cost|price|cooldown|requirement)", own)
    up = re.search(r"(increased|twice|doubled|\d+ ?% more|more often|chance to (also )?(contain|drop|grant))", own)
    down = re.search(r"(\d+ ?% less|less often|fewer|decreased|lowered|no longer (drop|be found|sold|contain|available)|removed)", own)
    if re.search(DEMAND, own): way = "demand"
    elif more and less and up and down: way = "more" if up.start() < down.start() else "less"    # whichever it says first is the main change
    elif less and (down or not more): way = "less"
    elif more: way = "more"
    elif less: way = "less"
    return way, way != "change" and bool(re.search(STRONG, low))


def when(date, seen, first):
    """The time a change took effect: when first seen, or for ones that were already there, the evening after its date (US time)."""
    d = datetime.strptime(date, "%Y-%m-%d").replace(tzinfo=timezone.utc).timestamp() + 25 * 3600
    return int(d) if first or seen - d > 2 * 86400 else int(seen)


def fetch(url):
    req = urllib.request.Request(url, headers={"User-Agent": "MarketTrader (a personal price tracker for WoW Forever)", "Accept": "application/json"})
    with urllib.request.urlopen(req, timeout=20) as r: return json.loads(r.read().decode("utf-8"))


def update(state, now, names, scarce=(), get=fetch, topics=TOPICS):
    """Reads the topics if an hour has passed and adds what is new. Never raises: a failed read keeps what was there."""
    state = dict(state or {}); state.setdefault("entries", []); first = not state.get("read")
    for e in state["entries"]:                                   # read again with today's rules, so earlier mistakes are put right
        way, strong = classify(e["text"], e.get("section", ""))
        if way: e["way"], e["strong"] = way, strong
    if now - state.get("read", 0) < EVERY: return state
    match = Matcher(names); match.cat["scarce"] = set(map(int, scarce))
    known = {e["key"] for e in state["entries"]}
    if topics is TOPICS and get is fetch: state["notes"] = discover(state, now, get)
    notes = state.get("notes") or {}
    try:
        for topic in list(topics) + [int(k) for k in notes if int(k) not in topics]:
            t = get(FORUM.format(topic)); post = (t.get("post_stream") or {}).get("posts", [{}])[0]
            if (post.get("username") or "").lower() not in STAFF and not post.get("staff"): continue
            note = notes.get(str(topic))
            posted = datetime.fromtimestamp(note["ts"], timezone.utc).strftime("%Y-%m-%d") if note else None
            for date, section, text in bullets(post.get("cooked"), posted):
                key = f"{topic}:{date}:{text}"[:300]
                if key in known: continue
                known.add(key)
                way, strong = classify(text, section)
                ids = match(text, section) if way else set()
                if way == "demand" and not ids and re.search(r"\braids?\b", text.lower()): ids = set().union(*(match.cat.get(c, set()) for c in ("Flask", "Elixir", "Potion")))
                if not ids: continue
                state["entries"].append(dict(key=key, ts=when(date, now, first), date=date, section=section, text=text[:400], way=way, strong=strong,
                                             ids=sorted(ids), url=f"https://us.forums.blizzard.com/en/wow/t/{topic}", ptr=bool(note and note["ptr"])))
        state["read"] = now; state.pop("error", None)
    except Exception as e:                                     # the prices matter more: carry on without news
        state["error"] = f"{type(e).__name__}: {e}"[:200]; print("Couldn't read Blizzard's news this time:", state["error"])
    state["entries"] = sorted((e for e in state["entries"] if now - e["ts"] < KEEP), key=lambda e: -e["ts"])
    return state


def paused(state, now, recipes):
    """{id: (since, until, entry key)} for goods hit by a strong change in the last week or two, and goods made from them.
    since is None for goods made from them: their own history is kept."""
    out = {}
    for e in sorted((state or {}).get("entries", []), key=lambda e: e["ts"]):
        if not e["strong"] or now - e["ts"] > ADVICE or e.get("ptr"): continue          # 173: test realm changes aren't live
        for i in e["ids"]: out[i] = (e["ts"], e["ts"] + PAUSE, e["key"])
    for r in recipes:
        if r["product"] not in out:
            hit = [out[i] for i, _ in r["reagents"] if i in out and out[i][0]]
            if hit: out[r["product"]] = (None, max(h[1] for h in hit), hit[0][2])
    return out


def measure(state, rows, now, sold):
    """For the dashboard: each change with how the prices of its busiest goods have moved since. rows: {id: hourly rows}."""
    out = []
    for e in (state or {}).get("entries", []):
        moves = []
        for i in sorted(e["ids"], key=lambda i: -(sold.get(i) or 0))[:40]:
            h = rows.get(i) or []
            before = [r[1] for r in h if e["ts"] - 86400 <= r[0] < e["ts"] and r[1]]
            after = [r for r in h if r[0] >= e["ts"] and r[1]]
            if before and after: moves.append([i, int(statistics.median(before)), after[-1][1]])
        changes = [b / a - 1 for _, a, b in moves]
        out.append(dict(ts=e["ts"], date=e["date"], section=e["section"], text=e["text"], way=e["way"], strong=e["strong"], url=e["url"], key=e["key"], ptr=bool(e.get("ptr")), ids=e["ids"][:60],
                        n=len(e["ids"]), moves=moves[:12], change=round(statistics.median(changes) * 100) if changes else None))
    return out[:60]


OPENS = re.compile(r"\b(open|opens|unlock|unlocks|available|release|releases|launch|launches)\b", re.I)
RAID = re.compile(r"\b(raids?|Blackwing Lair|Molten Core|Zul'Gurub|Ahn'Qiraj|Naxxramas|Onyxia's Lair|Hyjal Summit|Barrow Deeps|[A-Z][\w']+ (?:Lair|Summit|Deeps|Keep|Spire|Sanctum|Core|Temple))\b")
ON = re.compile(rf"\b({MONTHS})\s+(\d{{1,2}})(?:st|nd|rd|th)?(?:,?\s*(20\d\d))?\b", re.I)


def events(state, now, extra=(), hour=4):
    """Raid openings ahead (and in the last two days), for the addon's "sell before the rush": [[time, name]].
    From Blizzard's posts that name a raid, say it opens, and give a date; plus any you list in config.json (raid_openings: [["2027-01-13", "Blackwing Lair"]])."""
    out = {}
    def add(day, name):
        try: ts = int(datetime.strptime(day, "%Y-%m-%d").replace(tzinfo=timezone.utc).timestamp()) + hour * 3600
        except ValueError: return
        if -2 * 86400 <= ts - now <= 30 * 86400: out[ts] = name
    for e in (state or {}).get("entries", []):
        text = e.get("text") or ""
        r, d = RAID.search(text), ON.search(text)
        if not (r and d and OPENS.search(text)): continue
        year = int(d[3]) if d[3] else datetime.fromtimestamp(e["ts"], timezone.utc).year
        try: day = datetime.strptime(f"{d[1]} {d[2]} {year}", "%B %d %Y")
        except ValueError: continue
        if not d[3] and day.timestamp() < e["ts"] - 86400: day = day.replace(year=year + 1)         # "January 13" written in December
        name = r[1] if r[1].lower() not in ("raid", "raids") else "a raid opening"
        add(day.strftime("%Y-%m-%d"), name)
    for day, name in extra: add(day, name)
    return [[t, n] for t, n in sorted(out.items())]
