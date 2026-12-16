extends RefCounted
## ad_posters.gd – ECHTE BILDER in der Werbung der Stadt. Zwei Sorten, beide aus assets/ads:
##
##   POSTERS      – ganze Plakate (Hintergrund gehört dazu). Sie hängen als Standbild auf den großen
##                  Fassaden-Videowänden (advertising_builder._mega_screen) und auf Dachtafeln.
##                  Material: material_library.poster() mit shaders/ad_poster.gdshader.
##   HOLO_FIGURES – freigestellte Figuren auf WEISSEM Grund. Der Hintergrund wird im Shader weggeschnitten
##                  (shaders/holo_figure.gdshader), übrig bleibt eine leuchtende Werbefigur, die im
##                  Vergnügungsviertel vor den Clubs steht (advertising_builder.holo_figure).
##
## Fehlt eine Datei, liefert material_library null und der Aufrufer baut wie bisher Holo-Grafik oder Video –
## deshalb darf hier ein Eintrag stehen, dessen Bild noch nicht da ist.
##
## "aspect" ist BREITE / HÖHE des Bildes (1024 x 1536 -> 0,667). Die Werbefläche bekommt genau dieses
## Verhältnis, sonst beschneidet der Shader (ad_poster.gdshader, "cover").
## Querformat (aspect > 1) geht auch: Es braucht eine breite Turmfront (Config.POSTER_MIN_WIDTH).
## "districts"  – Viertel aus districts.gd, in denen das Bild hängt; leer = überall.
## "near_types" – Bautypen (building_types.gd), in deren Nähe (Config.POSTER_NEAR_RADIUS) es hängt; leer = egal.
## Ein Bild mit "districts" oder "near_types" ist dort ZU HAUSE: Riesenwände dort tragen öfter ein Plakat
## (Config.AD_POSTER_HOME_CHANCE) und meist dieses (AD_POSTER_HOME_SHARE) – siehe candidates().
## "max_height" – höchstens so hoch (m) auf einer Riesenwand (kleine Vorlagen würden sonst matschig).
## Optional je Bild: "mid_lift", "saturation", "black_level" (Standard im Shader: 0,75 / 1,3 / 0,02). Die
## LED-Kurve ist für dunkle Motive gebaut; helle Werbemotive mit viel Neonschrift brennen damit aus und
## laufen mit 1,4 / Lift 1,0 (nachgerechnet mit dem Kettennachbau, Scratch colorchain/sim_poster.py).
## Freigestellte Figuren auf weißem Grund werden VOR dem Einbau auf einen dunklen Neon-Grund gesetzt
## (tools/make_keyed_poster.py) – weißer Grund würde auf der LED-Wand als ganze Fläche ausbrennen.

const POSTERS := [
	{
		"key": "cyber_geisha",
		"image": "res://assets/ads/poster_cyber_geisha.webp",
		"aspect": 1024.0 / 1536.0,
		"brightness": 2.0,          # LED-Wand, zusammen mit mid_lift/saturation im Shader (ad_poster.gdshader)
		"crop_bias": 0.35,          # Hochformat: oberer Teil (Gesicht) bleibt beim Beschneiden stehen
		"districts": [],            # überall in der Stadt
	},
	{
		# Geisha mit Fächer, freigestellt, vor Synthwave-Sonne – Wunsch: "ins Rotlichtviertel auf ne riesen leinwand"
		"key": "geisha_fan",
		"image": "res://assets/ads/poster_geisha_fan.webp",
		"aspect": 1024.0 / 1536.0,
		"brightness": 1.7,
		"mid_lift": 0.85,           # 0,75 machte Schulter und Gesicht fast weiß
		"crop_bias": 0.3,
		"districts": ["vergnuegen"],   # PLEASURE DISTRICT = das Rotlichtviertel
	},
	{
		# Lächelnde Geisha (Porträt), freigestellt – "als riesenposter in der stadt"
		"key": "geisha_smile",
		"image": "res://assets/ads/poster_geisha_smile.webp",
		"aspect": 843.0 / 1264.0,
		"brightness": 1.5,
		"mid_lift": 0.95,           # großes helles Gesicht: kaum Lift, sonst eine weiße Fläche
		"saturation": 1.2,
		"crop_bias": 0.2,
		"districts": [],
	},
	{
		# Energydrink-Werbung, Querformat – "irgendwo im stadtkern"
		"key": "neon_pulse",
		"image": "res://assets/ads/poster_neon_pulse.webp",
		"aspect": 1376.0 / 768.0,
		"brightness": 1.4,
		"mid_lift": 1.0,
		"saturation": 1.15,
		"crop_bias": 0.5,
		"districts": ["zentrum"],   # DOWNTOWN
	},
	{
		# Gen-Energydrink, Querformat – "in labor nähe": bei den Kliniken und Ripperdocs, deren Etagen Labore sind
		"key": "gene_pulse",
		"image": "res://assets/ads/poster_gene_pulse.webp",
		"aspect": 1376.0 / 768.0,
		"brightness": 1.4,
		"mid_lift": 1.0,
		"saturation": 1.15,
		"crop_bias": 0.5,
		"districts": [],
		"near_types": ["klinik", "ripperdoc"],
	},
	{
		# Cyberarm-Hersteller, schmales Hochformat – "als allgemeine werbung irgendwo in der stadt"
		"key": "chromekinetics",
		"image": "res://assets/ads/poster_chromekinetics.webp",
		"aspect": 768.0 / 1376.0,
		"brightness": 1.4,
		"mid_lift": 1.0,
		"saturation": 1.15,
		"crop_bias": 0.3,
		"districts": [],
	},
	{
		# Nutri-Fuel Systems (Riegel) – aus dem Plakatbogen des Nutzers (tools/cut_poster_sheet.py)
		"key": "nutri_fuel",
		"image": "res://assets/ads/poster_nutri_fuel.webp",
		"aspect": 268.0 / 374.0,
		"brightness": 1.1,
		"mid_lift": 1.0,
		"saturation": 1.1,
		"crop_bias": 0.3,
		"max_height": 8.0,          # Vorlage nur ~270 x 380 px: höchstens Fassaden-Bildschirm-Größe
		"districts": [],
	},
	{
		# Upgrade Systems (Riegel, Variante) – aus dem Plakatbogen des Nutzers (tools/cut_poster_sheet.py)
		"key": "upgrade_systems",
		"image": "res://assets/ads/poster_upgrade_systems.webp",
		"aspect": 267.0 / 310.0,
		"brightness": 1.1,
		"mid_lift": 1.0,
		"saturation": 1.1,
		"crop_bias": 0.3,
		"max_height": 8.0,          # Vorlage nur ~270 x 380 px: höchstens Fassaden-Bildschirm-Größe
		"districts": [],
	},
	{
		# Cosmos Line (Orbital-Shuttle) – aus dem Plakatbogen des Nutzers (tools/cut_poster_sheet.py)
		"key": "cosmos_line",
		"image": "res://assets/ads/poster_cosmos_line.webp",
		"aspect": 260.0 / 327.0,
		"brightness": 1.1,
		"mid_lift": 1.0,
		"saturation": 1.1,
		"crop_bias": 0.3,
		"max_height": 8.0,          # Vorlage nur ~270 x 380 px: höchstens Fassaden-Bildschirm-Größe
		"districts": [],
	},
	{
		# Global Datanet (Überwachungs-Auge, weißer Grund) – aus dem Plakatbogen des Nutzers (tools/cut_poster_sheet.py)
		"key": "global_datanet",
		"image": "res://assets/ads/poster_global_datanet.webp",
		"aspect": 266.0 / 387.0,
		# Als Himmels-Hologramm gedämpft: additiv wäre der weiße Grund eine grelle Fläche (umgekehrt – Linien hell –
		# wurde es eine orange Platte, weil das Motiv überwiegend schwarz ist)
		"sky_brightness": 0.55,
		"brightness": 1.1,
		"mid_lift": 1.0,
		"saturation": 1.1,
		"crop_bias": 0.3,
		"max_height": 8.0,          # Vorlage nur ~270 x 380 px: höchstens Fassaden-Bildschirm-Größe
		"districts": [],
	},
	{
		# Neuro-Core Enhancement – aus dem Plakatbogen des Nutzers (tools/cut_poster_sheet.py)
		"key": "neuro_core",
		"image": "res://assets/ads/poster_neuro_core.webp",
		"aspect": 264.0 / 325.0,
		"brightness": 1.1,
		"mid_lift": 1.0,
		"saturation": 1.1,
		"crop_bias": 0.3,
		"max_height": 8.0,          # Vorlage nur ~270 x 380 px: höchstens Fassaden-Bildschirm-Größe
		"districts": [],
	},
	{
		# Synapse Dynamics (Cyber-Skelett) – aus dem Plakatbogen des Nutzers (tools/cut_poster_sheet.py)
		"key": "synapse_dynamics",
		"image": "res://assets/ads/poster_synapse_dynamics.webp",
		"aspect": 266.0 / 387.0,
		"brightness": 1.3,
		"mid_lift": 1.0,
		"saturation": 1.15,
		"crop_bias": 0.3,
		"max_height": 8.0,          # Vorlage nur ~270 x 380 px: höchstens Fassaden-Bildschirm-Größe
		"districts": [],
	},
	{
		# Aegis Executive Security – aus dem Plakatbogen des Nutzers (tools/cut_poster_sheet.py)
		"key": "aegis",
		"image": "res://assets/ads/poster_aegis.webp",
		"aspect": 267.0 / 379.0,
		"brightness": 1.3,
		"mid_lift": 1.0,
		"saturation": 1.15,
		"crop_bias": 0.3,
		"max_height": 8.0,          # Vorlage nur ~270 x 380 px: höchstens Fassaden-Bildschirm-Größe
		"districts": [],
	},
	{
		# Neo-Kola, Querformat
		"key": "neo_kola",
		"image": "res://assets/ads/poster_neo_kola.webp",
		"aspect": 1408.0 / 768.0,
		"brightness": 1.3,
		"mid_lift": 1.0,
		"saturation": 1.15,
		"crop_bias": 0.5,
		"districts": [],
	},
	{
		# Neo-Kola, Dose in der Chromhand ("Sharpen your edge"), Hochformat
		"key": "neo_kola_can",
		"image": "res://assets/ads/poster_neo_kola_can.webp",
		"aspect": 768.0 / 1376.0,
		"brightness": 1.4,
		"mid_lift": 1.0,
		"saturation": 1.15,
		"crop_bias": 0.3,
		"districts": [],
	},
]

## Freigestellte Figuren (weißer Grund) – siehe holo_figure.gdshader.
const HOLO_FIGURES := [
	{
		"key": "geisha",
		"image": "res://assets/ads/holo_geisha.webp",
		"aspect": 1024.0 / 1536.0,
		"tint": Color(1.0, 0.25, 0.55),
		"tint_strength": 0.4,
		"intensity": 1.6,
		"keyed": true,              # Bild hat einen Alpha-Kanal (tools/make_holo_figure.py): Weiß-Key im Shader aus
		"districts": ["vergnuegen"],
	},
]


## Index eines Plakats nach seinem Schlüssel, -1 wenn es ihn nicht gibt.
static func index_of(key: String) -> int:
	for i in POSTERS.size():
		if POSTERS[i]["key"] == key:
			return i
	return -1


static func aspect(index: int) -> float:
	if POSTERS.is_empty():
		return 1.0
	return float(POSTERS[index % POSTERS.size()]["aspect"])


## Hat das Bild eine Heimat (Viertel oder Nähe eines Bautyps)?
static func is_home(index: int) -> bool:
	if POSTERS.is_empty():
		return false
	var entry: Dictionary = POSTERS[index % POSTERS.size()]
	return not (entry.get("districts", []) as Array).is_empty() or not (entry.get("near_types", []) as Array).is_empty()


static func max_height(index: int) -> float:
	if POSTERS.is_empty():
		return INF
	return float(POSTERS[index % POSTERS.size()].get("max_height", INF))


static func figure_aspect(index: int) -> float:
	if HOLO_FIGURES.is_empty():
		return 1.0
	return float(HOLO_FIGURES[index % HOLO_FIGURES.size()]["aspect"])


## Plakate, die an einer Wand hängen dürfen – [zu_hause, allgemein] als zwei Listen von Indizes.
## zu_hause: Bilder mit passendem "districts" oder erfülltem "near_types"; allgemein: Bilder ohne beides.
## near(types: Array) -> bool beantwortet, ob einer dieser Bautypen in der Nähe steht.
static func candidates(district_key: String, near: Callable) -> Array:
	var home: Array[int] = []
	var general: Array[int] = []
	for i in POSTERS.size():
		var districts: Array = POSTERS[i].get("districts", [])
		var types: Array = POSTERS[i].get("near_types", [])
		if not districts.is_empty() and not districts.has(district_key):
			continue
		if not types.is_empty() and not bool(near.call(types)):
			continue
		if districts.is_empty() and types.is_empty():
			general.append(i)
		else:
			home.append(i)
	return [home, general]


## Dasselbe für die freigestellten Figuren.
static func figures_for_district(district_key: String) -> Array[int]:
	var result: Array[int] = []
	for i in HOLO_FIGURES.size():
		var districts: Array = HOLO_FIGURES[i]["districts"]
		if districts.is_empty() or districts.has(district_key):
			result.append(i)
	return result
