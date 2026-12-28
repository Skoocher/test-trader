"""What gear disenchants into. Item-level brackets come from Forever's client data and match Classic's; the chances are
community averages from thousands of recorded disenchants. One item can give more or less, so values are averages.

Only results you can count on are valued: anything rarer than DEPENDABLE is treated as a bonus, not as profit. Nexus Crystals
are never counted, since they come from epics or from luck."""

MATERIALS = {10940: "Strange Dust", 11083: "Soul Dust", 11137: "Vision Dust", 11176: "Dream Dust", 16204: "Illusion Dust",
             10938: "Lesser Magic Essence", 10939: "Greater Magic Essence", 10998: "Lesser Astral Essence", 11082: "Greater Astral Essence",
             11134: "Lesser Mystic Essence", 11135: "Greater Mystic Essence", 11174: "Lesser Nether Essence", 11175: "Greater Nether Essence",
             16202: "Lesser Eternal Essence", 16203: "Greater Eternal Essence", 10978: "Small Glimmering Shard", 11084: "Large Glimmering Shard",
             11138: "Small Glowing Shard", 11139: "Large Glowing Shard", 11177: "Small Radiant Shard", 11178: "Large Radiant Shard",
             14343: "Small Brilliant Shard", 14344: "Large Brilliant Shard", 20725: "Nexus Crystal"}
WEAPON, ARMOR = 2, 4
DEPENDABLE, NEXUS = .15, 20725
UNCOMMON, RARE, EPIC = 2, 3, 4

# top item level, (dust, from, to), (essence, from, to), shard, armor chances, weapon chances (dust, essence, shard)
GREEN = [(15, (10940, 1, 2), (10938, 1, 2), None, (.80, .20, 0), (.20, .80, 0)),
         (20, (10940, 2, 3), (10939, 1, 2), 10978, (.75, .20, .05), (.20, .75, .05)),
         (25, (10940, 4, 6), (10998, 1, 2), 10978, (.75, .15, .10), (.15, .75, .10)),
         (30, (11083, 1, 2), (11082, 1, 2), 11084, (.75, .20, .05), (.20, .75, .05)),
         (35, (11083, 2, 5), (11134, 1, 2), 11138, (.75, .20, .05), (.20, .75, .05)),
         (40, (11137, 1, 2), (11135, 1, 2), 11139, (.75, .20, .05), (.20, .75, .05)),
         (45, (11137, 2, 5), (11174, 1, 2), 11177, (.75, .20, .05), (.20, .75, .05)),
         (50, (11176, 1, 2), (11175, 1, 2), 11178, (.75, .20, .05), (.20, .75, .05)),
         (55, (11176, 2, 5), (16202, 1, 2), 14343, (.75, .20, .05), (.22, .75, .03)),
         (60, (16204, 1, 2), (16203, 1, 2), 14344, (.75, .20, .05), (.22, .75, .03)),
         (65, (16204, 2, 5), (16203, 2, 3), 14344, (.75, .20, .05), (.22, .75, .03))]
BLUE = [(25, 10978), (30, 11084), (35, 11138), (40, 11139), (45, 11177), (50, 11178), (55, 14343), (65, 14344)]
PURPLE = [(45, 11177, 2, 4), (50, 11178, 2, 4), (55, 14343, 2, 4), (60, 20725, 1, 1), (999, 20725, 1, 2)]


DUSTS = {10940, 11083, 11137, 11176, 16204}
ESSENCES = {10938, 10939, 10998, 11082, 11134, 11135, 11174, 11175, 16202, 16203}
# 191: the Arcane Salvager, a Forever camp station: the community's figure is a 50% chance of one extra dust or essence (never a
# shard). Every disenchant value is worked out beside it; the addon swaps in your own measured figure once it has 100 disenchants.
SALVAGER = .5


def results(quality, level, kind):
    """[(material, chance, from, to)], or [] if it can't be disenchanted or isn't covered by the table."""
    if kind not in (WEAPON, ARMOR) or not level or level < 1: return []
    if quality == UNCOMMON:
        for top, dust, essence, shard, armor, weapon in GREEN:
            if level <= top:
                d, e, s = armor if kind == ARMOR else weapon
                return [(dust[0], d, *dust[1:]), (essence[0], e, *essence[1:])] + ([(shard, s, 1, 1)] if shard else [])
    if quality == RARE:
        for top, shard in BLUE:
            if level <= top: return [(shard, .995, 1, 1), (20725, .005, 1, 1)] if level > 55 else [(shard, 1, 1, 1)]
    if quality == EPIC:
        for top, item, lo, hi in PURPLE:
            if 40 <= level <= top: return [(item, 1, lo, hi)]
    return []
