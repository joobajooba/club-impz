extends Node
## The game's tables, as data (docs/GODOT.md section 6). Loaded as the GameData autoload.
## Five gathering skills share one shape: each tier has a raw item you gather, a made item a station
## turns it into, and a rare drop. Every number is decided in docs/DECISIONS.md (D-numbers next to
## each table) unless it says Proposed or TEST. Battle data and prices are Proposed or TEST only:
## the user asked for playable versions before deciding them (2026-10-22).

const ENERGY_MAX := 100
const GATHER_ENERGY := 5          # every gathering action, shared pool (D-008, D-061)
const RESET_SECONDS := 12 * 3600  # energy refills at 00:00 and 12:00 UTC (D-057)
const RESPAWN := 10.0             # veins, plants, animals, trees and fishing spots (D-007, D-064, D-067, D-105, D-109)
const INVENTORY_COLUMNS := 6      # a 6 x 8 grid (D-008), plus bought rows of 6 (D-077)
const INVENTORY_ROWS := 8
const STABLE_SLOTS := 6           # D-095

# --- gathering skills ----------------------------------------------------------

## verb: the prompt ("Mine Tin"). tool: the tool kind. station: where raw becomes made.
const SKILLS := {
	"mining": {label = "Mining", verb = "Mine", tool = "pickaxe", station = "furnace"},
	"foraging": {label = "Foraging", verb = "Pick", tool = "sickle", station = "drying_rack"},
	"hunting": {label = "Hunting", verb = "Hunt", tool = "bow", station = "tanning_rack"},
	"lumbering": {label = "Lumbering", verb = "Chop", tool = "axe", station = "sawbench"},
	"fishing": {label = "Fishing", verb = "Fish", tool = "rod", station = "campfire"},
}

## Mining (D-005, D-012, D-020, D-054, D-055): [id, label, file, gem, ore per ingot, coal per ingot].
## Coal (smelt 0) has no ingot. Titanite and Dreadstone pictures still use the old file names.
const _ORES := [
	["tin", "Tin", "tin", "topaz", 2, 0], ["copper", "Copper", "copper", "sapphire", 2, 0],
	["iron", "Iron", "iron", "amethyst", 3, 0], ["coal", "Coal", "coal", "ruby", 0, 0],
	["gold", "Gold", "gold", "emerald", 3, 1], ["obsidian", "Obsidian", "obsidian", "jade", 4, 1],
	["titanite", "Titanite", "mithril", "diamond", 4, 1], ["dreadstone", "Dreadstone", "adamantite", "painite", 5, 2],
	["void", "Void Stone", "void", "arcanium", 5, 2], ["stellarite", "Stellarite", "stellarite", "eclipsium", 5, 2],
]
const GEMS := {
	topaz = "Topaz", sapphire = "Sapphire", amethyst = "Amethyst", ruby = "Ruby", emerald = "Emerald",
	jade = "Jade", diamond = "Diamond", painite = "Painite", arcanium = "Arcanium", eclipsium = "Eclipsium",
}
## Vein colours from each ore picture: TEST art until each tier has its own vein.
const ORE_LOOKS := {
	"tin": {ore = "#9eaab6", metal = 0.8, rough = 0.3, top = "#8f939e", side = "#676768"},
	"iron": {ore = "#aab0ba", metal = 0.9, rough = 0.3, top = "#6a625a", side = "#4e5158"},
	"coal": {ore = "#1c1c21", metal = 0.1, rough = 0.55, top = "#4c4742", side = "#3a3836"},
	"gold": {ore = "#ffb21f", metal = 0.95, rough = 0.25, top = "#a8873f", side = "#8a7a62"},
	"obsidian": {ore = "#251b33", metal = 0.3, rough = 0.06, top = "#3e3449", side = "#2c2830"},
	"titanite": {ore = "#d9caff", metal = 0.8, rough = 0.2, top = "#8f87a8", side = "#9c97ad", glow = "#2c2058"},
	"dreadstone": {ore = "#8c2629", metal = 0.75, rough = 0.3, top = "#6b3b31", side = "#5a3a36"},
	"void": {ore = "#4d2a91", metal = 0.3, rough = 0.3, top = "#2b2337", side = "#2a2234", glow = "#3a167a"},
	"stellarite": {ore = "#4a8bea", metal = 0.5, rough = 0.2, top = "#2b3b5c", side = "#27324a", glow = "#1b4bb0"},
}

## Foraging (D-022 to D-026, D-062): [id, label, plants per bundle, model, stem colour, flower colour].
## The model is a kit plant recoloured from the plant picture: TEST art.
const _PLANTS := [
	["nettle", "Nettle", 2, "Fern_1", "#3c8a34", "#6cb454"],
	["marigold", "Marigold", 2, "Flower_4_Group", "#4f8a2c", "#fc9c3c"],
	["bluebell", "Bluebell", 3, "Flower_3_Group", "#3f7d3a", "#4c7cf0"],
	["thornroot", "Thornroot", 3, "Plant_7", "#845424", "#d9c49a"],
	["sunpetal", "Sunpetal", 4, "Flower_4_Group", "#5d7d22", "#fccc3c"],
	["nightshade", "Nightshade", 4, "Plant_1", "#3c843c", "#6a2c8a"],
	["frostbloom", "Frostbloom", 5, "Flower_3_Group", "#6a87a8", "#d6ecff"],
	["bloodcap", "Bloodcap", 5, "Mushroom_Common", "#ccb49c", "#e43c3c"],
	["voidlily", "Voidlily", 5, "Flower_4_Single", "#2c2440", "#7a3cd8"],
	["starmoss", "Starmoss", 5, "Clover_2", "#24549c", "#ffd84a"],
]

## Hunting: the mobs out in the world (scripts/world/mob.gd), weakest first. J00BA 2026-12-12 (D-151): the sword
## attacks mobs, and their drops are the hunting items, so the ladder is the world's nine mobs, not D-032's sixteen
## animals. D-033, D-068, D-069 and D-071 carry over by tier. [id (the mob kind), label, hides per leather, trophy id,
## trophy label, body colour, mark colour, raw label, made label, hit points (Proposed)]. Icons are TEST art
## recoloured from the old animals' (build scripts/make_mob_item_icons.py).
const _ANIMALS := [
	["pig", "Pig", 2, "curly_tail", "Curly Tail", "#e8a0a0", "#f6d0cc", "Pig Hide", "Pig Leather", 30],
	["cow", "Cow", 2, "cow_horn", "Cow Horn", "#8a5a3a", "#f2ece0", "Cow Hide", "Cow Leather", 45],
	["highland_cow", "Highland Cow", 2, "highland_horn", "Highland Horn", "#b8642c", "#e8c890", "Highland Cow Hide", "Highland Cow Leather", 70],
	["wolf", "Wolf", 3, "wolf_fang", "Wolf Fang", "#6c6c84", "#c8c8d8", "Wolf Pelt", "Wolf Leather", 90],
	["ogre", "Ogre", 3, "ogre_tusk", "Ogre Tusk", "#6a8a3a", "#c8b878", "Ogre Hide", "Ogre Leather", 160],
	["pale_dragon", "Pale Dragon", 3, "frozen_heart", "Frozen Heart", "#cce4fc", "#8484cc", "Pale Dragon Scale", "Pale Dragonhide", 220],
	["dragon", "Dark Dragon", 4, "dragon_eye", "Dragon Eye", "#2a2438", "#8a4cff", "Dark Dragon Scale", "Dark Dragonhide", 320],
	["stone_golem", "Stone Golem", 4, "golem_core", "Golem Core", "#7c7c84", "#f0a040", "Golem Stoneskin", "Golem Plate", 420],
	["ember_dragon", "Ember Dragon", 5, "ember_scale", "Ember Scale", "#b42424", "#ff9a3c", "Ember Dragon Scale", "Ember Dragonhide", 550],
]
## Old hunting ids (D-032's animals) -> the new ones of the same place on the ladder, so saves keep what they had
## (autoload/save.gd). Sixteen tiers fold into nine: old tier t becomes new tier ceil(t * 9 / 16).
const _OLD_ANIMALS := ["hare", "fox", "boar", "wolf", "goldhorn_stag", "shadowcat", "frostmane_yeti", "cinder_salamander",
		"voidstalker", "starwyrm", "stormhorn_ram", "tidecrest_serpent", "mossmane_behemoth", "crystalback_basilisk",
		"sunfeather_griffin", "eclipse_dragon"]
const _OLD_TROPHIES := ["lucky_foot", "brush_tail", "boar_tusk", "wolf_fang", "golden_antler", "shadow_claw", "frozen_heart",
		"ember_scale", "void_eye", "star_horn", "thunder_curl", "abyss_pearl", "verdant_mane", "prism_shard", "sun_feather",
		"eclipse_crown"]

## Lumbering (D-105, D-107, D-108): [id, label, logs per plank, rare label, model, bark, leaves].
## The model is a kit tree recoloured from the log picture; leaves of tiers 5 to 10 use that mining
## tier's colour (02-resources). TEST art.
const _TREES := [
	["ash", "Ash", 2, "Ash Sap", "CommonTree_1", "#8a8478", "#5e9a3a"],
	["birch", "Birch", 2, "Birch Sap", "CommonTree_2", "#e4e4e4", "#8cc04a"],
	["oak", "Oak", 3, "Oak Resin", "CommonTree_3", "#84543c", "#3f7d2a"],
	["pine", "Pine", 3, "Pine Resin", "Pine_1", "#543c24", "#2c5a34"],
	["goldleaf", "Goldleaf", 4, "Golden Amber", "CommonTree_4", "#9c6c24", "#ffc23a"],
	["ebony", "Ebony", 4, "Ebony Amber", "TwistedTree_1", "#2a2030", "#4a2f66"],
	["silverbark", "Silverbark", 5, "Silver Amber", "CommonTree_5", "#d8d0f0", "#c8b8f8"],
	["bloodwood", "Bloodwood", 5, "Blood Amber", "TwistedTree_2", "#5a1414", "#c83030"],
	["voidwood", "Voidwood", 5, "Void Amber", "TwistedTree_3", "#24183c", "#6a32c0"],
	["starwood", "Starwood", 5, "Star Amber", "Pine_3", "#1c2c54", "#4a8bea"],
]

## Fishing (D-109, D-111, D-112): [id, label, fish per cooked, logs burnt per cooked (Proposed),
## pearl id, pearl label, colour].
const _FISH := [
	["minnow", "Minnow", 2, 0, "river", "River Pearl", "#b4b4cc"],
	["perch", "Perch", 2, 0, "sand", "Sand Pearl", "#b4b454"],
	["trout", "Trout", 3, 0, "moss", "Moss Pearl", "#b4b484"],
	["catfish", "Catfish", 3, 1, "black", "Black Pearl", "#6c6c54"],
	["goldfin_carp", "Goldfin Carp", 4, 1, "golden", "Golden Pearl", "#e4cc54"],
	["shadow_eel", "Shadow Eel", 4, 1, "shadow", "Shadow Pearl", "#6c3c9c"],
	["frostscale_pike", "Frostscale Pike", 5, 1, "frost", "Frost Pearl", "#cce4fc"],
	["bloodfin_snapper", "Bloodfin Snapper", 5, 2, "blood", "Blood Pearl", "#cc3c3c"],
	["void_angler", "Void Angler", 5, 2, "void", "Void Pearl", "#3c246c"],
	["starfin_koi", "Starfin Koi", 5, 2, "star", "Star Pearl", "#24549c"],
]
const ANY_LOG := "any_log"   # campfire fuel: any kind of log, lowest tier first (Proposed in 02)

# --- tools ---------------------------------------------------------------------

## The metal tools: pickaxes (D-006, D-060), sickles (D-063: same cost as that pickaxe) and axes
## (D-106: half the pickaxe's ingots, rounded up (Proposed), plus its hilt).
## [id, label, skin file, pickaxe ingots, hilt]. Stone has no recipe: every player starts with it.
const _METALS := [
	["stone", "Stone", "stone", {}, ""],
	["bronze", "Bronze", "bronze", {tin_ingot = 5, copper_ingot = 5}, "ash_hilt"],
	["iron", "Iron", "iron", {iron_ingot = 5}, "ash_hilt"],
	["steel", "Steel", "steel", {iron_ingot = 10}, "ash_hilt"],
	["gold", "Gold", "gold", {gold_ingot = 10}, "ash_hilt"],
	["obsidian", "Obsidian", "obsidian", {obsidian_ingot = 10}, "oak_hilt"],
	["titanite", "Titanite", "mithril", {titanite_ingot = 10}, "oak_hilt"],
	["dreadstone", "Dreadstone", "adamantite", {dreadstone_ingot = 10}, "oak_hilt"],
	["void", "Void", "void", {void_ingot = 10}, "void_hilt"],
	["stellarite", "Stellarite", "stellarite", {stellarite_ingot = 10}, "cosmic_hilt"],
]
## Highest ore tier each pickaxe mines: its named ore (D-006) and every ore below (D-011).
const _PICKAXE_REACH := [2, 3, 4, 5, 6, 7, 8, 9, 10, 10]
const GEM_BOOST_TOOL := "stellarite_pickaxe"   # doubles gem chances while held (D-059)
## Tool recipes unlocked by skill level (J00BA, 2026-11-14): the next pickaxe every 5 mining levels and the next
## axe every 5 lumbering levels (bronze at 5, iron at 10 ... stellarite at 45). This replaces the uneven unlock
## levels of resource_gathering.md section 2.1 for these two tools. The same day every skill got a full tree, so
## sickles (foraging), bows (hunting) and rods (fishing) unlock the same way: tier N at level 5 x (N - 1).
## Swords have no level lock.
const RECIPE_SKILL := {"pickaxe": "mining", "sickle": "foraging", "bow": "hunting", "axe": "lumbering", "rod": "fishing"}
const RECIPE_EVERY := 5
const SKILL_TREE_MAX := 100                     # skill trees: a node every 5 levels up to the skill cap

## Where each tool kind's working part is made (D-127): heads and blades at the anvil, rod blanks at the
## sawbench, bow wraps at the tanning rack. Every tool except the sword is then assembled at the workbench.
const TOOL_KINDS := {
	"pickaxe": {label = "Pickaxe", skill = "mining", station = "blacksmith"},
	"sickle": {label = "Sickle", skill = "foraging", station = "blacksmith"},
	"axe": {label = "Axe", skill = "lumbering", station = "blacksmith"},
	"bow": {label = "Bow", skill = "hunting", station = "tanning_rack"},
	"rod": {label = "Rod", skill = "fishing", station = "sawbench"},
	"sword": {label = "Sword", skill = "", station = "blacksmith"},   # held and swung; no gathering skill yet
}

## Hilts (D-058, D-107), made at the blacksmith.
const HILTS := {
	"ash_hilt": {label = "Ash Wood Hilt", cost = {ash_plank = 5}},
	"oak_hilt": {label = "Oak Wood Hilt", cost = {oak_plank = 5}},
	"void_hilt": {label = "Void Hilt", cost = {void_ingot = 2, arcanium = 1}},
	"cosmic_hilt": {label = "Cosmic Hilt", cost = {stellarite_ingot = 2, eclipsium = 1}},
}

## Tools are assembled from three parts (D-125): the working part, paid for by the decided material (a
## tool's `cost`), the hilt or what stands in for it, and a fitting. Parts are bag items (D-126).
## Fittings (TOOL-CRAFTING-ROADMAP table 2.3) come only from tier-1 resources (D-128), each made at the
## station of its material (D-127). Colours are from the material's picture: the icons are TEST art drawn
## in code (ToolArt.part_icon) until the drawings in 6.2 exist.
const FITTINGS := {
	"nettle_cord": {label = "Nettle Cord", cost = {nettle_bundle = 1}, station = "drying_rack", skill = "foraging", colour = "#7a9a3a", shape = "cord"},
	"pig_leather_strip": {label = "Pig Leather Strip", cost = {pig_leather = 1}, station = "tanning_rack", skill = "hunting", colour = "#e8a0a0", shape = "strip"},
	"tin_reel": {label = "Tin Reel", cost = {tin_ingot = 1}, station = "blacksmith", skill = "mining", colour = "#9eaab6", shape = "reel"},
	"copper_reel": {label = "Copper Reel", cost = {copper_ingot = 1}, station = "blacksmith", skill = "mining", colour = "#e08a5a", shape = "reel"},
	"bronze_reel": {label = "Bronze Reel", cost = {tin_ingot = 1, copper_ingot = 1}, station = "blacksmith", skill = "mining", colour = "#c0703c", shape = "reel"},
	"bow_stave": {label = "Bow Stave", cost = {ash_plank = 2}, station = "sawbench", skill = "lumbering", colour = "#8a8478", shape = "stave"},
}
## Each kind's working part: its id is the tool's id plus `suffix` (`bronze_pickaxe_head`, `fox_bow_wrap`;
## ids Proposed, TOOL-CRAFTING-ROADMAP 3.1 to 3.3) and it is made at `station` (D-127).
const PARTS_OF := {
	"pickaxe": {suffix = "head", label = "head", station = "blacksmith", shape = "pickaxe_head"},
	"axe": {suffix = "head", label = "head", station = "blacksmith", shape = "axe_head"},
	"sickle": {suffix = "blade", label = "blade", station = "blacksmith", shape = "sickle_blade"},
	"rod": {suffix = "blank", label = "Blank", station = "sawbench", shape = "rod_blank"},
	"bow": {suffix = "wrap", label = "Wrap", station = "tanning_rack", shape = "bow_wrap"},
}
## Rare-drop boosts multiply and the total is capped (D-133). An inlaid gem or pearl gives x1.25 (D-130, D-134).
const INLAY_BOOST := 1.25
const RARE_BOOST_CAP := 2.5

# --- stations and the camp -----------------------------------------------------

const STATIONS := {
	"furnace": {label = "Furnace", verb = "Use furnace", skill = "mining"},
	"drying_rack": {label = "Drying Rack", verb = "Use drying rack", skill = "foraging"},
	"tanning_rack": {label = "Tanning Rack", verb = "Use tanning rack", skill = "hunting"},
	"sawbench": {label = "Sawbench", verb = "Use sawbench", skill = "lumbering"},
	"campfire": {label = "Campfire", verb = "Cook at campfire", skill = "fishing"},
	"blacksmith": {label = "Blacksmith", verb = "Use anvil", skill = ""},
	"workbench": {label = "Workbench", verb = "Use workbench", skill = ""},   # assembles every tool (D-127)
	"merchant": {label = "Merchant", verb = "Trade with merchant", skill = ""},
	"stable": {label = "Stable", verb = "Open stable", skill = ""},
	"arena": {label = "Battle Board", verb = "Find a battle", skill = ""},
	"dig_site": {label = "Treasure Dig", verb = "Dig for treasure", skill = ""},
}

# --- battles (05-skirmish: Proposed, built as a TEST) -----------------------------

const TYPES := ["Beast", "Fire", "Water", "Nature", "Frost", "Storm", "Shadow", "Light"]
## Each animal's type, by hunting tier 1 to 9 (Proposed: 05 gave the old sixteen theirs, D-151 swapped the animals).
const ANIMAL_TYPES := ["Nature", "Beast", "Storm", "Beast", "Water", "Frost", "Shadow", "Light", "Fire"]
## Attacking type -> [strong against (x2), resisted by (x0.5)] (Proposed in 05).
const TYPE_CHART := {
	"Beast": [[], []], "Fire": [["Nature", "Frost"], ["Water"]], "Water": [["Fire"], ["Nature", "Storm"]],
	"Nature": [["Water"], ["Fire"]], "Frost": [["Storm"], ["Fire"]], "Storm": [["Water"], ["Frost"]],
	"Shadow": [["Light"], ["Shadow"]], "Light": [["Shadow"], ["Light"]],
}
## Four moves per type, learned at levels 1, 10, 20 and 35 (Proposed in 05; the moves are TEST).
## [name, power, effect]: effect "" / "heal" (30% of max health) / "slow" / "weaken" (lower the
## target's Speed or Attack by 20% for the battle).
const MOVE_LEVELS := [1, 10, 20, 35]
const MOVES := {
	"Beast": [["Tackle", 40, ""], ["Bite", 55, ""], ["Pounce", 70, ""], ["Rampage", 90, ""]],
	"Fire": [["Ember", 40, ""], ["Flame Dash", 55, ""], ["Scorch", 50, "weaken"], ["Inferno", 90, ""]],
	"Water": [["Splash", 40, ""], ["Bubble Jet", 55, ""], ["Tide Slam", 70, ""], ["Torrent", 90, ""]],
	"Nature": [["Vine Lash", 40, ""], ["Leaf Storm", 55, ""], ["Regrow", 0, "heal"], ["Thornquake", 90, ""]],
	"Frost": [["Chill", 40, ""], ["Ice Fang", 55, ""], ["Frost Bite", 50, "slow"], ["Blizzard", 90, ""]],
	"Storm": [["Spark", 40, ""], ["Gust", 55, ""], ["Thunderclap", 70, ""], ["Tempest", 90, ""]],
	"Shadow": [["Shade", 40, ""], ["Night Claw", 55, ""], ["Dread", 40, "weaken"], ["Eclipse Beam", 90, ""]],
	"Light": [["Glimmer", 40, ""], ["Radiant Horn", 55, ""], ["Mend", 0, "heal"], ["Sunburst", 90, ""]],
}
const MAX_LEVEL := 50
const PAID_WINS := 10            # PvE wins per energy reset that pay coins (D-092)

# --- prices (D-074 rules, TEST numbers: the base price is not decided) ----------

const BASE_PRICE := 2            # TEST: coins for a tier 1 raw item
const REFILL_PRICE := 600        # TEST: must stay above what 100 energy earns by selling (D-076)
const ROW_PRICE := 100           # TEST: first extra inventory row or stable slot; each costs twice the last (D-077, D-095)
const EXTRA_ROWS_MAX := 4        # TEST cap
const EXTRA_SLOTS_MAX := 4       # TEST cap
const BUY_MARKUP := 2            # the merchant sells an item for 2x what it pays for it (J00BA, 2026-11-15)

# --- built at start-up ------------------------------------------------------------

## skill id -> Array of tier rows: {skill, id, label, tier, raw, made, rare, rare_chance, per,
## fuel, fuel_count, ...look fields}.
var tiers := {}
## item id -> {label, icon (path or ""), tier, skill, kind ("raw" / "made" / "rare" / "hilt" / "part")}.
## Hilts and parts also have {cost, station}; parts have {fitting, colour, shape} and, for working parts, {tool}.
var items := {}
var old_ids := {}               # old id -> this build's id (current_id); D-151
## tool id -> {id, kind, label, tier, reach, cost, hilt, colour fields}; tools_of[kind] is in tier order.
## Crafted tools that are assembled (not swords) also have {part, parts, returns}: see _build_parts.
var tools := {}
var tools_of := {}


func _init() -> void:
	_build_mining()
	_build_foraging()
	_build_hunting()
	_build_lumbering()
	_add_chopped_logs()
	_build_fishing()
	for id in HILTS:   # filed under the skill of their main material, so the merchant can buy them back (D-132)
		var main: String = HILTS[id].cost.keys()[0]
		items[id] = {label = HILTS[id].label, icon = "res://sprites/items/hilt_%s.png" % id, tier = items[main].tier,
				skill = items[main].skill, kind = "hilt", cost = HILTS[id].cost, station = "blacksmith"}
	_build_tools()
	_build_parts()
	for c in CRATES.values():                    # each crate's key is an item (kept in the grid, not sold)
		items[c.key] = {label = c.key_label, icon = c.key_icon, tier = 0, skill = "", kind = "key"}
	for old in old_ids.keys():                   # an id this build still has keeps its meaning (the new Wolf, Frozen Heart)
		if items.has(old) or tools.has(old) or tier_row("hunting", old) != {}:
			old_ids.erase(old)


## Crates (J00BA, 2026-11-21): a chest in the hub that opens with its own key, like a Minecraft server crate. E at the
## chest shows what's inside and the odds (ui/crate_menu.gd); Open spends one key and a CS:GO style reel lands on the
## prize. Drops are TEST: eight items each with weights out of 100. rarity -> [label, colour] in CRATE_RARITY.
## Every crate has 8 drops (J00BA, 2026-11-28), better each tier: Daily Crate < Tier 1 < Tier 2 < Tier 3. The tier
## keys come from the princess's quests (QUESTS); Daily Crate Keys don't. color = the hologram's title.
const CRATES := {
	rare_chest = {label = "Daily Crate", key = "rare_key", key_label = "Daily Crate Key", color = Color("#ffc94a"),
			key_icon = "res://sprites/items/key_rare.png", drops = [
		{id = "tin_ingot", n = 5, weight = 25.0, rarity = "common"},
		{id = "copper_ingot", n = 5, weight = 22.0, rarity = "common"},
		{id = "iron_ingot", n = 5, weight = 18.0, rarity = "common"},
		{id = "coal_ore", n = 10, weight = 12.0, rarity = "uncommon"},
		{id = "gold_ingot", n = 3, weight = 10.0, rarity = "uncommon"},
		{id = "topaz", n = 1, weight = 7.0, rarity = "rare"},
		{id = "ruby", n = 1, weight = 4.0, rarity = "epic"},
		{id = "diamond", n = 1, weight = 2.0, rarity = "legendary"},
	]},
	legendary_chest = {label = "Tier 1 Chest", key = "legendary_key", key_label = "Tier 1 Chest Key", color = Color("#5fd35a"),
			key_icon = "res://sprites/items/key_legendary.png", drops = [
		{id = "iron_ingot", n = 10, weight = 25.0, rarity = "common"},
		{id = "gold_ingot", n = 5, weight = 20.0, rarity = "common"},
		{id = "obsidian_ore", n = 8, weight = 16.0, rarity = "uncommon"},
		{id = "sapphire", n = 2, weight = 13.0, rarity = "uncommon"},
		{id = "emerald", n = 1, weight = 11.0, rarity = "rare"},
		{id = "wolf_fang", n = 1, weight = 8.0, rarity = "rare"},   # the Golden Antler before D-151
		{id = "titanite_ingot", n = 3, weight = 5.0, rarity = "epic"},
		{id = "diamond", n = 1, weight = 2.0, rarity = "legendary"},
	]},
	epic_chest = {label = "Tier 2 Chest", key = "epic_key", key_label = "Tier 2 Chest Key", color = Color("#4b8dff"),
			key_icon = "res://sprites/items/key_epic.png", drops = [
		{id = "gold_ingot", n = 10, weight = 24.0, rarity = "common"},
		{id = "obsidian_ingot", n = 5, weight = 20.0, rarity = "common"},
		{id = "titanite_ingot", n = 5, weight = 16.0, rarity = "uncommon"},
		{id = "emerald", n = 2, weight = 13.0, rarity = "uncommon"},
		{id = "jade", n = 2, weight = 11.0, rarity = "rare"},
		{id = "diamond", n = 1, weight = 8.0, rarity = "rare"},
		{id = "dreadstone_ingot", n = 3, weight = 5.0, rarity = "epic"},
		{id = "painite", n = 1, weight = 3.0, rarity = "legendary"},
	]},
	mythic_chest = {label = "Tier 3 Chest", key = "mythic_key", key_label = "Tier 3 Chest Key", color = Color("#ff5a4a"),
			key_icon = "res://sprites/items/key_mythic.png", drops = [
		{id = "titanite_ingot", n = 10, weight = 24.0, rarity = "common"},
		{id = "dreadstone_ingot", n = 5, weight = 20.0, rarity = "common"},
		{id = "diamond", n = 2, weight = 16.0, rarity = "uncommon"},
		{id = "void_ingot", n = 5, weight = 13.0, rarity = "uncommon"},
		{id = "painite", n = 1, weight = 11.0, rarity = "rare"},
		{id = "stellarite_ingot", n = 3, weight = 8.0, rarity = "rare"},
		{id = "arcanium", n = 1, weight = 5.0, rarity = "epic"},
		{id = "eclipsium", n = 1, weight = 3.0, rarity = "legendary"},
	]},
}
const CRATE_RARITY := {
	common = ["Common", Color("#b0b3b8")], uncommon = ["Uncommon", Color("#5fd35a")], rare = ["Rare", Color("#4b8dff")],
	epic = ["Epic", Color("#b45cff")], legendary = ["Legendary", Color("#ffb52e")],
}


## The princess's quests (J00BA, 2026-11-28): E at the princess by the castle opens ui/quest_menu.gd. Each quest
## asks for items handed in and pays coins or a Tier 1/2/3 Chest Key (never a Daily Crate Key, J00BA 2026-11-28), once per reset (00:00 and 12:00 UTC, like energy).
## TEST quests and numbers until the quest design is written. reward: {coins} or {key, n}.
const QUESTS := [
	{id = "royal_timber", label = "Royal Timber", text = "The castle's hearths are running cold. Bring me ash logs.",
			needs = {ash_log = 10}, reward = {coins = 50}},
	{id = "smiths_ore", label = "Ore for the Smiths", text = "The royal smiths need tin to mend the guards' helmets.",
			needs = {tin_ore = 10}, reward = {key = "legendary_key", n = 1}},
	{id = "royal_supper", label = "A Royal Supper", text = "Fresh fish for tonight's feast, if you please!",
			needs = {minnow = 5}, reward = {coins = 75}},
	{id = "forge_supplies", label = "Forge Supplies", text = "Iron for the castle gates. Heavy work, handsomely paid.",
			needs = {iron_ore = 8}, reward = {key = "legendary_key", n = 1}},
	{id = "garden_bridge", label = "The Garden Bridge", text = "A new bridge for the wizard's garden: oak and copper.",
			needs = {oak_log = 10, copper_ingot = 5}, reward = {key = "epic_key", n = 1}},
	{id = "crown_jewels", label = "Polish the Crown", text = "Gold for the crown and trout for the king's table.",
			needs = {gold_ingot = 5, trout = 5}, reward = {key = "mythic_key", n = 1}},
]


func quest(id: String) -> Dictionary:
	for q in QUESTS:
		if q.id == id:
			return q
	return {}


## The drop's chance, 0..1.
func crate_chance(crate: String, drop: Dictionary) -> float:
	var total := 0.0
	for d in CRATES[crate].drops:
		total += d.weight
	return drop.weight / total


## One weighted pick from the crate's drops.
func crate_roll(crate: String) -> Dictionary:
	var drops: Array = CRATES[crate].drops
	var total := 0.0
	for d in drops:
		total += d.weight
	var r := randf() * total
	for d in drops:
		r -= d.weight
		if r < 0.0:
			return d
	return drops[-1]


## The gem/seed/sap/pearl ladder (D-012, D-025, D-108, D-112): 10% falling 1% per tier.
static func _ladder(tier: int) -> float:
	return 0.11 - tier * 0.01


func _add_tier(skill: String, row: Dictionary) -> void:
	row.skill = skill
	if not tiers.has(skill):
		tiers[skill] = []
	tiers[skill].append(row)


func _item(id: String, label: String, icon: String, tier: int, skill: String, kind: String) -> void:
	items[id] = {label = label, icon = "res://sprites/items/%s.png" % icon, tier = tier, skill = skill, kind = kind}


func _build_mining() -> void:
	for i in _ORES.size():
		var o: Array = _ORES[i]
		var row := {id = o[0], label = o[1], tier = i + 1, raw = o[0] + "_ore", made = o[0] + "_ingot" if o[4] > 0 else "",
				rare = o[3], rare_chance = _ladder(i + 1), per = o[4], fuel = "coal_ore", fuel_count = o[5],
				look = ORE_LOOKS.get(o[0], {})}
		_add_tier("mining", row)
		_item(row.raw, o[1] + " ore", "nugget_" + o[2], i + 1, "mining", "raw")
		if row.made:
			_item(row.made, o[1] + " ingot", "ingot_" + o[2], i + 1, "mining", "made")
		_item(row.rare, GEMS[o[3]], "gemstone_" + o[3], i + 1, "mining", "rare")


func _build_foraging() -> void:
	for i in _PLANTS.size():
		var p: Array = _PLANTS[i]
		var row := {id = p[0], label = p[1], tier = i + 1, raw = p[0], made = p[0] + "_bundle", rare = p[0] + "_seed",
				rare_chance = _ladder(i + 1), per = p[2], fuel = "", fuel_count = 0, model = p[3], stem = p[4], flower = p[5]}
		_add_tier("foraging", row)
		_item(row.raw, p[1], "plant_" + p[0], i + 1, "foraging", "raw")
		_item(row.made, p[1] + " bundle", "bundle_" + p[0], i + 1, "foraging", "made")
		_item(row.rare, p[1] + " seed", "seed_" + p[0], i + 1, "foraging", "rare")


func _build_hunting() -> void:
	for i in _ANIMALS.size():
		var a: Array = _ANIMALS[i]
		var t := i + 1
		var row := {id = a[0], label = a[1], tier = t, raw = a[0] + "_hide", made = a[0] + "_leather", rare = a[3],
				rare_chance = 0.10 - 0.006 * i,                         # D-033's ladder, by tier
				per = a[2], fuel = "", fuel_count = 0, body = a[5], mark = a[6], shape = "quad", hp = a[9],
				tame_with = _PLANTS[i][0] + "_bundle",                  # D-071
				tame_chance = 0.50 - 0.03 * i, type = ANIMAL_TYPES[i]}
		_add_tier("hunting", row)
		_item(row.raw, a[7], "hide_" + a[0], t, "hunting", "raw")
		_item(row.made, a[8], "leather_" + a[0], t, "hunting", "made")
		_item(row.rare, a[4], "trophy_" + a[3], t, "hunting", "rare")
	for i in _OLD_ANIMALS.size():
		var now: Array = _ANIMALS[ceili((i + 1) * 9.0 / 16.0) - 1]
		var was: String = _OLD_ANIMALS[i]
		for suffix in ["_hide", "_leather", "_bow", "_bow_wrap"]:
			if was != now[0]:
				old_ids[was + suffix] = now[0] + suffix
		if _OLD_TROPHIES[i] != now[3]:
			old_ids[_OLD_TROPHIES[i]] = now[3]
		if was != now[0]:
			old_ids[was] = now[0]                                       # a tamed animal in the stable
	old_ids["hare_leather_strip"] = "pig_leather_strip"


## An id from an older build, as this build names it (D-151's hunting swap), or the id itself.
func current_id(id: String) -> String:
	return old_ids.get(id, id)


func _build_lumbering() -> void:
	for i in _TREES.size():
		var w: Array = _TREES[i]
		var row := {id = w[0], label = w[1], tier = i + 1, raw = w[0] + "_log", made = w[0] + "_plank", rare = w[0] + "_sap",
				rare_chance = _ladder(i + 1), per = w[2], fuel = "", fuel_count = 0, model = w[4], bark = w[5], leaves = w[6]}
		_add_tier("lumbering", row)
		_item(row.raw, w[1] + " log", "log_" + w[0], i + 1, "lumbering", "raw")
		_item(row.made, w[1] + " plank", "plank_" + w[0], i + 1, "lumbering", "made")
		_item(row.rare, w[3], "sap_" + w[0], i + 1, "lumbering", "rare")


## The logs of the world's choppable trees (Lumbering.TREES, resource_gathering.md section 5) that the
## lumbering table above has no item for yet (maple, hickory, frostbark...). Their icon is the oak log
## recoloured to the tree's bark (item_icon): TEST art until they have pictures.
func _add_chopped_logs() -> void:
	for t in Lumbering.TREES.values():
		if not items.has(t.log):
			var own := "res://sprites/items/log_%s.png" % t.log.trim_suffix("_log")   # its Blockbench render (2026-11-15)
			if ResourceLoader.exists(own):
				items[t.log] = {label = t.label + " log", icon = own, tier = t.tier, skill = "lumbering", kind = "raw"}
			else:
				items[t.log] = {label = t.label + " log", icon = "res://sprites/items/log_oak.png", tint = t.bark,
						tier = t.tier, skill = "lumbering", kind = "raw"}


func _build_fishing() -> void:
	for i in _FISH.size():
		var f: Array = _FISH[i]
		var row := {id = f[0], label = f[1], tier = i + 1, raw = f[0], made = "cooked_" + f[0], rare = f[4] + "_pearl",
				rare_chance = _ladder(i + 1), per = f[2], fuel = ANY_LOG, fuel_count = f[3], colour = f[6]}
		_add_tier("fishing", row)
		_item(row.raw, f[1], "fish_" + f[0], i + 1, "fishing", "raw")
		_item(row.made, "Cooked " + f[1], "cooked_" + f[0], i + 1, "fishing", "made")
		_item(row.rare, f[5], "pearl_" + f[4], i + 1, "fishing", "rare")


func _build_tools() -> void:
	for kind in TOOL_KINDS:
		tools_of[kind] = []
	var skins: Dictionary = (load("res://models/mining/pickaxe-skins.json") as JSON).data
	for i in _METALS.size():
		var m: Array = _METALS[i]
		var head: Dictionary = skins.get(m[2], {}).get("parts", {}).get("Head", {})
		var handle: Dictionary = skins.get(m[2], {}).get("parts", {}).get("Handle", {})
		var colours := {head = head.get("color", "#888888"), metal = head.get("metalness", 0.0),
				rough = head.get("roughness", 0.8), handle = handle.get("color", "#76644a"), skin = m[2]}
		var half := {}
		for ingot in m[3]:
			half[ingot] = ceili(m[3][ingot] / 2.0)
		_add_tool("pickaxe", m[0], m[1] + " pickaxe", i + 1, _PICKAXE_REACH[i], m[3], m[4], colours)
		_add_tool("sickle", m[0], m[1] + " sickle", i + 1, i + 1, m[3], m[4], colours)
		_add_tool("axe", m[0], m[1] + " axe", i + 1, i + 1, half, m[4], colours)
		_add_tool("sword", m[0], m[1] + " sword", i + 1, i + 1, m[3], m[4], colours)   # Proposed: a pickaxe's cost
	for i in _ANIMALS.size():   # D-069: bow N = 10 leather of tier N-1; names Proposed
		var cost := {} if i == 0 else {_ANIMALS[i - 1][0] + "_leather": 10}
		_add_tool("bow", _ANIMALS[i][0], _ANIMALS[i][1] + " Bow", i + 1, i + 1, cost, "",
				{head = _ANIMALS[i][5], handle = "#6b4a2c", metal = 0.0, rough = 0.8})
	for i in _FISH.size():      # D-110: rod N = 10 planks of tree tier N-1; names Proposed
		var wood: String = "driftwood" if i == 0 else _TREES[i - 1][0]
		var label: String = "Driftwood" if i == 0 else _TREES[i - 1][1]
		var cost := {} if i == 0 else {wood + "_plank": 10}
		_add_tool("rod", wood, label + " Rod", i + 1, i + 1, cost, "",
				{head = "#8a7a62" if i == 0 else _TREES[i - 1][5], handle = "#d8d0c0", metal = 0.0, rough = 0.8})


func _add_tool(kind: String, metal: String, label: String, tier: int, reach: int, cost: Dictionary, hilt: String, colours: Dictionary) -> void:
	var id := metal + "_" + kind
	var t := {id = id, kind = kind, label = label, tier = tier, reach = reach, cost = cost, hilt = hilt}
	t.merge(colours)
	tools[id] = t
	tools_of[kind].append(t)


## The parts each crafted tool is assembled from (D-125) and the bag items they are (D-126). Adds to each
## crafted tool: `part` (its working part, paid for by its decided `cost`), `parts` (what assembly takes: that
## part, the hilt and the fittings) and `returns` (what taking it apart gives back, D-129). Fittings: metal
## tools a Nettle Cord at tiers 2 to 5 and a Pig Leather Strip from 6 (the Hare Leather Strip before D-151); rods a cord and the Tin, Copper or
## Bronze reel; bows a Bow Stave and a cord. Starter tools have no parts (P7). Swords aren't in D-125, so
## they keep their old recipe at the anvil.
func _build_parts() -> void:
	for id in FITTINGS:
		var f: Dictionary = FITTINGS[id]
		items[id] = {label = f.label, icon = "res://sprites/items/part_%s.png" % id, tier = 1, skill = f.skill, kind = "part",
				fitting = true, cost = f.cost, station = f.station, colour = f.colour, shape = f.shape}
	for kind in PARTS_OF:
		var p: Dictionary = PARTS_OF[kind]
		for t in tools_of[kind]:
			if t.cost.is_empty():
				continue
			var part: String = t.id + "_" + p.suffix
			items[part] = {label = t.label + " " + p.label, icon = "res://sprites/items/part_%s.png" % part, tier = t.tier,
					skill = TOOL_KINDS[kind].skill, kind = "part", fitting = false, tool = t.id, cost = t.cost,
					station = p.station, colour = t.head, shape = p.shape}
			t.part = part
			t.parts = {part: 1}
			match kind:
				"rod":
					t.returns = "tin_reel" if t.tier <= 4 else ("copper_reel" if t.tier <= 7 else "bronze_reel")
					t.parts[t.returns] = 1
					t.parts["nettle_cord"] = 1
				"bow":
					t.returns = "bow_stave"
					t.parts["bow_stave"] = 1
					t.parts["nettle_cord"] = 1
				_:
					t.returns = t.hilt
					t.parts[t.hilt] = 1
					t.parts["nettle_cord" if t.tier <= 5 else "pig_leather_strip"] = 1


## True for a tool put together from parts at the workbench (not a starter tool, not a sword).
func is_assembled(t: Dictionary) -> bool:
	return t.has("parts")


## What one of a hilt or part is made from, or {}.
func part_cost(id: String) -> Dictionary:
	return items[id].get("cost", {}) if items.has(id) else {}


# --- lookups ----------------------------------------------------------------------

## "a Bronze pickaxe" / "an Iron pickaxe".
static func a_an(label: String) -> String:
	return ("an " if label.length() > 0 and "AEIOUaeiou".contains(label[0]) else "a ") + label


func item_label(id: String) -> String:
	return items[id].label if items.has(id) else (tools[id].label if tools.has(id) else id)


func item_icon(id: String) -> Texture2D:
	if tools.has(id):
		return tool_icon(id)
	var path: String = items[id].icon if items.has(id) else ""
	if items.has(id) and items[id].kind == "part" and not ResourceLoader.exists(path):   # TEST art until drawn (6.2)
		if not _icon_cache.has(id):
			_icon_cache[id] = ToolArt.part_icon(items[id])
		return _icon_cache[id]
	if path == "" or not ResourceLoader.exists(path):
		return null
	if items[id].has("tint"):                        # a recoloured picture (_add_chopped_logs)
		if not _icon_cache.has(id):
			_icon_cache[id] = _tinted((load(path) as Texture2D).get_image(), Color(items[id].tint))
		return _icon_cache[id]
	return load(path)


## The picture in one colour, keeping its shading (each pixel's brightness) and its outline.
static func _tinted(img: Image, tint: Color) -> Texture2D:
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				var l := clampf(c.get_luminance() * 1.7, 0.0, 1.4)
				img.set_pixel(x, y, Color(minf(tint.r * l, 1.0), minf(tint.g * l, 1.0), minf(tint.b * l, 1.0), c.a))
	return ImageTexture.create_from_image(img)


func tier_row(skill: String, id: String) -> Dictionary:
	for row in tiers[skill]:
		if row.id == id:
			return row
	return {}


func row_by_tier(skill: String, tier: int) -> Dictionary:
	return tiers[skill][tier - 1] if tier >= 1 and tier <= tiers[skill].size() else {}


## The weakest tool of this kind that reaches this tier (D-011, D-024, D-034 and the same rule for
## axes and rods).
func tool_for_tier(kind: String, tier: int) -> Dictionary:
	for t in tools_of[kind]:
		if t.reach >= tier:
			return t
	return {}


## Pickaxes use their drawn sprites. The other tools have no pictures yet, so a small pixel icon
## is drawn in code from the tool's colours: TEST art.
## The skill level a tool's recipe needs (0 = no lock: the starter tools and tools of other kinds).
func recipe_level(t: Dictionary) -> int:
	if not RECIPE_SKILL.has(t.kind):
		return 0
	return (int(t.tier) - 1) * RECIPE_EVERY


## The tool whose recipe this skill unlocks at this level, or {}.
func recipe_at(skill: String, level: int) -> Dictionary:
	for kind in RECIPE_SKILL:
		if RECIPE_SKILL[kind] != skill:
			continue
		for t in tools_of[kind]:
			if level > 0 and recipe_level(t) == level:
				return t
	return {}


## The player's level in a skill, worked out from their XP (the Progress autoload, xp_system.md section 4).
## Headless tests set `_test_levels_read` and then `_test_levels` instead: a skill not in it is -1, which locks
## nothing.
var _test_levels := {}
var _test_levels_read := false

func skill_level(skill: String) -> int:
	if _test_levels_read:
		return int(_test_levels.get(skill, -1))
	return Progress.skill_level(skill)


var _icon_cache := {}

## `gem`: the gem or pearl inlaid in the tool, shown as a pip in the corner of its icon (6.2), or "".
func tool_icon(id: String, gem := "") -> Texture2D:
	if gem != "" and items.has(gem):
		var key := id + "+" + gem
		if not _icon_cache.has(key):
			_icon_cache[key] = _with_pip(tool_icon(id), item_icon(gem))
		return _icon_cache[key]
	var t: Dictionary = tools[id]
	if t.kind == "pickaxe":
		return load("res://sprites/pickaxes/%s_pickaxe.png" % t.skin)
	var path := "res://sprites/items/tool_%s.png" % id   # drawn by sprites/build_tool_icons.py
	if ResourceLoader.exists(path):
		return load(path)
	if not _icon_cache.has(id):
		_icon_cache[id] = ToolArt.icon(t)
	return _icon_cache[id]


## The tool's picture with the gem's picture shrunk into its bottom-right corner.
static func _with_pip(tool_tex: Texture2D, gem_tex: Texture2D) -> Texture2D:
	if tool_tex == null or gem_tex == null:
		return tool_tex
	var src := tool_tex.get_image()
	var gem_src := gem_tex.get_image()
	if src == null or src.is_empty() or gem_src == null or gem_src.is_empty():
		return tool_tex
	var img := src.duplicate() as Image
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var gem := gem_src.duplicate() as Image
	if gem.is_compressed():
		gem.decompress()
	gem.convert(Image.FORMAT_RGBA8)
	var side := maxi(6, img.get_width() * 2 / 5)
	gem.resize(side, side, Image.INTERPOLATE_NEAREST)
	img.blend_rect(gem, Rect2i(0, 0, side, side), Vector2i(img.get_width() - side, img.get_height() - side))
	return ImageTexture.create_from_image(img)


# --- prices (TEST) ------------------------------------------------------------------

## What the merchant charges for one of an item: BUY_MARKUP x what it pays, so nothing can be bought and
## sold back for a profit (J00BA, 2026-11-15). 0 if the merchant doesn't trade it.
## Proposed: the merchant buys hilts and parts back (D-132) but doesn't sell them; whether it should is open.
func buy_price(id: String) -> int:
	if items.has(id) and items[id].kind in ["hilt", "part"]:
		return 0
	return sell_price(id) * BUY_MARKUP


## What the merchant pays for one of an item (D-074 rules, BASE_PRICE is TEST): raw = base x tier;
## rare = 10 x that tier's raw item; made items, hilts and parts = the raw items they took (and fuel) plus
## 25%, counted once however many steps it took (D-132).
func sell_price(id: String) -> int:
	if not items.has(id) or items[id].kind == "key":   # crate keys are kept, not sold
		return 0
	var it: Dictionary = items[id]
	match it.kind:
		"raw":
			return BASE_PRICE * it.tier
		"rare":
			return BASE_PRICE * it.tier * 10
	return roundi(raw_worth(id) * 1.25)


## What the gathered items in one of an item are worth at the merchant, before the 25%: a raw or rare item
## its own price; a made item its raw items and fuel; a hilt or part everything it was made from (D-132).
func raw_worth(id: String) -> int:
	var it: Dictionary = items[id]
	match it.kind:
		"raw", "rare":
			return sell_price(id)
		"made":
			for row in tiers[it.skill]:
				if row.made == id:
					var fuel_price := 0
					if row.fuel_count > 0:
						fuel_price = row.fuel_count * BASE_PRICE * (4 if row.fuel == "coal_ore" else 1)
					return row.per * BASE_PRICE * it.tier + fuel_price
			return BASE_PRICE * it.tier
	var total := 0
	var cost := part_cost(id)
	for k in cost:
		total += cost[k] * raw_worth(k)
	return total
