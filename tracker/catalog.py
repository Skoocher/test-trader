"""Works out which items to track, their names, and the recipes that link them."""
import json, os, time, urllib.parse
from . import disenchant
from .blizzard import ApiError, request

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")
UMBRAL = "https://umbralmarket.com/api/forever/v1"
HERBS = set("""Peacebloom|Silverleaf|Earthroot|Mageroyal|Briarthorn|Swiftthistle|Stranglekelp|Bruiseweed|Wild Steelbloom|
Grave Moss|Kingsblood|Liferoot|Fadeleaf|Goldthorn|Khadgar's Whisker|Wintersbite|Firebloom|Purple Lotus|Wildvine|
Arthas' Tears|Sungrass|Blindweed|Ghost Mushroom|Gromsblood|Golden Sansam|Dreamfoil|Mountain Silversage|Plaguebloom|
Icecap|Black Lotus|Bloodvine|Death Lotus|Demonsage|Marefoil|Frilled Lichen|Stranglevine|Rosecap|Peculiar Fungus|
Nightmare Seed""".replace("\n", "").split("|"))
GEAR_PROFESSIONS = ("blacksmithing", "leatherworking", "tailoring", "engineering", "enchanting")
TRANSMUTED = {"Arcanite Bar", "Gold Bar", "Truesilver Bar", "Legionite Bar", "Living Essence", "Elemental Fire",
              "Essence of Fire", "Essence of Earth", "Essence of Water", "Essence of Air", "Essence of Undeath"}


def category(name, made):
    if name in HERBS: return "Herb"
    if name.endswith("Vial"): return "Vial"
    if "Flask" in name: return "Flask"
    if "Elixir" in name: return "Elixir"
    if "Potion" in name or "Draught" in name: return "Potion"
    return "Other crafted" if made else "Material"


def bundled():
    out = []
    with open(os.path.join(HERE, "recipes.txt"), encoding="utf-8") as f:
        for line in f:
            if line.count("=") != 2: continue
            name, qty, reagents = line.strip().split("=")
            out.append((name, int(qty), [(r.split(" ", 1)[1], int(r.split(" ", 1)[0])) for r in reagents.split(",")]))
    return out


def build(cfg, names=None, live=None):
    """names: {item id: name} from the live list. live: recipes as [{product, qty, reagents, name}]."""
    with open(os.path.join(HERE, "known_ids.json"), encoding="utf-8") as f:
        ids = json.load(f)
    for i, (n, _) in goods().items():
        if n in cfg["extra_items"] or n in cfg.get("always_follow", []): ids.setdefault(n, i)
    cfg = {**cfg, "extra_items": [*cfg["extra_items"], *cfg.get("always_follow", [])]}
    fallback = bundled()
    needed = set(ids) | {n for n, _, rs in fallback for n in [n, *(r for r, _ in rs)]} | HERBS | set(cfg["extra_items"])
    for i, n in sorted((names or {}).items(), key=lambda x: -int(x[0])):
        if n in needed: ids[n] = int(i)           # the live Forever list wins over the older IDs
    ids.update(cfg.get("item_ids", {}))           # your own overrides win over everything
    name_of = {int(i): n for i, n in (names or {}).items()}
    name_of.update({i: n for n, i in ids.items()})

    recipes, missing = [], set()
    if live:
        for r in live:
            if not r.get("product") or not r.get("reagents"): continue
            name_of.setdefault(r["product"], r.get("name") or f"Item {r['product']}")
            recipes.append(dict(product=r["product"], qty=r.get("qty") or 1,
                                reagents=[list(x) for x in r["reagents"]], label=r.get("name") or ""))
    else:
        for n, qty, rs in fallback:
            gone = [x for x in [n, *(r for r, _ in rs)] if x not in ids]
            missing |= set(gone)
            if not gone:
                recipes.append(dict(product=ids[n], qty=qty, reagents=[[ids[r], q] for r, q in rs], label=n))

    made = {r["product"] for r in recipes}
    wanted = made | {i for r in recipes for i, _ in r["reagents"]}
    wanted |= {ids[n] for n in HERBS | set(cfg["extra_items"]) if n in ids}
    items = {i: dict(name=name_of.get(i, f"Item {i}"), cat=category(name_of.get(i, ""), i in made)) for i in wanted}
    for r in recipes:
        r["transmute"] = items[r["product"]]["name"] in TRANSMUTED or "transmute" in r["label"].lower()
    vendor = {i: cfg["vendor_prices_copper"][d["name"]] for i, d in items.items()
              if d["name"] in cfg["vendor_prices_copper"]}
    return dict(items=items, recipes=recipes, vendor=vendor, missing=sorted(missing), names=name_of)


def goods():
    """Classic trade goods and consumables: id -> [name, what a vendor pays]."""
    with open(os.path.join(HERE, "goods.json"), encoding="utf-8") as f:
        return {int(k): v for k, v in json.load(f).items()}


HIDE = ("Leather", "Hide", "Scale", "Scales", "Dragonscale", "Carapace", "Chitin")


def add_professions(cat, cfg):
    """Adds the gear professions you use (config: professions), with everything needed to price making, selling and disenchanting."""
    for r in cat["recipes"]: r.setdefault("prof", "alchemy")
    if "alchemy" not in cfg["professions"]: cat["recipes"] = []
    with open(os.path.join(HERE, "vendor_goods.json"), encoding="utf-8") as f: shop = {int(i): v for i, v in json.load(f).items()}
    with open(os.path.join(HERE, "gear_facts.json"), encoding="utf-8") as f: facts = {int(i): v for i, v in json.load(f).items()}
    for i, v in (cat.get("facts") or {}).items():                        # Forever's own item levels win over Classic's
        facts[int(i)] = [*v[:3], (facts.get(int(i)) or [0] * 4)[3]]
    ref, use = goods(), [p for p in cfg["professions"] if p in GEAR_PROFESSIONS]
    name = lambda i: cat["names"].get(i) or (shop.get(i) or ref.get(i) or [f"Item {i}"])[0]
    cat["gear_facts"] = {}
    for r in cat["gear"]:
        if r["prof"] not in use: continue
        p = r["product"]
        cat["names"].setdefault(p, r["name"])
        cat["recipes"].append(dict(product=p, qty=r["qty"], reagents=[list(x) for x in r["reagents"]], label=r["name"], prof=r["prof"],
                                   transmute="transmute" in r["name"].lower()))
        cat["items"].setdefault(p, dict(name=name(p), cat=r["prof"].capitalize()))
        if p in facts: cat["gear_facts"][p] = facts[p]
        for i, _ in r["reagents"]:
            if i in shop: cat["vendor"].setdefault(i, shop[i][1])
            kind = "Vendor goods" if i in shop else "Leather and hides" if name(i).split()[-1] in HIDE else "Material"
            cat["items"].setdefault(i, dict(name=name(i), cat=kind))
    if use:
        for i, n in disenchant.MATERIALS.items(): cat["items"][i] = dict(name=n, cat="Enchanting")
    return cat


def widen(cat, raw, known, cfg):
    """Adds the busiest other goods on the auction house, so trends outside alchemy are seen too."""
    count = {}
    for a in raw:
        if a.get("unit_price"): count[a["item"]["id"]] = count.get(a["item"]["id"], 0) + 1
    ref = goods()
    name = lambda i: cat["names"].get(i) or ref.get(i, [None])[0]
    already = [i for i in known if i not in cat["items"] and name(i)]        # keep following what we follow
    busy = [i for i, n in sorted(count.items(), key=lambda x: -x[1]) if n >= 8 and i not in cat["items"] and name(i)]
    for i in list(dict.fromkeys(already + busy))[:cfg["max_other_goods"]]:
        cat["items"][i] = dict(name=name(i), cat="Other goods")
    cat["sells"] = {i: ref[i][1] for i in cat["items"] if i in ref and ref[i][1]}
    cat["sells"].update({i: v[3] for i, v in cat.get("gear_facts", {}).items() if v[3]})
    return cat


def fetch_live(cfg):
    """Item names and current alchemy recipes from Umbral Market's free public API."""
    rec, _ = request(UMBRAL + "/recipes?profession=alchemy", tries=2, timeout=60)
    gear = []
    for p in GEAR_PROFESSIONS:
        try: more, _ = request(UMBRAL + "/recipes?profession=" + p, tries=2, timeout=60)
        except ApiError as e: print(f"No {p} recipes this time: {e}"); continue
        gear += [dict(product=r["product"], qty=r.get("qty") or 1, reagents=r["reagents"], name=r.get("name") or "", prof=p, skill=r.get("skill"))
                 for r in more.get("recipes", []) if r.get("product") and r.get("reagents")]
    q = urllib.parse.urlencode(dict(region=cfg["region"], set=cfg["umbral_set"], faction=cfg["umbral_faction"]))
    items, _ = request(UMBRAL + "/items?" + q, tries=2, timeout=60)
    i, n = items["fields"].index("id"), items["fields"].index("name")
    sfx = items["fields"].index("sfx") if "sfx" in items["fields"] else None
    names = {}
    for r in items["rows"]:                        # "of the Eagle" versions share one item ID: keep the plain name
        if r[n] and (sfx is None or not r[sfx] or str(r[i]) not in names): names[str(r[i])] = r[n]
    facts, made = {}, {r["product"] for r in gear}
    if all(k in items["fields"] for k in ("q", "ilvl", "cls")):
        q_, l_, c_ = (items["fields"].index(k) for k in ("q", "ilvl", "cls"))
        facts = {str(r[i]): [r[q_], r[l_], r[c_]] for r in items["rows"] if r[i] in made and all(isinstance(r[k], int) for k in (q_, l_, c_))}
    recipes = [{k: r.get(k) for k in ("product", "qty", "reagents", "name")} for r in rec["recipes"]]
    if len(recipes) < 50:
        raise ValueError("recipe list looks incomplete")
    return names, recipes, gear, facts


def load(cfg, cache_path, fetch=fetch_live, now=None):
    """Uses the live list once a day, then the saved copy, then the copy bundled with the project."""
    now = now or time.time()
    cache = {}
    if os.path.exists(cache_path):
        with open(cache_path, encoding="utf-8") as f: cache = json.load(f)
    if cfg.get("use_umbral_market_for_names_and_recipes") and (now - cache.get("fetched", 0) > 86400 or "facts" not in cache):
        try:
            names, recipes, gear, facts = fetch(cfg)
            merged = {**cache.get("names", {}), **names}
            got = {r["prof"] for r in gear}               # if one profession failed today, keep yesterday's
            gear = gear + [r for r in cache.get("gear", []) if r["prof"] not in got]
            cache = dict(fetched=now, names=merged, recipes=recipes, gear=gear, facts={**cache.get("facts", {}), **facts})
            with open(cache_path, "w", encoding="utf-8") as f: json.dump(cache, f, separators=(",", ":"))
        except (ApiError, KeyError, ValueError, TypeError) as e:
            print(f"Live recipe list unavailable ({e}); using the saved copy.")
    cat = build(cfg, cache.get("names"), cache.get("recipes"))
    cat["gear"], cat["facts"] = cache.get("gear", []), cache.get("facts", {})
    cat["source"] = "umbral" if cache.get("recipes") else "bundled"
    return add_professions(cat, cfg)
