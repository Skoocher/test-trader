"""212, 214. What kind of thing an item that doesn't stack is: quality, item level, weapon or armour, vendor price, and whether it
binds when picked up. Read from Blizzard's item data a few hundred at a time and kept, so every piece of gear on the auction
house is known within a few hours and never asked about again."""
QUALITY = {"POOR": 0, "COMMON": 1, "UNCOMMON": 2, "RARE": 3, "EPIC": 4, "LEGENDARY": 5}
WEAPON, ARMOR = 2, 4
PER_RUN = 400


def parse(data):
    """[quality, item level, class (2 weapon, 4 armour), vendor price, 1 if it binds on pickup, name] from one item's data."""
    if not data: return None
    q = data.get("quality") or {}
    quality = QUALITY.get(q.get("type") if isinstance(q, dict) else q, 1)
    cls = (data.get("item_class") or {}).get("id")
    preview = data.get("preview_item") or {}
    bind = ((preview.get("binding") or {}).get("type") or "").upper()
    name = data.get("name")
    if isinstance(name, dict): name = name.get("en_GB") or name.get("en_US")
    level = data.get("level") or (preview.get("level") or {}).get("value") or 0
    return [quality, int(level or 0), int(cls) if cls is not None else -1, int(data.get("sell_price") or 0), 1 if bind == "ON_ACQUIRE" else 0, name or ""]


RETRY_DAYS, RETRIES = 14, 100


def empty(v):
    """True if Blizzard had nothing for it (or only what we filled in ourselves)."""
    return not v or v[2] == -1 or (len(v) > 6 and v[6])


def fill(known, ids, get, limit=PER_RUN, day=0):
    """Looks up items not yet known (get(id) -> item data or None), at most `limit` a run. 218: ones Blizzard had nothing for are
    asked again after RETRY_DAYS, up to RETRIES a run after the new ones. Returns how many were added or changed."""
    added, again = 0, 0
    for i in ids:
        v = known.get(str(i))
        retry = v is not None and empty(v) and day and day - (v[7] if len(v) > 7 else 0) >= RETRY_DAYS
        if v is not None and not retry: continue
        if added >= limit or (retry and again >= RETRIES): continue
        try: info = parse(get(i))
        except Exception as e:
            print("Couldn't read item", i, f"{type(e).__name__}: {e}"[:120]); break
        known[str(i)] = info or [*(v or [1, 0, -1, 0, 0, ""])[:6], *([0] if not v or len(v) < 7 else [v[6]]), day]
        added += 1; again += 1 if retry else 0
    return added


def patch(known, facts, classic, names, sells):
    """218: about half of Blizzard's item answers come back empty. Those are filled from what we already know: Forever's item
    list (quality, level, weapon or armour), Classic's item data, names and vendor prices. Anything on the auction house can be
    bought by another player, so it isn't bind on pickup. Marked (index 6) so a later real answer replaces it. Returns how many."""
    n = 0
    for k, v in known.items():
        if not empty(v): continue
        i = int(k)
        f = facts.get(k) or facts.get(i) or classic.get(i) or classic.get(k)
        name = names.get(i) or names.get(k) or v[5]
        if not f and not name: continue
        new = [*(f[:3] if f else v[:3]), ((classic.get(i) or [])[3:4] or [0])[0] or sells.get(i) or v[3], 0, name or "",
               1, v[7] if len(v) > 7 else 0]
        if new != v: known[k] = new; n += 1
    return n
