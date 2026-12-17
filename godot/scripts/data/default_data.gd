class_name DefaultData
extends RefCounted
## Builds the starting set of factions, units, buildings and the Risk-style Europe map (264 BC).
## Port of the Unity DefaultDataGenerator + CampaignSceneGenerator data. Everything is plain data,
## so it can later be saved as .tres resources and edited in the inspector.

const RASTER_PATH := "res://data/map_raster.res"

## Sea crossings (straits and short hops). Land neighbours come from the drawn map.
const SEA_LINKS := [
	["sicilia", "magna_graecia"], ["sicilia", "africa"], ["sardinia", "africa"], ["sardinia", "italia"],
	["britannia", "comata"], ["hispania", "numidia"], ["graecia", "asia"], ["thracia", "asia"],
	["aegyptus", "syria"],
]

## Discipline (0-100) per unit id: drilled professionals keep their ranks, tribal warbands and levies are unruly.
## Units not listed get a value from their class (see _class_discipline).
const DISCIPLINE := {
	"Rome_Velites": 45, "Rome_Hastati": 70, "Rome_Principes": 80, "Rome_Triarii": 85, "Rome_Equites": 55,
	"Carthage_BalearicSlingers": 45, "Carthage_IberianInfantry": 40, "Carthage_LibyanSpearmen": 65,
	"Carthage_SacredBand": 85, "Carthage_NumidianCavalry": 35,
	"Gauls_Skirmishers": 35, "Gauls_Warband": 20, "Gauls_SpearWarriors": 30, "Gauls_ChosenSwordsmen": 55,
	"Gauls_NobleCavalry": 40,
	"Macedonia_Peltasts": 45, "Macedonia_Thureophoroi": 55, "Macedonia_Phalangites": 80, "Macedonia_Hypaspists": 85,
	"Macedonia_Companions": 75,
	"Seleucid_SyrianArchers": 40, "Seleucid_Thureophoroi": 50, "Seleucid_Phalanx": 75, "Seleucid_Argyraspides": 85,
	"Seleucid_Cataphracts": 80,
	"Egypt_NubianArchers": 45, "Egypt_EgyptianInfantry": 30, "Egypt_Phalanx": 70, "Egypt_RoyalGuard": 80,
	"Egypt_Cavalry": 55,
}


static func create(with_links := true) -> GameDatabase:
	var db := GameDatabase.new()

	# ---------- Buildings ----------
	var farm := _building(db, "farm", "Ferma", "Cultivă grâne pentru a hrăni armatele.", 400, 2, 0, 4, 0, null)
	_building(db, "granary", "Grânar", "Depozite mari de grâne.", 800, 3, 0, 6, 0, farm)
	var market := _building(db, "market", "Piață", "Negustorii aduc aur în provincie.", 500, 2, 150, 0, 0, null)
	_building(db, "forum", "Forum", "Centrul comerțului și al politicii.", 1200, 4, 350, 0, 0, market)
	var barracks := _building(db, "barracks", "Barăci", "Antrenează infanterie grea și lăncieri.", 600, 2, 0, 0, 1, null)
	var stables := _building(db, "stables", "Grajduri", "Cresc cai pentru cavalerie.", 800, 3, 0, 0, 1, null)

	# ---------- Units ----------

	# Rome
	var velites := _unit(db, "Rome_Velites", "Velites", UnitDef.UnitClass.MISSILE, 250, 60, 80, 8, 6, 3, 45, 3.2, 18.0, null, "Tineri hărțuitori cu sulițe de aruncat.")
	var hastati := _unit(db, "Rome_Hastati", "Hastati", UnitDef.UnitClass.LIGHT_INFANTRY, 400, 90, 120, 10, 10, 9, 60, 2.4, 0.0, null, "Prima linie a legiunii.")
	var principes := _unit(db, "Rome_Principes", "Principes", UnitDef.UnitClass.HEAVY_INFANTRY, 600, 130, 120, 12, 13, 12, 70, 2.2, 0.0, barracks, "Veterani bine echipați, a doua linie.")
	var triarii := _unit(db, "Rome_Triarii", "Triarii", UnitDef.UnitClass.SPEARMEN, 650, 140, 100, 12, 11, 15, 85, 2.0, 0.0, barracks, "Veteranii cu lănci, ultima linie a legiunii.")
	var equites := _unit(db, "Rome_Equites", "Equites", UnitDef.UnitClass.CAVALRY, 700, 160, 60, 14, 12, 9, 65, 5.0, 0.0, stables, "Cavalerie romană de nobili.")

	# Carthage
	var slingers := _unit(db, "Carthage_BalearicSlingers", "Prăștieri baleari", UnitDef.UnitClass.MISSILE, 300, 70, 80, 8, 7, 3, 50, 3.0, 22.0, null, "Cei mai buni prăștieri ai lumii antice.")
	var iberians := _unit(db, "Carthage_IberianInfantry", "Infanterie iberică", UnitDef.UnitClass.LIGHT_INFANTRY, 380, 85, 120, 10, 11, 8, 60, 2.6, 0.0, null, "Mercenari iberici cu falcata.")
	var libyans := _unit(db, "Carthage_LibyanSpearmen", "Lăncieri libieni", UnitDef.UnitClass.SPEARMEN, 500, 110, 120, 11, 9, 13, 70, 2.1, 0.0, barracks, "Coloana vertebrală a armatei cartagineze.")
	var sacred := _unit(db, "Carthage_SacredBand", "Batalionul Sacru", UnitDef.UnitClass.HEAVY_INFANTRY, 800, 180, 100, 14, 14, 14, 90, 2.1, 0.0, barracks, "Elita cetățenilor Cartaginei.")
	var numidians := _unit(db, "Carthage_NumidianCavalry", "Cavalerie numidă", UnitDef.UnitClass.CAVALRY, 550, 120, 70, 10, 9, 6, 55, 6.0, 0.0, stables, "Călăreți ușori, foarte rapizi.")

	# Gauls
	var g_skirm := _unit(db, "Gauls_Skirmishers", "Hărțuitori gali", UnitDef.UnitClass.MISSILE, 220, 50, 90, 8, 6, 2, 40, 3.2, 16.0, null, "Tineri cu sulițe ușoare.")
	var warband := _unit(db, "Gauls_Warband", "Ceată de războinici", UnitDef.UnitClass.LIGHT_INFANTRY, 300, 60, 160, 9, 12, 5, 55, 2.8, 0.0, null, "Mulți, feroce, dar indisciplinați.")
	var g_spears := _unit(db, "Gauls_SpearWarriors", "Lăncieri gali", UnitDef.UnitClass.SPEARMEN, 380, 80, 140, 10, 9, 10, 60, 2.3, 0.0, barracks, "Războinici cu lănci și scuturi mari.")
	var chosen := _unit(db, "Gauls_ChosenSwordsmen", "Spadasini aleși", UnitDef.UnitClass.HEAVY_INFANTRY, 700, 150, 100, 13, 15, 11, 80, 2.4, 0.0, barracks, "Elita nobilimii galice.")
	var g_nobles := _unit(db, "Gauls_NobleCavalry", "Cavalerie nobilă", UnitDef.UnitClass.CAVALRY, 750, 170, 60, 14, 14, 10, 70, 4.8, 0.0, stables, "Nobili gali călare, șoc devastator.")

	# Macedonia
	var peltasts := _unit(db, "Macedonia_Peltasts", "Peltaști", UnitDef.UnitClass.MISSILE, 260, 60, 80, 8, 7, 4, 50, 3.2, 18.0, null, "Hărțuitori traci cu sulițe și scut ușor.")
	var m_thureo := _unit(db, "Macedonia_Thureophoroi", "Tureofori", UnitDef.UnitClass.LIGHT_INFANTRY, 400, 90, 120, 10, 10, 10, 60, 2.5, 0.0, null, "Infanterie versatilă cu scut oval.")
	var phalangites := _unit(db, "Macedonia_Phalangites", "Falangiți", UnitDef.UnitClass.SPEARMEN, 550, 110, 160, 10, 8, 16, 70, 1.8, 0.0, barracks, "Zidul de sarise al Macedoniei.")
	var hypaspists := _unit(db, "Macedonia_Hypaspists", "Hipaspiști", UnitDef.UnitClass.HEAVY_INFANTRY, 750, 160, 100, 13, 13, 13, 85, 2.3, 0.0, barracks, "Garda de elită a regelui.")
	var companions := _unit(db, "Macedonia_Companions", "Cavaleria companionilor", UnitDef.UnitClass.CAVALRY, 850, 190, 60, 15, 15, 11, 85, 5.0, 0.0, stables, "Hetairoi: cavaleria de șoc a lui Alexandru.")

	# Seleucids
	var s_archers := _unit(db, "Seleucid_SyrianArchers", "Arcași sirieni", UnitDef.UnitClass.MISSILE, 280, 65, 80, 8, 6, 3, 45, 3.0, 24.0, null, "Arcași cu bătaie lungă.")
	var s_thureo := _unit(db, "Seleucid_Thureophoroi", "Tureofori sirieni", UnitDef.UnitClass.LIGHT_INFANTRY, 380, 85, 120, 10, 10, 9, 55, 2.5, 0.0, null, "Infanterie de linie din coloniile grecești.")
	var s_phalanx := _unit(db, "Seleucid_Phalanx", "Falanga seleucidă", UnitDef.UnitClass.SPEARMEN, 520, 105, 160, 10, 8, 15, 65, 1.8, 0.0, barracks, "Falangă după modelul macedonean.")
	var argyraspides := _unit(db, "Seleucid_Argyraspides", "Argiraspizi", UnitDef.UnitClass.HEAVY_INFANTRY, 800, 175, 100, 14, 14, 15, 90, 2.1, 0.0, barracks, "„Scuturile de argint”, veterani de elită.")
	var cataphracts := _unit(db, "Seleucid_Cataphracts", "Catafracți", UnitDef.UnitClass.CAVALRY, 950, 210, 50, 18, 14, 16, 80, 3.8, 0.0, stables, "Călăreți acoperiți în zale, cu cai protejați.")

	# Egypt
	var e_archers := _unit(db, "Egypt_NubianArchers", "Arcași nubieni", UnitDef.UnitClass.MISSILE, 260, 60, 80, 8, 7, 3, 45, 3.1, 24.0, null, "Arcași renumiți din sud.")
	var e_infantry := _unit(db, "Egypt_EgyptianInfantry", "Infanterie egipteană", UnitDef.UnitClass.LIGHT_INFANTRY, 320, 70, 140, 9, 9, 8, 50, 2.5, 0.0, null, "Infanterie localnică, ieftină și numeroasă.")
	var e_phalanx := _unit(db, "Egypt_Phalanx", "Falanga ptolemeică", UnitDef.UnitClass.SPEARMEN, 520, 105, 160, 10, 8, 15, 65, 1.8, 0.0, barracks, "Coloniști greci înarmați cu sarise.")
	var agema := _unit(db, "Egypt_RoyalGuard", "Gărzile regale", UnitDef.UnitClass.HEAVY_INFANTRY, 780, 170, 100, 14, 14, 14, 85, 2.2, 0.0, barracks, "Agema, garda Ptolemeilor.")
	var e_cavalry := _unit(db, "Egypt_Cavalry", "Cavaleria ptolemeică", UnitDef.UnitClass.CAVALRY, 650, 150, 60, 13, 12, 9, 65, 5.0, 0.0, stables, "Cavalerie greco-egipteană.")

	# ---------- Factions ----------
	var rome := _faction(db, "rome", "Roma", "Republica disciplinată a legiunilor.", Color(0.75, 0.12, 0.12), 2000,
		[velites, hastati, principes, triarii, equites],
		[hastati, hastati, velites, principes],
		["Appius Claudius Caudex", "Manius Valerius Maximus", "Gaius Duilius", "Lucius Cornelius Scipio", "Marcus Atilius Regulus", "Aulus Atilius Calatinus"])
	var carthage := _faction(db, "carthage", "Cartagina", "Imperiu comercial bogat, armate de mercenari.", Color(0.55, 0.25, 0.65), 2500,
		[slingers, iberians, libyans, sacred, numidians],
		[iberians, libyans, slingers, numidians],
		["Hanno cel Mare", "Hamilcar Barca", "Hasdrubal", "Bomilcar", "Himilco", "Carthalo"])
	var gauls := _faction(db, "gauls", "Galii", "Triburi numeroase și feroce.", Color(0.2, 0.55, 0.25), 1500,
		[g_skirm, warband, g_spears, chosen, g_nobles],
		[warband, warband, warband, g_skirm],
		["Aneroestes", "Concolitanus", "Britomartus", "Viridomarus", "Ducarius", "Cingetorix"])
	var macedonia := _faction(db, "macedonia", "Macedonia", "Regatul lui Alexandru, stăpânul Greciei.", Color(0.2, 0.35, 0.78), 2000,
		[peltasts, m_thureo, phalangites, hypaspists, companions],
		[phalangites, phalangites, peltasts, companions],
		["Antigonos Gonatas", "Demetrios", "Krateros", "Alexandros", "Philippos", "Antigonos Doson"])
	var seleucids := _faction(db, "seleucids", "Imperiul Seleucid", "Moștenitorii lui Alexandru în Asia.", Color(0.9, 0.55, 0.12), 2500,
		[s_archers, s_thureo, s_phalanx, argyraspides, cataphracts],
		[s_phalanx, s_thureo, s_archers, cataphracts],
		["Antiochos", "Seleukos", "Achaios", "Molon", "Xenoitas", "Hermeias"])
	var egypt := _faction(db, "egypt", "Egiptul Ptolemeic", "Regatul bogat al Nilului.", Color(0.15, 0.62, 0.62), 2500,
		[e_archers, e_infantry, e_phalanx, agema, e_cavalry],
		[e_infantry, e_phalanx, e_archers, e_cavalry],
		["Ptolemaios Philadelphos", "Sostratos", "Patroklos", "Kallikrates", "Agathokles", "Sosibios"])

	# ---------- Map: Europe in 20 large regions, 264 BC (start of the First Punic War) ----------
	# id, region, city, capital, city lon/lat, centre lon/lat, owner, gold, food, buildings
	_province(db, "italia", "Italia", "Roma", true, Vector2(12.5, 41.9), Vector2(12.3, 42.8), rome, 320, 4, [market, farm, barracks])
	_province(db, "magna_graecia", "Magna Graecia", "Tarentum", false, Vector2(17.2, 40.5), Vector2(16.2, 40.0), rome, 220, 4, [farm])
	_province(db, "cisalpina", "Gallia Cisalpina", "Mediolanum", true, Vector2(9.2, 45.5), Vector2(9.8, 45.4), gauls, 180, 5, [farm, barracks])
	_province(db, "comata", "Gallia Comata", "Alesia", false, Vector2(4.5, 47.5), Vector2(2.0, 47.3), gauls, 150, 5, [farm])
	_province(db, "narbonensis", "Gallia Narbonensis", "Massalia", false, Vector2(5.4, 43.3), Vector2(3.6, 44.2), null, 220, 3, [market])
	_province(db, "britannia", "Britannia", "Camulodunum", false, Vector2(0.9, 51.9), Vector2(-1.8, 52.6), null, 100, 4, [])
	_province(db, "germania", "Germania", "Mattium", false, Vector2(9.3, 51.2), Vector2(11.0, 51.8), null, 100, 4, [])
	_province(db, "hispania", "Hispania", "Gades", false, Vector2(-6.3, 36.5), Vector2(-4.0, 40.0), carthage, 220, 4, [farm])
	_province(db, "africa", "Africa", "Carthago", true, Vector2(10.3, 36.9), Vector2(9.3, 34.3), carthage, 420, 4, [market, farm, barracks])
	_province(db, "numidia", "Numidia", "Siga", false, Vector2(-1.1, 35.1), Vector2(0.5, 33.8), null, 150, 3, [])
	_province(db, "sicilia", "Sicilia", "Lilybaeum", false, Vector2(12.5, 37.8), Vector2(14.1, 37.5), carthage, 260, 4, [market])
	_province(db, "sardinia", "Sardinia et Corsica", "Caralis", false, Vector2(9.1, 39.2), Vector2(9.0, 40.5), carthage, 120, 3, [])
	_province(db, "illyria", "Illyria", "Scodra", false, Vector2(19.5, 42.1), Vector2(18.0, 43.3), null, 120, 3, [])
	_province(db, "macedonia", "Macedonia", "Pella", true, Vector2(22.5, 40.8), Vector2(21.8, 41.2), macedonia, 260, 4, [market, farm, barracks])
	_province(db, "graecia", "Graecia", "Athenae", false, Vector2(23.7, 38.0), Vector2(22.2, 38.3), macedonia, 300, 3, [market])
	_province(db, "thracia", "Thracia", "Seuthopolis", false, Vector2(25.3, 42.6), Vector2(26.3, 42.2), null, 130, 3, [])
	_province(db, "dacia", "Dacia", "Sarmizegetusa", false, Vector2(23.3, 45.6), Vector2(25.0, 46.2), null, 140, 4, [])
	_province(db, "asia", "Asia Minor", "Sardes", false, Vector2(28.0, 38.5), Vector2(31.5, 39.0), seleucids, 300, 4, [farm, market])
	_province(db, "syria", "Syria", "Antiochia", true, Vector2(36.2, 36.2), Vector2(37.5, 34.2), seleucids, 380, 4, [market, farm, barracks])
	_province(db, "aegyptus", "Aegyptus", "Alexandria", true, Vector2(29.9, 31.2), Vector2(30.5, 29.8), egypt, 450, 7, [market, farm, barracks])

	if with_links:
		link_neighbors(db, load_raster())
	return db


## Land neighbours from the pre-computed map raster, plus the hand-listed sea crossings.
static func link_neighbors(db: GameDatabase, raster: MapRasterData) -> void:
	if raster == null:
		push_warning("[Imperium] Map raster missing (%s). Run tools/build_map.gd; only sea links are set." % RASTER_PATH)
	else:
		for pair in raster.adjacency:
			_link(db.provinces[pair.x], db.provinces[pair.y])
	for pair in SEA_LINKS:
		_link(db.find_province(pair[0]), db.find_province(pair[1]))


static func load_raster() -> MapRasterData:
	if not ResourceLoader.exists(RASTER_PATH):
		return null
	return load(RASTER_PATH) as MapRasterData


static func _link(a: ProvinceDef, b: ProvinceDef) -> void:
	if a == null or b == null or a == b:
		return
	if not a.neighbors.has(b.id):
		a.neighbors.append(b.id)
	if not b.neighbors.has(a.id):
		b.neighbors.append(a.id)


# ------------------------------------------------------------------ builders

static func _building(db: GameDatabase, id: String, name: String, desc: String, cost: int, turns: int,
		gold: int, food: int, slots: int, requires: BuildingDef) -> BuildingDef:
	var b := BuildingDef.new()
	b.id = id
	b.display_name = name
	b.description = desc
	b.cost = cost
	b.build_turns = turns
	b.gold_per_turn = gold
	b.food_per_turn = food
	b.recruit_slots = slots
	b.requires = requires
	db.buildings.append(b)
	return b


static func _class_discipline(cls: UnitDef.UnitClass) -> int:
	match cls:
		UnitDef.UnitClass.HEAVY_INFANTRY: return 70
		UnitDef.UnitClass.SPEARMEN: return 60
		UnitDef.UnitClass.MISSILE: return 45
	return 50


static func _unit(db: GameDatabase, id: String, name: String, cls: UnitDef.UnitClass, cost: int, upkeep: int,
		men: int, hp: int, attack: int, defense: int, morale: int, speed: float, missile_range: float,
		requires: BuildingDef, desc: String) -> UnitDef:
	var u := UnitDef.new()
	u.id = id
	u.display_name = name
	u.description = desc
	u.unit_class = cls
	u.recruit_cost = cost
	u.upkeep_per_turn = upkeep
	u.men = men
	u.health_per_man = hp
	u.attack = attack
	u.defense = defense
	u.morale = morale
	u.discipline = int(DISCIPLINE.get(id, _class_discipline(cls)))
	u.speed = speed
	u.missile_range = missile_range
	u.required_building = requires
	u.color = _class_color(cls)
	u.bonuses = _class_bonuses(cls)
	db.units.append(u)
	return u


static func _faction(db: GameDatabase, id: String, name: String, desc: String, color: Color, gold: int,
		roster: Array, start_army: Array, generals: Array) -> FactionDef:
	var f := FactionDef.new()
	f.id = id
	f.display_name = name
	f.description = desc
	f.color = color
	f.starting_gold = gold
	f.roster.assign(roster)
	f.starting_army.assign(start_army)
	f.general_names = PackedStringArray(generals)
	db.factions.append(f)
	return f


static func _province(db: GameDatabase, id: String, name: String, settlement: String, capital: bool,
		city: Vector2, centre: Vector2, owner: FactionDef, gold: int, food: int, buildings: Array) -> void:
	var p := ProvinceDef.new()
	p.id = id
	p.display_name = name
	p.settlement_name = settlement
	p.is_capital = capital
	p.map_position = city
	p.region_center = centre
	p.start_owner = owner
	p.base_gold = gold
	p.base_food = food
	p.starting_buildings.assign(buildings)
	db.provinces.append(p)


## The rock-paper-scissors core: spears beat cavalry, cavalry beats missile & light infantry, etc.
static func _class_bonuses(cls: UnitDef.UnitClass) -> Dictionary:
	match cls:
		UnitDef.UnitClass.SPEARMEN:
			return {UnitDef.UnitClass.CAVALRY: 8}
		UnitDef.UnitClass.CAVALRY:
			return {UnitDef.UnitClass.MISSILE: 6, UnitDef.UnitClass.LIGHT_INFANTRY: 3}
		UnitDef.UnitClass.HEAVY_INFANTRY:
			return {UnitDef.UnitClass.SPEARMEN: 4, UnitDef.UnitClass.LIGHT_INFANTRY: 2}
		UnitDef.UnitClass.MISSILE:
			return {UnitDef.UnitClass.LIGHT_INFANTRY: 2}
	return {}


static func _class_color(cls: UnitDef.UnitClass) -> Color:
	match cls:
		UnitDef.UnitClass.LIGHT_INFANTRY: return Color(0.85, 0.75, 0.55)
		UnitDef.UnitClass.HEAVY_INFANTRY: return Color(0.6, 0.6, 0.65)
		UnitDef.UnitClass.SPEARMEN: return Color(0.45, 0.55, 0.8)
		UnitDef.UnitClass.MISSILE: return Color(0.55, 0.8, 0.45)
		UnitDef.UnitClass.CAVALRY: return Color(0.8, 0.5, 0.3)
	return Color.WHITE
