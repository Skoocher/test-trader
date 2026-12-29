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
GEAR_PROFESSIONS = ("blacksmithing", "leatherworking", "tailoring", "engineering", "enchanting", "cooking", "first-aid", "mining")
PROFESSIONS = ("alchemy", *GEAR_PROFESSIONS)
ASKED = [*PROFESSIONS, "sources", "all gear"]                                          # changes when more is wanted from the live list
COOLDOWN = {"Mooncloth", "Refined Deeprock Salt"}                    # can only be made every few days
label = lambda prof: prof.replace("-", " ").capitalize()
made_with = lambda prof: "Made with " + label(prof).lower()
TRANSMUTED = {"Arcanite Bar", "Gold Bar", "Truesilver Bar", "Legionite Bar", "Living Essence", "Elemental Fire",
              "Essence of Fire", "Essence of Earth", "Essence of Water", "Essence of Air", "Essence of Undeath"}


_CLASSIC = None


def classic_facts():
    """Classic's item data kept with the code: {id: [quality, level, class, vendor price]}."""
    global _CLASSIC
    if _CLASSIC is None:
        with open(os.path.join(HERE, "gear_facts.json"), encoding="utf-8") as f: _CLASSIC = {int(i): v for i, v in json.load(f).items()}
    return _CLASSIC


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
    name_of = {i: n for n, i in ids.items()}
    name_of.update({int(i): n for i, n in (names or {}).items()})      # Forever's own names win: 9206 is Elixir of Greater Strength

    recipes, missing = [], set()
    if live:
        for r in live:
            if not r.get("product") or not r.get("reagents"): continue
            name_of.setdefault(r["product"], r.get("name") or f"Item {r['product']}")
            recipes.append(dict(product=r["product"], qty=r.get("qty") or 1,
                                reagents=[list(x) for x in r["reagents"]], label=r.get("name") or "", skill=r.get("skill"), taught=r.get("taught")))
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
    facts = dict(classic_facts())
    for i, v in (cat.get("facts") or {}).items():                        # Forever's own item levels win over Classic's
        facts[int(i)] = [*v[:3], (facts.get(int(i)) or [0] * 4)[3]]
    ref, use = goods(), [p for p in cfg["professions"] if p in GEAR_PROFESSIONS]
    name = lambda i: cat["names"].get(i) or (shop.get(i) or ref.get(i) or [f"Item {i}"])[0]
    cat["gear_facts"] = {}
    for r in cat["gear"]:
        if r["prof"] not in use: continue
        p = r["product"]
        cat["names"].setdefault(p, r["name"])
        cat["recipes"].append(dict(product=p, qty=r["qty"], reagents=[list(x) for x in r["reagents"]], label=r["name"], prof=r["prof"], skill=r.get("skill"), taught=r.get("taught"),
                                   transmute="transmute" in r["name"].lower() or name(p) in COOLDOWN))
        cat["items"].setdefault(p, dict(name=name(p), cat=made_with(r["prof"])))
        if p in facts: cat["gear_facts"][p] = facts[p]
        for i, _ in r["reagents"]:
            if i in shop: cat["vendor"].setdefault(i, shop[i][1])
            kind = "Vendor goods" if i in shop else "Leather and hides" if name(i).split()[-1] in HIDE else "Material"
            cat["items"].setdefault(i, dict(name=name(i), cat=kind))
    if use:
        for i, n in disenchant.MATERIALS.items(): cat["items"][i] = dict(name=n, cat="Enchanting")
    return cat


# The game's own item classes: 7 trade goods, 5 reagents, 3 gems, 0 consumables, each with a subclass.
TRADE = {1: "Engineering", 2: "Engineering", 3: "Engineering", 4: "Gems", 5: "Cloth", 6: "Leather and hides", 7: "Ore, bars and stone",
         8: "Meat and cooking", 9: "Herb", 10: "Elemental", 12: "Enchanting"}
CONSUMABLE = {0: "Engineering", 1: "Potion", 2: "Elixir", 3: "Flask", 4: "Scrolls", 5: "Food and drink", 6: "Weapon oils and stones", 7: "Bandages"}
ODD = "Power Might Flurry Chill Ember Escape Guile Force Ward Spire Yield Charge Restore".split()
ZANDALAR = "Blue Bronze Gold Green Orange Purple Red Silver Yellow Zulian Razzashi Hakkari Gurubashi Vilebranch Witherbark Sandfury Skullsplitter Bloodscalp".split()
EVERYDAY = ("Food and drink", "Bandages", "Other consumables", "Scrolls")             # followed once a few are listed


def plain_gear(cat):
    """Weapons and armour of uncommon quality or lower. They are worth making or buying only to disenchant."""
    facts = {**{int(i): v for i, v in (cat.get("facts") or {}).items()}, **cat.get("gear_facts", {})}
    return {i for i, v in facts.items() if v[2] in (2, 4) and v[0] <= 2}


def kinds(cat):
    """item id -> the kind of crafting material or consumable it is."""
    with open(os.path.join(HERE, "kinds.json"), encoding="utf-8") as f: out = {i: k for k, ids in json.load(f).items() for i in ids}
    for i, (cls, sub) in (cat.get("kinds") or {}).items():                   # Forever's own list wins over Classic's
        k = {7: TRADE.get(sub, "Other trade goods"), 5: "Reagents", 3: "Gems", 0: CONSUMABLE.get(sub, "Other consumables")}.get(cls)
        if k and not (int(i) in out and k in ("Other trade goods", "Other consumables")): out[int(i)] = k
    for r in cat.get("gear", []):                                            # anything a profession uses is a crafting material
        for i, _ in r["reagents"]: out.setdefault(i, "Other trade goods")
    out.update(dict.fromkeys(disenchant.MATERIALS, "Enchanting"))
    for i, n in cat["names"].items():                                        # raid goods the game files under "quest"
        if i not in out and (n.startswith(("Juju ", "Crystal ")) and n.split()[-1] in ODD or n.endswith(("Hakkari Bijou", " Coin")) and n.split()[0] in ZANDALAR):
            out[i] = "Other consumables" if n.split()[-1] in ODD else "Reagents"
    for i, k in out.items():                                                 # sharpening stones and oils sit among the odds and ends
        if k in ("Other consumables", "Other trade goods", "Weapon oils and stones"):
            n = cat["names"].get(i) or ""
            if any(w in n for w in ("Sharpening Stone", "Weightstone", "Wizard Oil", "Mana Oil", "Shadow Oil", "Frost Oil")): out[i] = "Weapon oils and stones"
            elif "Armor Kit" in n or "Spike" in n or "Counterweight" in n: out[i] = "Armor kits and spikes"
    return out


def lessons(cat):
    """Adds learn = {skill, items, from, info, cost} to every recipe: what it takes to learn it. The recipe items come from
    Forever's live list; what is known about where each one is found comes from Classic, so Forever's new ones say Unknown
    until the addon has read the game's own text from your profession window."""
    with open(os.path.join(HERE, "recipes_from.json"), encoding="utf-8") as f: ref = json.load(f)
    for r in cat["recipes"]:
        skill, old = ref["learn"].get(f"{r['prof']}:{r['product']}", [None, None])
        items = r.get("taught") if r.get("taught") is not None else old
        known = [ref["items"][str(i)] for i in items or [] if str(i) in ref["items"]]
        best = next((k for k in known if k[1] != "Unknown"), None)
        where = "Unknown" if items is None else "Trainer" if not items else best[1] if best else "Unknown"
        r["learn"] = {"skill": r.get("skill") or skill or None, "items": items or [], "from": where, "info": best[2] if best else "", "cost": best[3] if best and where == "Vendor" else 0,
                      "name": (best or (known[0] if known else [None]))[0]}
    return cat


# 158: the Darkmoon cards and decks, followed (and their starter history filled) like everything else
SUITS = {"Beasts": (19228, [19227, 19230, 19231, 19232, 19233, 19234, 19235, 19236]), "Elementals": (19267, [19268, 19269, 19270, 19271, 19272, 19273, 19274, 19275]),
         "Portals": (19277, [19276, 19278, 19279, 19280, 19281, 19282, 19283, 19284]), "Warlords": (19257, [19258, 19259, 19260, 19261, 19262, 19263, 19264, 19265])}
DARKMOON = {}
for _suit, (_deck, _cards) in SUITS.items():
    DARKMOON[_deck] = f"{_suit} Deck"
    for _rank, _i in zip(["Ace", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight"], _cards): DARKMOON[_i] = f"{_rank} of {_suit}"


def widen(cat, raw, known, cfg):
    """Adds every crafting material and consumable on the auction house, then the busiest other goods."""
    count, listed = {}, {}
    for a in raw:
        i = a["item"]["id"]; listed[i] = listed.get(i, 0) + 1
        if a.get("unit_price"): count[i] = count.get(i, 0) + 1
    ref = goods()
    for i, (n, _) in ref.items(): cat["names"].setdefault(i, n)
    kind = kinds(cat) if cfg["follow_all_materials"] else {}
    name = lambda i: cat["names"].get(i) or ref.get(i, [None])[0]
    for i, d in cat["items"].items():
        if d["cat"] in ("Material", "Other crafted", *map(made_with, PROFESSIONS)) and i in kind: d["cat"] = kind[i]
    for i in dict.fromkeys([*known, *listed]):
        if i in kind and i not in cat["items"] and name(i) and (i in known or kind[i] not in EVERYDAY or listed[i] >= 3):
            cat["items"][i] = dict(name=name(i), cat=kind[i])
    already = [i for i in known if i not in cat["items"] and name(i)]        # keep following what we follow
    busy = [i for i, n in sorted(count.items(), key=lambda x: -x[1]) if n >= 8 and i not in cat["items"] and name(i)]
    for i in list(dict.fromkeys(already + busy))[:cfg["max_other_goods"]]:
        cat["items"][i] = dict(name=name(i), cat="Other goods")
    for i, n in DARKMOON.items():
        cat["names"].setdefault(i, n); cat["items"].setdefault(i, dict(name=n, cat="Darkmoon cards"))
    cat["sells"] = {i: ref[i][1] for i in cat["items"] if i in ref and ref[i][1]}
    cat["sells"].update({i: v[3] for i, v in cat.get("gear_facts", {}).items() if v[3]})
    price = {}                                                               # recipes themselves for sale
    for a in raw:
        p = a.get("buyout") or a.get("unit_price")
        if p: price[a["item"]["id"]] = min(p, price.get(a["item"]["id"], p))
    for r in cat["recipes"]:
        offers = [price[i] for i in (r.get("learn") or {}).get("items", []) if i in price]
        if offers: r["learn"]["auction"] = min(offers)
    return cat


def fetch_live(cfg):
    """Item names and current alchemy recipes from Umbral Market's free public API."""
    rec, _ = request(UMBRAL + "/recipes?profession=alchemy", tries=2, timeout=60)
    gear = []
    for p in GEAR_PROFESSIONS:
        try: more, _ = request(UMBRAL + "/recipes?profession=" + p, tries=2, timeout=60)
        except ApiError as e: print(f"No {p} recipes this time: {e}"); continue
        gear += [dict(product=r["product"], qty=r.get("qty") or 1, reagents=r["reagents"], name=r.get("name") or "", prof=p, skill=r.get("skill"), taught=r.get("taught_by"))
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
        facts = {str(r[i]): [r[q_], r[l_], r[c_]] for r in items["rows"] if (r[i] in made or r[c_] in (2, 4)) and all(isinstance(r[k], int) for k in (q_, l_, c_))}
    sorts = {}
    if all(k in items["fields"] for k in ("cls", "sub")):
        c_, s_ = items["fields"].index("cls"), items["fields"].index("sub")
        sorts = {str(r[i]): [r[c_], r[s_]] for r in items["rows"] if r[c_] in (0, 3, 5, 7) and isinstance(r[c_], int) and isinstance(r[s_], int)}
    recipes = [{**{k: r.get(k) for k in ("product", "qty", "reagents", "name", "skill")}, "taught": r.get("taught_by")} for r in rec["recipes"]]
    if len(recipes) < 50:
        raise ValueError("recipe list looks incomplete")
    return names, recipes, gear, facts, sorts


def load(cfg, cache_path, fetch=fetch_live, now=None):
    """Uses the live list once a day, then the saved copy, then the copy bundled with the project."""
    now = now or time.time()
    cache = {}
    if os.path.exists(cache_path):
        with open(cache_path, encoding="utf-8") as f: cache = json.load(f)
    if cfg.get("use_umbral_market_for_names_and_recipes") and (now - cache.get("fetched", 0) > 86400 or "kinds" not in cache or cache.get("asked") != ASKED):      # new professions are fetched at once
        try:
            names, recipes, gear, facts, *sorts = fetch(cfg)
            merged = {**cache.get("names", {}), **names}
            got = {r["prof"] for r in gear}               # if one profession failed today, keep yesterday's
            gear = gear + [r for r in cache.get("gear", []) if r["prof"] not in got]
            cache = dict(fetched=now, asked=ASKED, names=merged, recipes=recipes, gear=gear, facts={**cache.get("facts", {}), **facts},
                         kinds={**cache.get("kinds", {}), **(sorts[0] if sorts else {})})
            with open(cache_path, "w", encoding="utf-8") as f: json.dump(cache, f, separators=(",", ":"))
        except (ApiError, KeyError, ValueError, TypeError) as e:
            print(f"Live recipe list unavailable ({e}); using the saved copy.")
    cat = build(cfg, cache.get("names"), cache.get("recipes"))
    cat["gear"], cat["facts"], cat["kinds"] = cache.get("gear", []), cache.get("facts", {}), cache.get("kinds", {})
    cat["source"] = "umbral" if cache.get("recipes") else "bundled"
    return lessons(add_professions(cat, cfg))


def unnamed(cat):
    """Item ids the catalog only knows by number: ingredients and products nobody has listed, so no name came with them."""
    ids = set(cat["items"]) | {r["product"] for r in cat["recipes"]} | {i for r in cat["recipes"] for i, _ in r["reagents"]}
    return sorted(i for i in ids if (cat["items"].get(i, {}).get("name") or cat["names"].get(i) or f"Item {i}") == f"Item {i}")


def fill_names(cat, cache, lookup, now, most=60, again=7 * 86400):
    """Gives a name to every item known only by number, from a cache of earlier answers, else by asking (most per run).
    cache: {"id": [name or "", when asked]}. Ones Blizzard didn't know are asked again after a week. Returns how many were asked."""
    asked = 0
    for i in unnamed(cat):
        hit = cache.get(str(i))
        if not hit or not hit[0] and now - hit[1] > again:
            if asked >= most: continue
            asked += 1
            try: name = lookup(i)
            except Exception as e:                          # a blip: try again next run
                print(f"Couldn't look up the name of item {i}: {e}"); continue
            hit = cache[str(i)] = [name or "", int(now)]
        if hit[0]:
            cat["names"][i] = hit[0]
            if i in cat["items"]: cat["items"][i]["name"] = hit[0]
    return asked
