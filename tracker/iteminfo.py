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


def fill(known, ids, get, limit=PER_RUN):
    """Looks up items not yet known (get(id) -> item data or None), at most `limit` a run. Returns how many were added."""
    added = 0
    for i in ids:
        if str(i) in known: continue
        if added >= limit: break
        try: info = parse(get(i))
        except Exception as e:
            print("Couldn't read item", i, f"{type(e).__name__}: {e}"[:120]); break
        known[str(i)] = info or [1, 0, -1, 0, 0, ""]
        added += 1
    return added
