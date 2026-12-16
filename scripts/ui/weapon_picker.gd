extends Control
## weapon_picker.gd – das INVENTAR eines Agenten im Stil von Diablo 2 (Nutzerwunsch 2026-10-12: „Items so machen wie bei Diablo 2:
## ich habe ein Rechteck, das ist mein Inventar. Waffen haben eine gewisse Größe. Links ist der Körper, rechts das Inventar.“ – dazu
## „statt Geld unten wie im Bild zeige das Gewicht an“ und „die Schnellauswahl mit Strg+1 bis 9 bleibt, dabei das Inventar von links
## nach rechts, Zeile für Zeile“). Öffnet sich mit einem Klick auf die Waffen-Kachel der Agentenleiste (agent_panel.gd), mitten im
## Bild. Name und Schnittstelle des alten Waffenfensters bleiben: hud.gd, agent_panel.gd, mission_hud.gd und main.gd rufen open(),
## close(), play_select_sound(), play_handling_sound() und setzen weapon_drops (main.gd darf hier nicht angefasst werden).
##
## LINKS DER KÖRPER: in der Mitte der CYBER-KÖRPER – der Cryo-Tank-Körper des früheren Menü-Labors (cyber_lab.gd BodyView: die
##   Originalbilder mit den eingebauten Teilen DIESES Agenten, agent.mods, Bildsatz der Spielerfraktion, Beschriftungen, Herz/Augen
##   leuchten). Das frühere LIVE-BILD (eigene Kamera auf den Agenten, Umschalter CYBER | LIVE) ist weg (Nutzer 2026-10-12: „kein
##   LIVE-Reiter im Inventar“) – der Körper reicht jetzt bis an die Oberkante der Spalte. Drumherum die Plätze –
##   HAND (vom Betrachter links = seine rechte Hand): die Waffe in der Hand, aufrecht wie bei Diablo. Klick zieht/steckt weg.
##   OFF HAND (rechts): cargo[0], der Koffer, den er sichtbar in der linken Hand trägt.
##   BELT: Medikit und Auto Medikit mit Ladungen – Klick benutzt eine (combat.use_medikit). Sie liegen NIE im Raster.
##   CYBER MODS: die VIER Körperteile (Nutzer 2026-10-12: „Teile: Brust, Arm, Kopf, Beine. Brust ist immer Pflicht, sonst kann man
##   nichts anbauen“) als 2 x 2 Zeilen auf den Seiten ihrer Beschriftungen am Körper (_part_columns: links CHEST, LEGS, rechts HEAD,
##   ARMS – die Brust oben links): Name, Stufenmarken, die Wirkung der jetzigen Stufe vollständig (CyberLab.part_effect, bei
##   CHEST samt Raster) und UPGRADE mit Preis (Shop.mod_cost) bzw. MAX.
##   Arme, Kopf und Beine ohne Brust: Knopf gesperrt, „CHEST FIRST“. Ganz unten die STATUSZEILE: Guthaben des Profils und ob er
##   gerade in einem Cyber Lab steht (sonst wie weit das nächste ist) – während einer Operation die Restzeit.
## CYBER LAB (Nutzer 2026-10-12: „Anbauteile kann man NUR in einem Gebäude namens CYBER LAB kaufen und einbauen“, das Labor ist
##   aus dem Hauptmenü verschwunden): Aufrüsten geht NUR, solange der Agent IN einem Cyber Lab steht (cyber_labs.gd, Bautyp
##   ripperdoc). Ein Knopf ist nur frei, wenn CyberLabs.upgrade_problem leer ist – sonst sagen Infozeile und Klick den Grund (Ton
##   weapon_sell wie im alten Labor). Gekauft wird über CyberLabs.upgrade: in einer Mission VORLÄUFIG (Kassenbuch – erst der
##   Sieg bucht es ins Profil, Nutzer 2026-10-12), im freien Spiel sofort im aktiven Profil (gespeichert); dann legt er den
##   Agenten auf den Tisch. Das Guthaben der Statuszeile ist CyberLabs.credits (Profil minus vorläufige Käufe).
## WISSENSCHAFTLER (Nutzer 2026-10-12: „Stufe 1 braucht einen Wissenschaftler, Stufe 2 zwei, Stufe 3 drei“, auch bekehrte zählen):
##   Die Statuszeile nennt sie („IN CYBER LAB · 2 SCIENTISTS · BLDG 3F9A“), ein Knopf, dessen Stufe mehr braucht, steht gesperrt
##   mit „NEEDS 3 SCIENTISTS“ da, und die Infozeile sagt, wie viele fehlen und dass man Bekehrte mitbringen kann. Gezählt wird
##   in cyber_labs.gd (scientists_in) – hier nur einmal je LAB_POLL, für die Anzeige.
## OPERATION (Nutzer 2026-10-12: „Das Einbauen der Teile dauert, ungefähr 2 Minuten pro Teil“ und „in der Zeit kann ich den Agent
##   nicht mehr steuern“): agent.begin_surgery – 120 s Spielzeit betäubt, nicht steuerbar; danach wirkt die Stufe (install_mod).
##   Das Fenster zeigt in der Zeile des Teils „INSTALLING m:ss“ mit Fortschrittsbalken statt des Knopfs, alle anderen Knöpfe sind
##   gesperrt (SURGERY IN PROGRESS), das Teil leuchtet am Körper, über dem Körper läuft eine Abtastlinie mit Restzeit, und die
##   Statuszeile sagt „SURGERY · AGENT SEDATED · m:ss“. Ist sie fertig, materialisiert das Teil (BodyView.surge) und die Zeile
##   zeigt die neue Stufe. Ohne Profil (Editor-Testlauf) wird nichts gekauft. Ob er im Labor steht, prüft das Fenster alle LAB_POLL s.
## PFANDHAUS (Nutzer 2026-10-12/13: „führe kleine Gebäude wie ein Nudelrestaurant und ein PFANDHAUS ein – dort kann ich Waffen aus
##   meinem Inventar VERKAUFEN“): Steht der Agent IN einem Pfandhaus (pawnshops.gd, Bautyp pfandhaus), zeigt die linke Spalte statt
##   der Mod-Zeilen (die gelten dort nicht) ein VERKAUFSFELD; der Körper bleibt. Eine Waffe aus dem Raster, aus HAND oder ein Zweitstück
##   darauf ziehen = verkauft (Pawnshops.sell: die Hälfte des Ladenpreises, in einer Mission vorläufig bis zum Sieg, im freien Spiel
##   sofort). Gekauft wird nur Beute – die Startausrüstung nicht (CAN'T SELL ISSUED GEAR, pawnshops.gd). Über einer Waffe nennt
##   die Infozeile den Erlös („SELL 1,750 CR“), über Koffer, Gürtel und Startausrüstung, warum sie nicht gehen;
##   Ablehnung mit weapon_sell und Grund wie beim Labor. Die Statuszeile sagt „PAWNSHOP · BLDG 3F9A“. Ton beim Verkauf weapon_solid.
## RECHTS DAS RASTER (inventory.gd): IMMER 10 x 8 Felder gezeichnet, benutzbar aber nur agent.grid_size() – die Brust gibt Platz frei
##   (Nutzer 2026-10-12: „Waffen sollen mehr Platz einnehmen und das Inventar kleiner sein – es sei denn, du hast ein Chest-Upgrade“:
##   8 x 4, 8 x 6, 10 x 6, 10 x 8). Der Rest liegt dunkel und schraffiert da, mit der Ansage, welche Brust-Stufe ihn freigibt – wie das
##   erweiterte Inventar bei Diablo 2. Jede Waffe und jeder Koffer mit seiner Fläche. Die Waffe in der Hand BLEIBT im
##   Raster (abgedunkelt, Marke HAND) – ein Waffenwechsel per Strg+Zahl kann so nie an fehlendem Platz scheitern, und die Polizei-Scans
##   sehen weiter alles (agent.carried_weapons). Die Zahl oben links ist die Schnellwahl: Strg+1 … Strg+9, 0 folgen dem Raster von
##   links nach rechts, Zeile für Zeile. Koffer werden dabei übersprungen.
##   Darunter die Infozeile zum Stück bzw. Körperteil unter der Maus (Name, Art, Felder, Gewicht, Beschreibung – bei Körperteilen
##   jetzige und nächste Stufe, Preis und was gerade fehlt) und ganz unten, wo Diablo das Gold zeigt, das GEWICHT
##   (agent.carried_weight) und die belegten Felder des benutzbaren Rasters („14 / 32 CELLS“).
##
## BEDIENUNG: Ziehen verschiebt (Fläche grün = passt, rot = nicht; agent.move_item); auf HAND gezogen = in die Hand, ein Koffer auf
## OFF HAND = in die linke Hand (agent.cargo_to_hand); LOSLASSEN AUSSERHALB DES FENSTERS = ablegen (weapon_drops.drop_weapon bzw.
## drop_cargo, danach geht das Fenster zu); überall sonst springt das Stück zurück, Esc oder Rechtsklick brechen das Ziehen ab.
## Ein Klick ohne Ziehen nimmt eine Waffe in die Hand (mit Ansage) bzw. einen Koffer in die linke Hand und lässt das Fenster offen
## – wie in Diablo räumt man in Ruhe um. Ein Klick auf ein Körperteil (am Körper oder seine Zeile) wählt es aus: Zeile und
## UPGRADE-Knopf leuchten, der Körper hebt das Teil hervor. Schließen: Esc, Klick daneben (auch auf die Waffen-Kachel), Tod des Agenten.
## Gezogen wird nur im benutzbaren Raster: Die Vorschau rastet am Rand der freigegebenen Fläche ein (_snap), gesperrte Felder nehmen
## nichts an (Inventory.fits mit dem Raster des Agenten).
## Alles ist von Hand gezeichnet (_draw) und in _gui_input getroffen: Ein Baum aus Knöpfen bräuchte für jedes Feld eigene Ziehregeln,
## und die Vorschau, die beim Ziehen über Feldern UND Plätzen hängt, gäbe keine klaren Treffer. Einzige Kinder sind der Cyber-Körper
## (BodyView, MOUSE_FILTER_IGNORE – getroffen wird über seinen part_at) und darüber eine Deckschicht, die das gezogene Stück zeichnet:
## Kinder liegen über dem _draw des Fensters, ohne sie verschwände das Stück beim Ziehen hinter dem Körper.

const Weapons = preload("res://scripts/data/weapons.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Cargo = preload("res://scripts/data/cargo.gd")
const Inventory = preload("res://scripts/data/inventory.gd")
const InventoryArt = preload("res://scripts/ui/inventory_art.gd")
const AgentMods = preload("res://scripts/characters/agent_mods.gd")
const Names = preload("res://scripts/data/names.gd")
const AudioLoader = preload("res://scripts/audio/audio_loader.gd")
const Config = preload("res://scripts/config.gd")
## Das frühere Menü-Labor als Bibliothek: BodyView (Cryo-Körper), part_effect, part_hint
const CyberLab = preload("res://scripts/ui/cyber_lab.gd")
## Wo Cyber Labs stehen und wer darin aufrüsten darf (Bautyp ripperdoc) – und der Kauf selbst
const CyberLabs = preload("res://scripts/world/cyber_labs.gd")
## Pfandhäuser: wo man steht, was ein Stück bringt, warum nicht – und der Verkauf selbst (Nutzer 2026-10-13)
const Pawnshops = preload("res://scripts/world/pawnshops.gd")
const CryoParts = preload("res://scripts/data/cryo_parts.gd")
const PlayerFaction = preload("res://scripts/data/player_faction.gd")
const Profiles = preload("res://scripts/mission/profiles.gd")
const Shop = preload("res://scripts/data/shop.gd")
const HoloSounds = preload("res://scripts/ui/holo/holo_sounds.gd")
## Bausteinkiste der Menüseiten – nur für credits_text: Guthaben steht überall gleich da ("50,000 CR"). cyber_lab.gd lädt sie ohnehin.
const Kit = preload("res://scripts/ui/campaign_screen.gd")
## BEFEHLE (Multiplayer Stufe 0, 2026-11-17): Was das Fenster am Agenten ändert (verschieben, in die Hand, ziehen/wegstecken, Medikit,
## ablegen, Zweitstück, Koffer, verkaufen, Upgrade), geht als Befehl (command.gd) mit GENAU dem Agenten des Fensters über
## Commands.execute an verbs_agent.gd. Prüfungen, Töne und Meldungen bleiben hier und lesen das Ergebnis des Befehls.
const Command = preload("res://scripts/net/command.gd")
const Squads = preload("res://scripts/net/squads.gd")
const VerbsAgent = preload("res://scripts/net/verbs_agent.gd")

# --- Aufbau (Einheiten der HUD-Fläche: stretch canvas_items, Basis 1152 x 648 – bei 1080p ist eine Einheit 1,67 Pixel) --------
## Kantenlänge eines Rasterfelds. 36 gibt einer einzeiligen Waffe (Höhe 36) etwa die Höhe des Original-Symbols (42 Pixel, ohne
## die Tafel ~32). Mit dem Cyber Lab in der linken Spalte ist das Fenster 878 x 556 groß; es steht zwischen Agentenleiste, Minikarte und
## rechtem Rand (_panel_pos – die freie Fläche ist bei 1152 x 648 gut 900 x 560).
const CELL := 36.0
const PAD := 14.0          # Rand des Fensters
## Breite der Körperseite (Hand, Körper, Linke Hand; darunter Gürtel, Cyber-Mods, Status). 476 statt 456 seit den vier Teilen: Die
## zwei Mod-Spalten zeigen die Wirkung jetzt VOLLSTÄNDIG (Kopf und Brust tragen je zwei alte Teile), der Körper bekommt etwas mehr Breite.
const BODY_W := 476.0
const GAP := 14.0          # Luft zwischen Körper und Raster
const HEAD_H := 38.0       # Kopfzeile (Titel + Bedienhinweis)
const INFO_GAP := 8.0
const INFO_MIN_H := 58.0   # Infozeile mindestens: Name + Angaben, darunter zwei Zeilen Beschreibung (sonst füllt sie bis zum Gewicht)
const FOOT_GAP := 6.0
const FOOT_H := 22.0       # Gewicht (wo bei Diablo das Gold steht)
const HAND_W := 72.0       # Breite der Plätze HAND / OFF HAND (hoch wie bei Diablo: die Waffe steht darin aufrecht)
## Platz für die Beschriftung über HAND / OFF HAND. Der Körper dazwischen braucht keine (früher stand dort CYBER | LIVE) und
## beginnt schon an der Oberkante – so wächst er um diese Höhe, ohne dass das Fenster höher wird.
const SLOT_TOP := 14.0
const FIGURE_H := 262.0    # Höhe der Plätze HAND / OFF HAND (der Körper dazwischen: SLOT_TOP + FIGURE_H)
const BELT_H := 30.0
const BELT_CELL_W := 104.0 # ein Gürtelplatz (die Mitte ist breiter geworden – breitere Plätze zögen die Symbole nur auseinander)
const MODS_TOP := 18.0     # Luft über den Mod-Zeilen (Beschriftung CYBER MODS)
## Eine Mod-Zeile: Name, Stufen, UPGRADE; darunter die Wirkung der jetzigen Stufe in bis zu drei Zeilen (EFFECT_*). Zwei Reihen à
## 60 sind so hoch wie früher drei à 38 – das Fenster bleibt gleich hoch.
const PART_H := 60.0
const PART_GAP := 4.0
const PART_COL_GAP := 8.0
const UPGRADE_W := 104.0
const UPGRADE_H := 16.0
const EFFECT_TOP := 34.0   # Grundlinie der ersten Wirkungszeile (unter Name und Knopf)
const EFFECT_STEP := 11.0  # Zeilenabstand der Wirkung (Schrift 9: Versalien, ohne Unterlängen – enger als get_height 13)
const EFFECT_LINES := 3
const STATUS_GAP := 6.0
const STATUS_H := 20.0     # Statuszeile: Guthaben, Cyber Lab, Operation
const HATCH := 9.0         # Abstand der Schraffur über gesperrten Feldern (CELL / 4: die Linien laufen über die Feldgrenzen weiter)
const SURGERY_SWEEP := 2.2 # s je Durchlauf der Abtastlinie über dem Körper während einer Operation
const SURGERY_TRAIL := 26.0  # Höhe ihrer Schleppe
const DRAG_START := 5.0    # so weit (Einheiten) muss die Maus bei gedrückter Taste wandern, bis aus dem Klick ein Ziehen wird
const CARGO_PREFIX := "cargo:"   # Schlüssel eines Koffers im Raster ("cargo:<Index in agent.cargo>", inventory.gd)
## ZWEITSTÜCK (Nutzer 2026-10-12: „Waffen aufheben, die ich schon habe, bis mein Inventar voll ist“): eine weitere Waffe derselben
## Art mit eigenem Feld und eigener Munition ("spare:<Index in agent.spares>", agent.gd). Klick = die Art in die Hand, Strg+Klick =
## seine Munition in die Waffe der Art laden (agent.merge_spare, das Stück verschwindet), Ziehen wie jede Waffe, aus dem Fenster =
## ablegen (weapon_drops.drop_spare). Keine Schnellwahl-Nummer: Strg+Zahl wählt die Art, und die zählt einmal.
const SPARE_PREFIX := "spare:"
## So oft (s) fragt das offene Fenster, ob der Agent in einem Cyber Lab steht, wie weit das nächste ist und was jeder Knopf darf.
## Ein Signal dafür gibt es nicht (er läuft hinein und hinaus); vier Mal je Sekunde ist für einen Knopf schnell genug.
const LAB_POLL := 0.25
const NOTICE_MS := 2200    # so lange steht eine Meldung (Ablehnung, Einbau) in der Infozeile
## Freie Fläche für das Fenster (siehe _panel_pos): links die Spalte aus Minikarte und gleich breiter Zieltafel (minimap.gd
## MARGIN + MAP_SIDE + 2 x PLATE_PAD = 232; zur Laufzeit gilt das echte Rechteck von hud.minimap), oben die Agentenleiste
## (agent_bar.gd BAR_HEIGHT 90). Als Zahlen statt preload: agent_bar.gd lädt dieses Skript selbst.
const LEFT_HUD_W := 232.0
const TOP_HUD_H := 90.0
const SCREEN_GAP := 8.0

const HINT_TEXT := "Drag to move  ·  Click: take in hand  ·  Drag out of the window: drop  ·  Ctrl+1…9 follow the grid  ·  Esc: close"
## Kopfzeile im Pfandhaus: das Verkaufen zuerst
const HINT_SHOP := "Drag a weapon onto SELL: sell it  ·  Click: take in hand  ·  Drag out of the window: drop  ·  Esc: close"
const KIND_NAMES := {"waffe": "WEAPON", "ausrüstung": "EQUIPMENT"}
## Gründe aus CyberLabs.upgrade_problem / upgrade (bzw. Profiles), wie sie verglichen werden – die Texte des Vertrags
const WHY_NOT_IN_LAB := "NOT IN A CYBER LAB"
const WHY_NO_PROFILE := ["NO PROFILE", "NO USER"]
const WHY_MAX := ["MAX LEVEL", "MAXIMUM LEVEL"]
const WHY_CREDITS := "NOT ENOUGH CREDITS"
const WHY_DOWN := "AGENT DOWN"
const WHY_SAVE := "SAVE FAILED"
## Seit den vier Teilen (Nutzer 2026-10-12): eine Operation läuft schon (cyber_labs.upgrade_problem) bzw. Arme/Kopf/Beine ohne Brust
## (Profiles.ERR_CHEST_FIRST). Hier als Text, nicht als Verweis auf die Konstanten: Das Fenster übersetzt auch, wenn die Bibliotheken
## gerade eine andere Fassung haben – und prüft beides zusätzlich selbst (_refresh_lab).
const WHY_SURGERY := "SURGERY IN PROGRESS"
const WHY_CHEST := "INSTALL A CHEST FIRST"
## Zu wenige Wissenschaftler im Labor: "NEEDS 3 SCIENTISTS (2 HERE)" – erkannt am Anfang (CyberLabs.ERR_SCIENTISTS), die Zahlen
## wechseln. Mit Leerzeichen, damit kein anderer Grund, der zufällig mit NEEDS beginnt, als dieser gilt.
const WHY_SCIENTISTS := "NEEDS "
## Labor ohne Strom (Nutzer 2026-10-13: „kein Strom … keine OP mehr möglich“): CyberLabs.ERR_NO_POWER, Stromkasten des Labors oder
## Verteiler seines Blocks aus bzw. zerschossen (power_grid.gd). Knopf und Statuszeile sagen es selbst.
const WHY_NO_POWER := "NO POWER"
## Dauer einer Operation, falls weder der Agent (surgery_info) noch cyber_labs.gd (SURGERY_SECONDS) sie nennen
const SURGERY_FALLBACK := 120.0
## Das Teil, das alles trägt: ohne Brust kein anderes Teil (Nutzer 2026-10-12: „Brust ist immer Pflicht“)
const CHEST := "chest"
## Bevorzugte Seite je Teil, falls die Beschriftungen am Körper (BodyView.CALLOUTS) keine gleichmäßige Aufteilung ergeben:
## links CHEST, HEAD, rechts ARMS, LEGS – in Lesereihenfolge genau Shop.PARTS (die Brust zuerst).
const PART_SIDES := {"chest": -1, "head": -1, "arms": 1, "legs": 1}

# --- Farben: das dunkle Violett/Cyan des alten Waffenfensters (und der Etagentafel floor_picker.gd) -------------------------
const COL_BG := Color(0.05, 0.03, 0.11, 0.97)
const COL_BORDER := Color(0.45, 0.3, 0.8)
const COL_ITEM := Color(0.1, 0.06, 0.2)
const COL_ITEM_HOVER := Color(0.18, 0.11, 0.33)
const COL_CURRENT := Color(0.3, 0.95, 1.0)
const COL_TEXT := Color(0.6, 0.85, 1.0)
const COL_TITLE := Color(0.3, 0.95, 1.0)
const COL_DROP := Color(1.0, 0.6, 0.3)
const COL_DIM := Color(0.0, 0.0, 0.02, 0.42)          # über der Welt, solange das Fenster offen ist
const COL_HINT := Color(0.45, 0.52, 0.78)             # Beschriftungen, Nebenangaben
const COL_SLOT := Color(0.025, 0.018, 0.06)           # eingelassene Plätze (Hand, Gürtel, Mods, Infozeile)
const COL_SLOT_EDGE := Color(0.3, 0.21, 0.55)
const COL_SLOT_HOVER := Color(0.62, 0.5, 1.0)
const COL_GRID_LINE := Color(0.16, 0.11, 0.29)        # Linien zwischen den Feldern (wie die dünnen Fugen bei Diablo)
const COL_CELL := Color(0.03, 0.022, 0.07)
## Hintergrund eines Stücks auf seiner Fläche: Waffen im Blau der Diablo-Gegenstände, Koffer in Mint – dieselbe Farbe wie der
## Aufheben-Zeiger, die Fundstück-Tafel und die Koffer-Kärtchen der Kachel (TargetInfo.COL_CARGO).
const COL_WEAPON_FILL := Color(0.11, 0.2, 0.62, 0.38)
const COL_CARGO_FILL := Color(0.3, 0.8, 0.62, 0.26)
const COL_CARGO := Color(0.55, 1.0, 0.85)
const COL_FIT := Color(0.3, 1.0, 0.42)
const COL_NO_FIT := Color(1.0, 0.3, 0.24)
const COL_IN_HAND_ART := Color(0.62, 0.72, 0.85, 0.42)   # Symbol der Waffe in der Hand, die im Raster liegen bleibt
const COL_HOLSTERED := Color(0.55, 0.68, 0.8, 0.6)       # Hand-Platz: weggesteckt
const COL_MOD_EDGE := Color(0.22, 0.6, 0.75)
const COL_PIP_OFF := Color(0.25, 0.22, 0.42)
const COL_BODY_TOP := Color(0.03, 0.022, 0.08)        # Verlauf hinter dem Cyber-Körper
const COL_BODY_BOTTOM := Color(0.11, 0.08, 0.27)
const COL_FLOOR_GLOW := Color(0.35, 0.5, 1.0, 0.2)
const COL_GOLD := Color(1.0, 0.82, 0.3)               # Guthaben – dasselbe Gold wie im Menü (HoloStyle.COL_GOLD)
const COL_LAB := Color(0.35, 1.0, 0.75)               # „im Cyber Lab“: Grün mit Cyanstich
const COL_UPGRADE_FILL := Color(0.08, 0.52, 0.46, 0.45)   # freier UPGRADE-Knopf: das Petrol der Holo-Knöpfe
## Gesperrte Felder (Brust gibt sie noch nicht frei): dunkler als ein leeres Feld, darüber eine feine Schraffur – wie die noch
## nicht freigeschalteten Felder des erweiterten Diablo-Inventars
const COL_LOCKED_CELL := Color(0.012, 0.008, 0.03)
const COL_LOCKED_HATCH := Color(0.3, 0.21, 0.55, 0.3)
const COL_LOCKED_TEXT := Color(0.58, 0.5, 0.88)
const COL_USABLE_EDGE := Color(0.55, 0.42, 0.95)      # Rand der benutzbaren Fläche, wenn ein Teil gesperrt ist
## Operation: dasselbe Cyan wie die Abtastlinie des Cryo-Körpers (HoloStyle.COL_CYAN) – medizinisch kühl, nicht Alarm-Rot
const COL_SURGERY := Color(0.4, 0.95, 1.0)
## Pfandhaus: das Altgold seiner Leuchtschrift (building_types.PAWN_TINT) – Verkaufsfeld, Statuszeile, Meldung nach dem Verkauf
const COL_PAWN: Color = Pawnshops.TINT
const COL_PAWN_FILL := Color(1.0, 0.76, 0.28, 0.07)

## Signale des Agenten, auf die das offene Fenster neu zeichnet (inventory_changed kommt aus agent.gd, cargo_changed ebenso;
## surgery_changed beim Beginn und Ende einer Operation).
const WATCHED := ["weapon_changed", "cargo_changed", "inventory_changed", "surgery_changed"]

## weapon_drops.gd (main.gd setzt es nach dem Aufbau). Ohne es kann nichts abgelegt werden – das Inventar funktioniert trotzdem.
var weapon_drops
## combat.gd (hud.add_weapon_state): Gürtel (Ladungen, benutzen) und Munition der Waffe in der Hand. Ohne es zeigt der Gürtel die
## Ladungen aus agent.ammo und lässt sich nicht anklicken.
var combat

var _agent
var _voice := AudioStreamPlayer.new()
var _sounds := {}  # Waffen-ID oder Pfad -> AudioStream (erst bei Bedarf geladen)
var _handling := AudioStreamPlayer.new()  # Wegstecken/Ziehen
var _panel_style: StyleBoxFlat

# Lage aller Teile (lokale Koordinaten, _layout)
var _panel_rect := Rect2()
var _body_rect := Rect2()
var _grid_rect := Rect2()
var _hand_rect := Rect2()
var _off_rect := Rect2()
var _figure_rect := Rect2()   # der Cyber-Körper zwischen HAND und OFF HAND
var _drop_hand_rect := Rect2()
var _drop_off_rect := Rect2()
var _belt_area := Rect2()
var _belt_rects: Array = []   # [Geräte-ID, Rect2]
var _mod_area := Rect2()
var _part_rects: Array = []   # Mod-Zeilen: [Körperteil, Rect2]
var _upgrade_rects: Array = []   # UPGRADE-Knöpfe: [Körperteil, Rect2]
var _status_rect := Rect2()
var _info_rect := Rect2()
var _foot_rect := Rect2()
var _close_rect := Rect2()
var _hq_rect := Rect2()       # Knopf HQ im Kopf: öffnet das HQ-Fenster (ui/hq_window.gd, Nutzer 2026-10-25)

# Inhalt (bei jedem Zeichnen und Treffer neu vom Agenten, _sync)
var _cells := {}              # Belegung des Rasters (inventory.gd-Format)
var _order: Array = []        # agent.carried_weapons(): Lesereihenfolge = Strg+1 … Strg+0

# Maus
var _mouse := Vector2.ZERO
var _hover_kind := ""         # was unter der Maus liegt (_hit): item, cell, locked, hand, off, belt, part, upgrade, body, drop_hand …
var _hover_key := ""
var _press: Array = []        # [Art, Schlüssel] beim Drücken der linken Taste; leer = nicht gedrückt
var _press_pos := Vector2.ZERO
var _drag_key := ""           # gezogenes Stück: Waffen-ID oder "cargo:<i>"; "" = es wird nicht gezogen
var _drag_hand := false       # aus dem Platz HAND gezogen (statt aus dem Raster)
## Gezogener Koffer: sein Eintrag in agent.cargo (dasselbe Dictionary). Nimmt die Mission währenddessen einen früheren Koffer
## heraus, rücken die Schlüssel "cargo:<i>" nach – _on_agent_changed sucht ihn darüber wieder, statt mit dem nächsten
## Stück weiterzuziehen.
var _drag_entry: Dictionary = {}
## Gezogene ERSTE Waffe einer Art aus dem Raster: ihr Feld beim Anheben. Fällt sie währenddessen weg (aus der Hand geschlagen,
## Strg+Tab) und ein Zweitstück rückt unter demselben Schlüssel nach, liegt der Schlüssel woanders – dann bricht das Ziehen ab,
## statt mit dem nachgerückten Stück weiterzuziehen (und es beim Loslassen abzulegen).
var _drag_at: Variant = null
var _notice := ""             # kurze Meldung in der Infozeile ("CAN'T DROP NOW"), bis _notice_until
var _notice_text := ""        # ihre Erklärung darunter
var _notice_color := COL_DROP
var _notice_credits := false  # Ablehnung wegen Guthaben: die Zahl in der Statuszeile steht so lange rot
var _notice_until := 0
var _shown_mark := ""         # Zustand beim letzten Zeichnen (Gürtel, Munition, Gewicht …), siehe _state_mark

# Cyber Lab (linke Spalte)
var _body_view: CyberLab.BodyView   # der Cryo-Körper dieses Agenten
var _overlay: Control         # Deckschicht über dem Körper: das gezogene Stück, die Abtastlinie der Operation
var _body_levels := {}        # zuletzt an den Körper gegebene Stufen (nur bei Änderung neu setzen)
## Teil in Operation (bzw. gerade gekauft): Steigt seine Stufe am Agenten (install_mod am Ende der Operation), materialisiert es,
## statt nur zu tauschen. Bleibt gesetzt, bis das geschehen ist – das Ende der Operation kann vor oder nach install_mod gemeldet werden.
var _surge_part := ""
var _selected_part := ""      # angeklicktes Körperteil (Zeile + Knopf leuchten)
var _lab_wait := 0.0
var _lab_mark := ""           # Zustand des Labors beim letzten Zeichnen (siehe _refresh_lab)
var _lab_code := ""           # Kennung des Cyber Labs, in dem er steht ("" = in keinem)
var _scientists := 0          # Wissenschaftler in diesem Labor (CyberLabs.scientists_in; 0 außerhalb)
var _lab_dark := false        # das Labor, in dem er steht, hat keinen Strom (CyberLabs.lab_powered)
var _near_code := ""          # sonst das nächste: Kennung und Abstand (m, -1 = es gibt keins)
var _near_distance := -1.0
var _has_profile := false
var _credits := 0
var _problems := {}           # Körperteil -> CyberLabs.upgrade_problem ("" = Knopf frei)
var _chest_booked := 0        # Brust-Stufe, gebucht oder eingebaut (_booked_level) – entscheidet „CHEST FIRST“
## Operation beim letzten Blick (_refresh_surgery): Teil und Zielstufe – endet sie bei offenem Fenster, meldet die Infozeile den Einbau
var _surgery_part := ""
var _surgery_level := 0
var _links := {}              # Signalname -> verbundenes Callable (_watch)
# Pfandhaus (Nutzer 2026-10-13): Kennung des Pfandhauses, in dem er steht ("" = in keinem – dann gibt es kein Verkaufsfeld), sonst
# das nächste (nur für die Erklärung der Statuszeile)
var _shop_code := ""
var _shop_near_code := ""
var _shop_near_distance := -1.0


func _init() -> void:
	name = "WeaponPicker"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # Klicks daneben schließen, nicht in die Welt durchreichen
	visible = false
	# Nearest: inventory_art.gd zeichnet die Pixelsymbole in ganzen/halben Stufen bzw. als fertig verkleinerte Kopie 1:1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_process(false)
	_voice.name = "SelectVoice"
	_voice.volume_db = Config.SFX_VOLUME_DB
	add_child(_voice)
	_handling.name = "HandlingSound"
	_handling.volume_db = Config.SFX_VOLUME_DB
	add_child(_handling)
	_panel_style = _box(COL_BG, COL_BORDER, 2, 0)
	_panel_style.set_corner_radius_all(3)
	# Der Cryo-Körper des Menü-Labors. Keine eigene Maus (IGNORE): Treffer, Hervorheben und Klick führt _gui_input über part_at,
	# wie bei allem anderen im Fenster – sonst schluckte er Bewegungen, und HAND/Raster blieben beim Überfahren hängen.
	var body := CyberLab.BodyView.new()
	body.name = "CyberBody"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.visible = false
	add_child(body)
	_body_view = body
	_overlay = Control.new()
	_overlay.name = "DragLayer"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)
	# Jedes Neuzeichnen des Fensters zieht die Deckschicht mit (das gezogene Stück folgt der Maus)
	draw.connect(_overlay.queue_redraw)


func _ready() -> void:
	# Godot schaltet _process beim Eintritt in den Baum selbst ein (die Methode ist überschrieben) – das set_process(false) aus
	# _init gälte sonst nicht, und das geschlossene Fenster liefe jedes Bild leer mit. Läuft nur, solange es offen ist (open).
	# Dasselbe für den Cyber-Körper (sein _process treibt Herzschlag und Abtaststreifen): nur, solange er zu sehen ist.
	if not visible:
		set_process(false)
		_body_view.set_process(false)
	# Symbole vorab freistellen: je Waffe einige Millisekunden Pixel-Schleifen (inventory_art.gd) – hier, beim Aufbau der Welt
	# hinter dem Ladebild, statt als Ruckler beim ersten Öffnen. Der Speicher ist statisch und hält für die ganze Spielsitzung.
	InventoryArt.warm_up()


## Öffnet das Inventar von agent mitten im Bild. anchor_rect (die Kachel, von der aus geöffnet wurde) wird nicht mehr gebraucht –
## das alte Fenster hing darunter, das Inventar ist zu groß dafür. Bleibt in der Signatur, weil agent_panel.gd es übergibt.
func open(agent, _anchor_rect: Rect2) -> void:
	if agent == null or not is_instance_valid(agent):
		return
	if _agent != null and _agent != agent:
		close()
	if _agent == null:
		_agent = agent
		# Ein Agent aus dem freien Spiel (ganzer Katalog) bekommt hier spätestens ein echtes Inventar (agent.gd, einmalig)
		if _agent.has_method("ensure_inventory"):
			_agent.ensure_inventory()
		_watch(true)
	_layout()
	visible = true
	set_process(true)
	# Bildsatz des Körpers nach der Seite des Spielers (Kirche = eigener Körper), wie das Menü-Labor nach der Fraktion seiner Bühne
	_body_view.prefix = CryoParts.prefix(PlayerFaction.current)
	_refresh_surgery()
	_refresh_body()
	_refresh_lab()
	_apply_body()
	_shown_mark = ""
	queue_redraw()


func close() -> void:
	_drag_key = ""
	_drag_hand = false
	_drag_entry = {}
	_drag_at = null
	_press = []
	_hover_kind = ""
	_hover_key = ""
	_notice = ""
	_notice_credits = false
	_selected_part = ""
	_surge_part = ""
	_surgery_part = ""
	_surgery_level = 0
	# Zeiger zurück: Sonst stünde beim nächsten Öffnen bis zur ersten Mausbewegung noch die Ziehen-/Zeige-Hand von eben da
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	_watch(false)
	visible = false
	set_process(false)
	_apply_body()   # Körper weg und still
	_agent = null
	_body_levels = {}
	_lab_mark = ""


## Ansage der gewählten Waffe (eine Stimme: eine neue Auswahl unterbricht die vorige).
func play_select_sound(weapon_id: String) -> void:
	if not _sounds.has(weapon_id):
		_sounds[weapon_id] = AudioLoader.load_stream(Weapons.select_sound_path(weapon_id))
	var stream: AudioStream = _sounds[weapon_id]
	if stream == null:
		return
	_voice.stream = stream
	_voice.play()


## Geräusch beim Wegstecken (drawn = false) oder Ziehen (drawn = true) einer Waffe.
func play_handling_sound(drawn: bool) -> void:
	var path := Config.SFX_WEAPON_DRAW_PATH if drawn else Config.SFX_WEAPON_HOLSTER_PATH
	if not _sounds.has(path):
		_sounds[path] = AudioLoader.load_stream(path)
	if _sounds[path] == null:
		return
	_handling.stream = _sounds[path]
	_handling.play()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()
	elif what == NOTIFICATION_MOUSE_EXIT:
		if _drag_key == "" and _hover_kind != "":
			_hover_kind = ""
			_hover_key = ""
			_update_body_hot()
			queue_redraw()


func _process(delta: float) -> void:
	if not visible or _agent == null:
		return
	if not is_instance_valid(_agent) or not _agent.is_alive():
		close()
		return
	if _notice != "" and Time.get_ticks_msec() >= _notice_until:
		_notice = ""
		_notice_credits = false
		queue_redraw()
	_lab_wait -= delta
	if _lab_wait <= 0.0:
		_refresh_surgery()   # Sicherheitsnetz, falls surgery_changed fehlt (andere Fassung von agent.gd)
		_refresh_lab()
	if _surgery_part != "":
		_overlay.queue_redraw()   # Abtastlinie über dem Körper – nur die Deckschicht, das Fenster zeichnet je Sekunde
	var mark := _state_mark()
	if mark != _shown_mark:
		_shown_mark = mark
		queue_redraw()
	elif _blink_part() != "":
		queue_redraw()   # die nächste Stufenmarke des gemeinten, kaufbaren Teils blinkt


## Was sich ohne Signal ändert und im Bild steht: Ladungen und "jetzt benutzbar" des Gürtels, Munition der Waffe in der Hand, ob er
## gerade etwas ablegen kann, Gewicht, die Restzeit einer Operation (ganze Sekunden). Nur bei einer Änderung wird neu gezeichnet.
func _state_mark() -> String:
	var mark := "%s/%d/%d/%s" % [String(_agent.weapon_name), int(bool(_agent.weapon_drawn)), int(_can_put_down()), _surgery_clock()]
	for item_id: String in Weapons.items():
		mark += "/%d" % _belt_count(item_id)
		if combat != null:
			mark += "%d" % int(bool(combat.can_use_medikit(_agent, item_id)))
	if combat != null and String(_agent.weapon_name) != "":
		var state: Dictionary = combat.weapon_state(_agent)
		mark += "/%d/%d" % [int(state.get("mag", 0)), int(state.get("reserve", 0))]
	var grid := _grid()
	return mark + "/%.1f/%dx%d" % [_weight(), grid.x, grid.y]


# ==============================================================================
#  ANMELDEN AM AGENTEN
# ==============================================================================

## Signale des Agenten verbinden (on = true) bzw. lösen. Über den Namen: Fehlt ein Signal (andere Figur), bleibt es eben weg.
## Trägt ein Signal Werte mit (surgery_changed könnte Teil/Stufe melden), werden sie abgeschnitten (unbind) – das Fenster liest den
## Zustand ohnehin selbst. Die verbundenen Callables merkt _links: Ein zweites unbind() wäre ein anderes Callable und ließe sich
## nicht wieder lösen.
func _watch(on: bool) -> void:
	if _agent == null or not is_instance_valid(_agent):
		_links.clear()
		return
	for signal_name: String in WATCHED:
		if not _agent.has_signal(signal_name):
			continue
		if on and not _links.has(signal_name):
			var changed := _on_agent_changed
			var args := _signal_args(_agent, signal_name)
			if args > 0:
				changed = changed.unbind(args)
			_agent.connect(signal_name, changed)
			_links[signal_name] = changed
		elif not on and _links.has(signal_name):
			var linked: Callable = _links[signal_name]
			if _agent.is_connected(signal_name, linked):
				_agent.disconnect(signal_name, linked)
			_links.erase(signal_name)
	var hurt := _on_health_changed
	if _agent.has_signal("health_changed"):
		if on and not _agent.is_connected("health_changed", hurt):
			_agent.connect("health_changed", hurt)
		elif not on and _agent.is_connected("health_changed", hurt):
			_agent.disconnect("health_changed", hurt)


## Anzahl der Werte, die ein Signal mitträgt (0 = keine oder unbekannt).
static func _signal_args(target: Object, signal_name: String) -> int:
	for entry: Dictionary in target.get_signal_list():
		if String(entry.get("name", "")) == signal_name:
			var args: Variant = entry.get("args", [])
			return (args as Array).size() if args is Array else 0
	return 0


func _on_agent_changed() -> void:
	# inventory_changed kommt auch von agent.install_mod (Ende einer Operation: neue Stufe, bei der Brust ein größeres Raster),
	# surgery_changed bei Beginn und Ende: Operation, Körper, Knöpfe und Guthaben gleich nachziehen
	_refresh_surgery()
	_refresh_body()
	_refresh_lab()
	# Das gezogene Stück ist weg (abgelegt, von der Mission genommen, Koffer-Liste verschoben): Ziehen beenden
	if _drag_key != "":
		_sync()
		if _drag_key.begins_with(CARGO_PREFIX) and not _drag_entry.is_empty():
			var index := _cargo_list().find(_drag_entry)
			if index >= 0:
				_drag_key = CARGO_PREFIX + str(index)
			else:
				_cancel_drag()   # abgelegt, von der Mission genommen
				queue_redraw()
				return
		elif _drag_key.begins_with(SPARE_PREFIX) and not _drag_entry.is_empty():
			var index := _spare_list().find(_drag_entry)   # Zweitstücke rücken wie die Koffer nach
			if index >= 0:
				_drag_key = SPARE_PREFIX + str(index)
			else:
				_cancel_drag()   # abgelegt, eingeladen, nachgerückt
				queue_redraw()
				return
		if (_drag_hand and String(_agent.weapon_name) != _drag_key) or (not _drag_hand and not _cells.has(_drag_key)):
			_cancel_drag()
		elif _drag_at != null and (_cells[_drag_key] as Dictionary)["at"] != _drag_at:
			_cancel_drag()   # die erste der Art ist weg, ein Zweitstück trägt jetzt ihren Schlüssel (_drag_at)
	# Stück unter der Maus neu bestimmen: Einladen/Ablegen eines Zweitstücks lässt die Schlüssel "spare:<i>" nachrücken – sonst
	# leuchtete und beschriebe die Infozeile bis zur nächsten Mausbewegung ein anderes Stück
	if _drag_key == "" and _hover_kind == "item":
		_sync()
		var hit := _hit(_mouse)
		_hover_kind = String(hit[0])
		_hover_key = String(hit[1])
		_update_cursor()
	queue_redraw()


func _on_health_changed() -> void:
	if _agent != null and is_instance_valid(_agent) and not _agent.is_alive():
		close.call_deferred()   # nicht mitten in der Ausgabe des Signals die Verbindungen lösen


# ==============================================================================
#  AUFBAU
# ==============================================================================

## Wo das Fenster steht (Integration 2026-10-12, erster Fensterlauf mit dem Cyber Lab): Die Zieltafel unten links gehört
## zur Missionsanzeige (mission_hud.gd, CanvasLayer 40) und liegt damit ÜBER dem HUD – das mittig gesetzte, jetzt 858 x 556
## große Fenster verschwand mit seiner linken unteren Ecke (Guthaben) darunter. Darum steht es mittig in der FREIEN Fläche:
## rechts neben Minikarte und Zieltafel, unter der Agentenleiste (deren Lebensbalken bleiben sichtbar). Reicht die Fläche
## nicht (sehr kleines Fenster), wie bisher mittig auf dem ganzen Schirm.
func _panel_pos(panel_size: Vector2) -> Vector2:
	var left := LEFT_HUD_W
	var hud := get_parent()
	var map: Variant = hud.get("minimap") if hud != null else null
	if map is Control and is_instance_valid(map) and (map as Control).visible:
		var map_end := (map as Control).get_rect().end.x
		if map_end > 0.0 and map_end < size.x * 0.5:   # unten links angeheftet wie gewohnt – sonst die Zahl oben
			left = map_end
	var free := Rect2(left + SCREEN_GAP, TOP_HUD_H + 2.0, size.x - left - SCREEN_GAP * 2.0, size.y - TOP_HUD_H - 2.0 - SCREEN_GAP)
	var pos := ((size - panel_size) * 0.5).floor()
	if free.size.x >= panel_size.x:
		pos.x = floorf(free.position.x + (free.size.x - panel_size.x) * 0.5)
	if free.size.y >= panel_size.y:
		pos.y = floorf(free.position.y + (free.size.y - panel_size.y) * 0.5)
	return Vector2(maxf(pos.x, 8.0), maxf(pos.y, 8.0))


func _layout() -> void:
	var grid_size := Vector2(Inventory.COLS, Inventory.ROWS) * CELL
	var columns := _part_columns()
	var rows := maxi((columns[0] as Array).size(), (columns[1] as Array).size())
	var mods_h := float(rows) * PART_H + float(maxi(rows - 1, 0)) * PART_GAP
	# Linke Spalte, von oben: Beschriftung, HAND | Körper | OFF HAND (der Körper ab der Oberkante), Gürtel (mit DROP links und
	# rechts), CYBER MODS in zwei Spalten, Statuszeile. Rechts: Raster (immer 10 x 8 gezeichnet), Infozeile (füllt), Gewicht –
	# beide Spalten enden auf einer Linie.
	var belt_top := SLOT_TOP + FIGURE_H + 16.0
	var mods_top := belt_top + BELT_H + MODS_TOP
	var column_h := maxf(mods_top + mods_h + STATUS_GAP + STATUS_H,
		grid_size.y + INFO_GAP + INFO_MIN_H + FOOT_GAP + FOOT_H)
	var panel_size := Vector2(PAD * 2.0 + BODY_W + GAP + grid_size.x, PAD + HEAD_H + column_h + PAD)
	var pos := _panel_pos(panel_size)
	_panel_rect = Rect2(pos, panel_size)
	var top := pos.y + PAD + HEAD_H
	_body_rect = Rect2(pos.x + PAD, top, BODY_W, column_h)
	_grid_rect = Rect2(_body_rect.end.x + GAP, top, grid_size.x, grid_size.y)
	_close_rect = Rect2(_panel_rect.end.x - PAD - 14.0, pos.y + PAD - 2.0, 14.0, 14.0)
	_hq_rect = Rect2(_close_rect.position.x - 58.0, pos.y + PAD - 4.0, 46.0, 18.0)
	var b := _body_rect.position
	var inner_x := HAND_W + 8.0
	var inner_w := BODY_W - inner_x * 2.0
	_hand_rect = Rect2(b + Vector2(0.0, SLOT_TOP), Vector2(HAND_W, FIGURE_H))
	_off_rect = Rect2(b + Vector2(BODY_W - HAND_W, SLOT_TOP), _hand_rect.size)
	_figure_rect = Rect2(b + Vector2(inner_x, 0.0), Vector2(inner_w, SLOT_TOP + FIGURE_H))
	_drop_hand_rect = Rect2(b + Vector2(0.0, belt_top), Vector2(HAND_W, BELT_H))
	_drop_off_rect = Rect2(b + Vector2(BODY_W - HAND_W, belt_top), Vector2(HAND_W, BELT_H))
	var belt_ids := Weapons.items()
	var count := maxi(belt_ids.size(), 1)
	var belt_w := minf(BELT_CELL_W, (inner_w - 4.0 * float(count - 1)) / float(count))
	var belt_total := belt_w * float(count) + 4.0 * float(count - 1)
	_belt_area = Rect2(b + Vector2(inner_x + floorf((inner_w - belt_total) * 0.5), belt_top), Vector2(belt_total, BELT_H))
	_belt_rects.clear()
	for i in belt_ids.size():
		_belt_rects.append([belt_ids[i], Rect2(_belt_area.position + Vector2(i * (belt_w + 4.0), 0.0), Vector2(belt_w, BELT_H))])
	_mod_area = Rect2(b + Vector2(0.0, mods_top), Vector2(BODY_W, mods_h))
	_part_rects.clear()
	_upgrade_rects.clear()
	var col_w := floorf((BODY_W - PART_COL_GAP) * 0.5)
	for side in 2:
		var list: Array = columns[side]
		for i in list.size():
			var part := String(list[i])
			var row := Rect2(b.x + float(side) * (BODY_W - col_w), b.y + mods_top + float(i) * (PART_H + PART_GAP), col_w, PART_H)
			_part_rects.append([part, row])
			_upgrade_rects.append([part, Rect2(row.end.x - UPGRADE_W - 5.0, row.position.y + 5.0, UPGRADE_W, UPGRADE_H)])
	_status_rect = Rect2(b.x, _body_rect.end.y - STATUS_H, BODY_W, STATUS_H)
	_foot_rect = Rect2(_grid_rect.position.x, _body_rect.end.y - FOOT_H, grid_size.x, FOOT_H)
	var info_top := _grid_rect.end.y + INFO_GAP
	_info_rect = Rect2(_grid_rect.position.x, info_top, grid_size.x, _foot_rect.position.y - FOOT_GAP - info_top)
	if _body_view != null:
		_body_view.position = _figure_rect.position
		_body_view.size = _figure_rect.size


## Reihenfolge der Mod-Zeilen: [linke Spalte, rechte Spalte]. Seit den vier Teilen (Nutzer 2026-10-12) zwei Reihen à zwei.
## Die Seite folgt den Beschriftungen am Cryo-Körper (BodyView.CALLOUTS), damit man ein am Körper angeklicktes Teil auf derselben
## Seite wiederfindet, und innerhalb der Spalte ihrer Höhe (Kopf über Armen, Brust über Beinen) – mit den jetzigen Beschriftungen
## links CHEST, LEGS, rechts HEAD, ARMS: die Brust (Pflicht für alles andere) steht oben links. Teilen die Beschriftungen die Teile
## nicht gleichmäßig auf (je Seite höchstens die Hälfte, aufgerundet), gilt PART_SIDES in der Reihenfolge von Shop.PARTS (links
## CHEST, HEAD, rechts ARMS, LEGS); was dann noch fehlt, kommt in die kürzere Spalte.
static func _part_columns() -> Array:
	var parts: Array = AgentMods.PARTS
	var half := (parts.size() + 1) >> 1
	var sides := {}
	var heights := {}
	for entry: Array in CyberLab.BodyView.CALLOUTS:
		var part := String(entry[0])
		if parts.has(part):
			sides[part] = -1 if int(entry[1]) < 0 else 1
			heights[part] = float(entry[2])
	var left_count := 0
	var right_count := 0
	for part: String in sides:
		if int(sides[part]) < 0:
			left_count += 1
		else:
			right_count += 1
	if left_count > half or right_count > half:
		sides = {}
		heights = {}
	var left: Array = []
	var right: Array = []
	for part: String in parts:
		var side := int(sides.get(part, PART_SIDES.get(part, 0)))
		if side < 0 and left.size() < half:
			left.append(part)
		elif side > 0 and right.size() < half:
			right.append(part)
	for part: String in parts:
		if left.has(part) or right.has(part):
			continue
		if left.size() <= right.size():
			left.append(part)
		else:
			right.append(part)
	# Innerhalb der Spalte: nach der Höhe der Beschriftung, ohne Beschriftung dahinter in der Reihenfolge von Shop.PARTS
	var order := func(a: String, b: String) -> bool:
		var ka := float(heights.get(a, 10.0 + float(parts.find(a))))
		var kb := float(heights.get(b, 10.0 + float(parts.find(b))))
		return ka < kb
	left.sort_custom(order)
	right.sort_custom(order)
	return [left, right]


## Inhalt neu vom Agenten: Belegung des Rasters und die Schnellwahl-Reihenfolge (beides aus agent.gd).
func _sync() -> void:
	if _agent == null or not is_instance_valid(_agent) or not _agent.has_method("inventory_cells"):
		_cells = {}
		_order = []
		return
	_cells = _agent.inventory_cells()
	_order = _agent.carried_weapons()


# ==============================================================================
#  MAUS
# ==============================================================================

## Was liegt unter dem Punkt? [Art, Schlüssel] – Arten: item (Stück im Raster, Schlüssel), cell (leeres Feld), locked (Feld, das
## die Brust noch nicht freigibt), hand, off, belt (Geräte-ID), upgrade / part (Körperteil: Knopf bzw. Zeile), body (Körperteil am
## Cyber-Körper, "" = daneben), status, drop_hand, drop_off, close, panel (sonst im Fenster), outside.
func _hit(pos: Vector2) -> Array:
	if not _panel_rect.has_point(pos):
		return ["outside", ""]
	if _close_rect.grow(3.0).has_point(pos):
		return ["close", ""]
	if _hq_rect.has_point(pos) and _hq_window() != null:
		return ["hq", ""]
	if _grid_rect.has_point(pos):
		var cell := Vector2i(floori((pos.x - _grid_rect.position.x) / CELL), floori((pos.y - _grid_rect.position.y) / CELL))
		var key := _key_at(cell)
		if key != "":
			return ["item", key]
		var grid := _grid()
		return ["cell" if cell.x < grid.x and cell.y < grid.y else "locked", ""]
	if _hand_rect.has_point(pos):
		return ["hand", ""]
	if _off_rect.has_point(pos):
		return ["off", ""]
	if weapon_drops != null:
		if _drop_hand_rect.has_point(pos) and String(_agent.weapon_name) != "":
			return ["drop_hand", ""]
		if _drop_off_rect.has_point(pos) and not _cargo_list().is_empty():
			return ["drop_off", ""]
	for entry: Array in _belt_rects:
		if (entry[1] as Rect2).has_point(pos):
			return ["belt", String(entry[0])]
	if _in_shop() and _mod_area.has_point(pos):
		return ["sell", ""]   # im Pfandhaus liegt das Verkaufsfeld über den Mod-Zeilen
	for entry: Array in _upgrade_rects:   # vor den Zeilen: der Knopf liegt in seiner Zeile
		if _show_upgrades() and (entry[1] as Rect2).has_point(pos):
			return ["upgrade", String(entry[0])]
	for entry: Array in _part_rects:
		if (entry[1] as Rect2).has_point(pos):
			return ["part", String(entry[0])]
	if _status_rect.has_point(pos):
		return ["status", ""]
	if _figure_rect.has_point(pos):
		return ["body", _body_view.part_at(pos - _body_view.position)]
	return ["panel", ""]


## Schlüssel des Stücks, das dieses Feld belegt ("" = frei).
func _key_at(cell: Vector2i) -> String:
	for key: String in _cells:
		var entry: Dictionary = _cells[key]
		if Rect2i(entry["at"], entry["size"]).has_point(cell):
			return key
	return ""


func _gui_input(event: InputEvent) -> void:
	if _agent == null:
		return
	if event is InputEventMouseMotion:
		_mouse = (event as InputEventMouseMotion).position
		_sync()
		if _drag_key == "" and not _press.is_empty() and _mouse.distance_to(_press_pos) >= DRAG_START:
			_begin_drag()
		var hit := _hit(_mouse)
		if _drag_key != "" or String(hit[0]) != _hover_kind or String(hit[1]) != _hover_key:
			_hover_kind = String(hit[0])
			_hover_key = String(hit[1])
			_update_cursor()
			_update_body_hot()
			queue_redraw()
		return
	if not (event is InputEventMouseButton):
		return
	var button := event as InputEventMouseButton
	_mouse = button.position
	_sync()
	if button.button_index == MOUSE_BUTTON_LEFT:
		if button.pressed:
			if _drag_key != "":
				_finish_drag()   # das Loslassen ging verloren (außerhalb des Spielfensters losgelassen)
			else:
				var hit := _hit(button.position)
				if String(hit[0]) == "outside":
					close()   # Klick daneben – auch auf die Waffen-Kachel, von der aus geöffnet wurde
				else:
					_press = hit
					_press_pos = button.position
		else:
			if _drag_key != "":
				_finish_drag()
			elif not _press.is_empty():
				var hit := _hit(button.position)
				if String(hit[0]) == String(_press[0]) and String(hit[1]) == String(_press[1]):
					_click(String(hit[0]), String(hit[1]))
			_press = []
		accept_event()
	elif button.button_index == MOUSE_BUTTON_RIGHT and button.pressed:
		if _drag_key != "":
			_cancel_drag()
		elif not _panel_rect.has_point(button.position):
			close()
		accept_event()
	else:
		accept_event()   # Mausrad & Co.: nicht in die Welt (Kamerazoom) durchreichen


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or key.keycode != KEY_ESCAPE:
		return
	if _drag_key != "":
		_cancel_drag()   # Esc beim Ziehen: das Stück springt zurück, das Fenster bleibt offen
	else:
		close()
	get_viewport().set_input_as_handled()


## Zeiger: Hand über allem, was man anklicken oder ziehen kann.
func _update_cursor() -> void:
	var shape := Control.CURSOR_ARROW
	if _drag_key != "":
		shape = Control.CURSOR_DRAG
	elif _hover_kind in ["item", "hand", "off", "drop_hand", "drop_off", "close", "hq"]:
		shape = Control.CURSOR_POINTING_HAND
	elif _hover_kind == "belt" and combat != null and bool(combat.can_use_medikit(_agent, _hover_key)):
		shape = Control.CURSOR_POINTING_HAND
	elif _hover_kind == "part" or (_hover_kind == "body" and _hover_key != ""):
		shape = Control.CURSOR_POINTING_HAND
	elif _hover_kind == "upgrade" and _hover_key != _surgery_part:
		# Gesperrter Knopf: Verbotszeichen – ein Klick sagt trotzdem, warum. (Das Teil in Operation hat statt des Knopfs den
		# Fortschrittsbalken: normaler Zeiger.)
		shape = Control.CURSOR_POINTING_HAND if _problem(_hover_key) == "" else Control.CURSOR_FORBIDDEN
	if mouse_default_cursor_shape != shape:
		mouse_default_cursor_shape = shape


## Aus dem Drücken wird ein Ziehen: ein Stück im Raster, die Waffe im Platz HAND oder der Koffer im Platz OFF HAND.
func _begin_drag() -> void:
	var kind := String(_press[0])
	var drag := ""
	match kind:
		"item":
			drag = String(_press[1])
		"hand":
			drag = String(_agent.weapon_name)
		"off":
			if not _cargo_list().is_empty():
				drag = CARGO_PREFIX + "0"
	if drag == "":
		return   # Gürtel, Mods, Knöpfe: kein Ziehen, das Loslassen darf noch ein Klick werden
	_press = []
	_drag_key = drag
	_drag_hand = kind == "hand"
	_drag_entry = {}
	_drag_at = null
	var index := _cargo_index(drag)
	if index >= 0 and index < _cargo_list().size():
		_drag_entry = _cargo_list()[index]
	var spare := _spare_index(drag)
	if spare >= 0 and spare < _spare_list().size():
		_drag_entry = _spare_list()[spare]
	if not _drag_hand and index < 0 and spare < 0 and _cells.has(drag):
		_drag_at = (_cells[drag] as Dictionary)["at"]
	_update_cursor()
	queue_redraw()


func _cancel_drag() -> void:
	_drag_key = ""
	_drag_hand = false
	_drag_entry = {}
	_drag_at = null
	_press = []
	_update_cursor()
	queue_redraw()


## Was passiert, wenn das gezogene Stück JETZT bei pos losgelassen wird?
## {"action": move | hand | off | drop | none, "ok": bool, "at": Vector2i (Feld bei move)}
func _drop_plan(pos: Vector2) -> Dictionary:
	var key := _drag_key
	var cargo := key.begins_with(CARGO_PREFIX)
	if not _panel_rect.has_point(pos):
		return {"action": "drop", "ok": _can_drop(key), "at": Inventory.NONE}
	if _grid_rect.has_point(pos):
		# Nur im benutzbaren Raster (Brust): Über gesperrten Feldern rastet die Vorschau am Rand der freien Fläche ein
		var grid := _grid()
		var item_size := _size_of_key(key)
		var at := _snap(pos, item_size, grid)
		return {"action": "move", "ok": Inventory.fits(_cells, item_size, at, key, grid), "at": at}
	if _hand_rect.has_point(pos):
		return {"action": "hand", "ok": not cargo and not _sedated(), "at": Inventory.NONE}
	if _off_rect.has_point(pos):
		return {"action": "off", "ok": cargo and not _sedated(), "at": Inventory.NONE}
	if _in_shop() and _mod_area.has_point(pos):
		# VERKAUFSFELD des Pfandhauses: grün, wenn Pawnshops.sell_problem nichts einzuwenden hat – sonst rot mit Grund
		var why := String(Pawnshops.sell_problem(_agent, key))
		return {"action": "sell", "ok": why == "", "why": why, "at": Inventory.NONE}
	return {"action": "none", "ok": false, "at": Inventory.NONE}


## Linkes oberes Feld für ein Stück, dessen MITTE am Zeiger hängt (wie bei Diablo), in das BENUTZBARE Raster grid geschoben – am
## Rand rastet es ein, statt rot zu werden, nur weil der Zeiger auf der äußersten Spalte oder über gesperrten Feldern liegt.
func _snap(pos: Vector2, item_size: Vector2i, grid: Vector2i) -> Vector2i:
	var rel := (pos - _grid_rect.position) / CELL - Vector2(item_size) * 0.5
	var at := Vector2i(roundi(rel.x), roundi(rel.y))
	at.x = clampi(at.x, 0, maxi(grid.x - item_size.x, 0))
	at.y = clampi(at.y, 0, maxi(grid.y - item_size.y, 0))
	return at


func _finish_drag() -> void:
	var key := _drag_key
	var plan := _drop_plan(_mouse)
	_drag_key = ""
	_drag_hand = false
	_drag_entry = {}
	_drag_at = null
	_press = []
	var ok := bool(plan["ok"])
	match String(plan["action"]):
		"move":
			if ok:
				# Waffe in der Hand OHNE Feld (Sicherheitsnetz im Setter von agent.weapon_name, als das Raster voll war):
				# move_item kennt sie nicht – erst einräumen, dann an die gezeigte Stelle (die Vorschau war grün, Platz ist da).
				# "loadout" sagt dem Ausführer, dass er das darf (dieselbe Bedingung wie bisher; ein fehlgeschlagenes move_item ändert
				# nichts, _cells ist davor und danach dasselbe).
				var loadout := not key.begins_with(CARGO_PREFIX) and not key.begins_with(SPARE_PREFIX) and not _cells.has(key)
				_command(Command.MOVE_ITEM, {"key": key, "cell": plan["at"], "loadout": loadout})
		"hand":
			if ok:
				if key.begins_with(SPARE_PREFIX):
					_take_spare_in_hand(key)
				else:
					_take_in_hand(key)
			elif _sedated():
				_flash_sedated()
		"off":
			if ok:
				_command(Command.CARGO_TO_HAND, _cargo_index(key))
			elif _sedated():
				_flash_sedated()
		"drop":
			if ok:
				_drop_out(key)
				return   # Fenster ist zu
			_flash("CAN'T DROP RIGHT NOW")
		"sell":
			if ok:
				_sell(key)
			else:
				_refuse_sale(String(plan.get("why", "")), _id_of(key))
	_update_cursor()
	queue_redraw()


## Klick ohne Ziehen.
func _click(kind: String, key: String) -> void:
	match kind:
		"item":
			if key.begins_with(CARGO_PREFIX):
				if _sedated():
					_flash_sedated()
				else:
					_command(Command.CARGO_TO_HAND, _cargo_index(key))
			elif key.begins_with(SPARE_PREFIX):
				if Input.is_key_pressed(KEY_CTRL):
					_load_spare(key)
				else:
					_take_spare_in_hand(key)
			else:
				_take_in_hand(key)
		"hand":
			# Wie Rechtsklick auf die Waffen-Kachel: wegstecken bzw. wieder ziehen
			if _sedated():
				_flash_sedated()
			elif String(_agent.weapon_name) != "":
				_command(Command.AGENT_DRAW, not bool(_agent.weapon_drawn))
				play_handling_sound(bool(_agent.weapon_drawn))
		"belt":
			if combat != null and bool(combat.can_use_medikit(_agent, key)):
				_command(Command.MEDIKIT, key)
		"drop_hand":
			# Wie früher der Knopf ABLEGEN: die Waffe in der Hand fällt vor die Füße (weapon_drops.drop_from, mit Restmunition).
			# Das Fenster bleibt offen – nach der Hocke verschwindet sie aus Hand und Raster.
			if _can_drop(String(_agent.weapon_name)):
				_command(Command.DROP_ITEM, {"what": "hand"})
			else:
				_flash("CAN'T DROP RIGHT NOW")
		"drop_off":
			if _can_drop(CARGO_PREFIX + "0"):
				_command(Command.DROP_CARGO, 0)
			else:
				_flash("CAN'T DROP RIGHT NOW")
		"body", "part":
			# Körperteil auswählen: seine Zeile und sein Knopf leuchten, der Körper hebt es hervor (wie im Menü-Labor der Fokus)
			if key != "":
				_selected_part = key
				_update_body_hot()
		"upgrade":
			_selected_part = key
			if key == _surgery_part:
				_update_body_hot()   # der Fortschrittsbalken der laufenden Operation: nur auswählen, kein Kauf, kein Fehlerton
			else:
				_upgrade(key)
		"sell":
			_flash("SELL TO THE PAWNSHOP", "Drag a weapon picked up in the field from the grid (or from HAND) onto this field – the "
				+ "pawnshop pays %d %% of the shop price. " % roundi(Pawnshops.SELL_SHARE * 100.0) + _sale_terms(), COL_PAWN)
		"close":
			close()
			return
		"hq":
			# EIGENES HQ: das HQ-Fenster für diesen Agenten (es schließt das Inventar selbst)
			var agent = _agent
			var window := _hq_window()
			if window != null:
				window.call("open", agent)
			return
	queue_redraw()


## Waffe in die Hand nehmen und ziehen – wie früher eine Wahl im Waffenmenü, mit der Ansage der Waffe. Nicht während einer
## Operation (Nutzer 2026-10-12: „in der Zeit kann ich den Agent nicht steuern“): Umräumen im Raster geht, die Hand bleibt, wie sie ist.
func _take_in_hand(weapon_id: String) -> void:
	if _agent == null or not Weapons.has(weapon_id) or Weapons.is_item(weapon_id):
		return
	if _sedated():
		_flash_sedated()
		return
	_hand_sound(_command(Command.TAKE_IN_HAND, weapon_id))


## Ton nach einem Griff in die Hand (Ergebnis von TAKE_IN_HAND/TAKE_SPARE, verbs_agent._hand): gewechselt – Ansage der Waffe; nur
## gezogen – Zieh-Geräusch.
func _hand_sound(result: Dictionary) -> void:
	match String(result.get("sound", "")):
		"select":
			play_select_sound(String(result.get("weapon", "")))
		"draw":
			play_handling_sound(true)


## Aus dem Fenster gezogen: ablegen (Hocke, vor die Füße – weapon_drops), Fenster zu. Die Waffe in der Hand geht in drop_weapon
## den Weg von drop_from (Hand leer, weggesteckt).
func _drop_out(key: String) -> void:
	if key.begins_with(CARGO_PREFIX):
		_command(Command.DROP_ITEM, {"what": "cargo", "index": _cargo_index(key)})
	elif key.begins_with(SPARE_PREFIX):
		_command(Command.DROP_ITEM, {"what": "spare", "index": _spare_index(key)})
	else:
		_command(Command.DROP_ITEM, {"what": "weapon", "key": key})
	close()


## KLICK AUF EIN ZWEITSTÜCK: genau dieses Stück in die Hand – es tauscht mit der ersten Waffe seiner Art Feld, Munition und Tag
## (weapon_drops.swap_in_spare), dann wie jede Wahl (_take_in_hand). Sonst griffe er zur ersten, auch wenn die leer ist.
func _take_spare_in_hand(key: String) -> void:
	if _sedated():
		_flash_sedated()
		return
	_hand_sound(_command(Command.TAKE_SPARE, _spare_index(key)))


## STRG+KLICK AUF EIN ZWEITSTÜCK: seine Munition in die Waffe derselben Art laden, das Stück verschwindet (wie Strg+Klick auf eine
## Waffe am Boden – weapon_drops.handle_click). Eine Missionswaffe (Tag) wird nie eingeschmolzen (agent.merge_spare: -1), eine Waffe
## ohne Munition (MD-9: full_ammo 0) auch nicht – es gäbe nichts zu laden, nur das Stück wäre weg.
func _load_spare(key: String) -> void:
	var weapon_id := _id_of(key)
	if not _agent.has_method("merge_spare"):
		return
	if WeaponStats.full_ammo(weapon_id) <= 0:
		_flash("NOTHING TO LOAD", "This weapon has no ammo – it stays a weapon of its own.", COL_NO_FIT)
		return
	var rounds := int(_command(Command.LOAD_SPARE, _spare_index(key)).get("rounds", -1))
	if rounds < 0:
		_flash("CAN'T LOAD THIS ONE", "A mission item stays a weapon of its own.", COL_NO_FIT)
		return
	_flash("%s  +%d AMMO" % [Weapons.display_name(weapon_id).to_upper(), rounds], "Its ammo went into the other %s; the empty one is gone."
		% Weapons.display_name(weapon_id), COL_TITLE)


## Kann er gerade etwas hinlegen? Lebend, auf den Beinen, nicht im Fahrzeug, nicht schon in der Hocke (sonst lehnt weapon_drops
## ohnehin ab – hier, damit die Vorschau rot statt orange wird).
func _can_put_down() -> bool:
	return _agent.is_alive() and not bool(_agent.is_down) and _agent.in_vehicle == null and float(_agent.place_down) <= 0.0


func _can_drop(key: String) -> bool:
	if weapon_drops == null or key == "" or not _can_put_down():
		return false
	if key.begins_with(CARGO_PREFIX):
		var index := _cargo_index(key)
		return index >= 0 and index < _cargo_list().size()
	if key.begins_with(SPARE_PREFIX):
		var spare := _spare_index(key)
		return spare >= 0 and spare < _spare_list().size()
	return key == String(_agent.weapon_name) or (bool(_agent.loadout_limited) and _agent.loadout.has(key))


## VERKAUFEN (aufs Verkaufsfeld gezogen): Pawnshops.sell nimmt genau dieses Stück heraus und bucht den Erlös – Ton weapon_solid, Meldung
## mit Betrag und wann er ausgezahlt wird; abgelehnt: weapon_sell und Grund (_refuse_sale).
func _sell(key: String) -> void:
	var weapon_id := _id_of(key)
	var credit := Pawnshops.sell_price(weapon_id)
	var sold := _command(Command.SELL, key)
	var why := "" if bool(sold.get("ok", false)) else String(sold.get("why", "?"))
	if why != "":
		_refuse_sale(why, weapon_id)
		return
	HoloSounds.play(HoloSounds.WEAPON_SOLID)
	_refresh_lab()   # Guthaben sofort (im Kassenbuch bzw. im Profil)
	_flash("%s SOLD  ·  %s" % [Weapons.display_name(weapon_id).to_upper(), Pawnshops.amount_text(credit)], _sale_terms(), COL_PAWN)


## Befehl des lokalen Spielers für den Agenten dieses Fensters (Multiplayer Stufe 0, 2026-11-17) – Ausführer verbs_agent.gd.
func _command(verb: int, arg = null) -> Dictionary:
	var cmd = Command.make(Squads.LOCAL_PLAYER, verb, [_agent])
	cmd.arg = arg
	return VerbsAgent.run(cmd)


## Wann der Erlös ausgezahlt wird: in einer Mission erst beim Sieg (Kassenbuch), sonst sofort
func _sale_terms() -> String:
	if CyberLabs.mission_open():
		return "Paid out when the mission is won – a failed mission loses the sale."
	return "Paid out at once – added to your credits."


## Ablehnung eines Verkaufs: weapon_sell wie beim Labor, der Grund in der Infozeile
func _refuse_sale(why: String, weapon_id: String) -> void:
	HoloSounds.play(HoloSounds.WEAPON_SELL)
	var detail := why
	match why:
		Pawnshops.ERR_NOT_IN_SHOP:
			detail = "Weapons can only be sold inside a PAWNSHOP (gold coin on the minimap). " + _shop_sentence()
		Pawnshops.ERR_MISSION_ITEM:
			detail = "Mission items stay with the agent – the mission needs them."
		Pawnshops.ERR_BELT:
			detail = "Belt gear isn't bought here – the pawnshop only takes weapons."
		Pawnshops.ERR_LOANED:
			detail = "This agent carries the mission's catalogue kit – it is on loan, not his to sell."
		Pawnshops.ERR_ISSUED:
			detail = "Issued at the mission start – the pawnshop only buys weapons your agents picked up in the field."
		Pawnshops.ERR_NO_PROFILE:
			detail = "Sales are booked on your user profile – choose a user in the main menu. Not in editor test runs."
		Pawnshops.ERR_DOWN:
			detail = "Not while the agent is down."
		Pawnshops.ERR_SURGERY:
			detail = "Not while the agent is on the operating table."
		Pawnshops.ERR_BUSY:
			detail = "Not in a lift or a vehicle – step out first."
		Pawnshops.ERR_MISSION_OVER:
			detail = "The mission is over – nothing is bought or sold any more."
		Pawnshops.ERR_SAVE:
			detail = "The profile could not be saved – nothing was sold."
		Pawnshops.ERR_NOTHING:
			detail = "The pawnshop has no use for %s." % (Weapons.display_name(weapon_id) if weapon_id != "" else "this")
	_flash(why, detail, COL_NO_FIT)


## Steht er gerade in einem Pfandhaus? (Verkaufsfeld statt Mod-Zeilen)
func _in_shop() -> bool:
	return _shop_code != ""


## „Nearest PAWNSHOP: BLDG 3F9A, 140 m away.“ – bzw. dass er in einem steht oder es keins gibt
func _shop_sentence() -> String:
	if _shop_code != "":
		return "This is one: BLDG %s." % _shop_code
	if _shop_near_distance < 0.0:
		return "There is none in this city."
	return "Nearest PAWNSHOP: BLDG %s, %d m away." % [_shop_near_code, maxi(roundi(_shop_near_distance / 10.0) * 10, 10)]


## Hinweis der Infozeile über einem Stück im Pfandhaus: „SELL 1,750 CR“ bzw. der Grund, warum es nicht geht
func _sell_hint(key: String) -> String:
	var why := String(Pawnshops.sell_problem(_agent, key))
	if why != "":
		return why
	return "SELL " + Kit.credits_text(Pawnshops.sell_price(_id_of(key)))


## Kurze Meldung in der Infozeile. Ohne Erklärung die zum Ablegen (die älteste Meldung des Fensters).
func _flash(text: String, detail := "", color := COL_DROP) -> void:
	_notice = text
	_notice_text = detail if detail != "" else "Not while in a vehicle, knocked down or already crouching to put something down."
	_notice_color = color
	_notice_credits = false
	_notice_until = Time.get_ticks_msec() + NOTICE_MS
	queue_redraw()


# ==============================================================================
#  CYBER LAB (linke Spalte)
# ==============================================================================

## Cyber-Körper zeigen – nur bei offenem Fenster: Er läuft (Herzschlag, Abtaststreifen, Leuchten) nur, solange er da ist.
func _apply_body() -> void:
	var showing := visible and _agent != null and is_instance_valid(_agent)
	_body_view.visible = showing
	_body_view.set_process(showing)
	_update_body_hot()
	_shown_mark = ""
	queue_redraw()


## Stufen des Agenten an den Körper geben – nur bei einer Änderung. Steigt dabei die Stufe des Teils aus einer Operation bzw. einem
## Kauf (_surge_part), materialisiert es (surge VOR dem Setzen der Stufen, wie im Menü-Labor) und die Infozeile meldet den Einbau;
## sonst springt das Bild (Fenster für einen anderen Agenten geöffnet). Beim ersten Setzen nach dem Öffnen (_body_levels leer) nie:
## Da steht nur, was er schon hat.
func _refresh_body() -> void:
	if _agent == null or not is_instance_valid(_agent):
		return
	var levels := AgentMods.normalize(_mods())
	if levels == _body_levels:
		return
	if _surge_part != "" and not _body_levels.is_empty() \
			and AgentMods.level(levels, _surge_part) > AgentMods.level(_body_levels, _surge_part):
		_body_view.surge(_surge_part)
		_announce_installed(_surge_part, AgentMods.level(levels, _surge_part))
		_surge_part = ""
	_body_levels = levels
	_body_view.levels = levels


## Hervorhebung am Körper: das Teil unter der Maus (Körper, Zeile, Knopf), sonst das Teil in Operation (es leuchtet, solange sie
## läuft), sonst das angeklickte.
func _update_body_hot() -> void:
	if _body_view == null:
		return
	var hot := _selected_part
	if _surgery_part != "":
		hot = _surgery_part
	if _drag_key == "" and _hover_kind in ["body", "part", "upgrade"] and _hover_key != "":
		hot = _hover_key
	if _agent == null:
		hot = ""
	if _body_view.hot != hot:
		_body_view.hot = hot


# --- Operation und Raster des Agenten (agent.gd: begin_surgery, in_surgery, surgery_info, grid_size) -------------------------

## Benutzbares Raster des Agenten (agent.grid_size: nach der Brust-Stufe 8 x 4 … 10 x 8). Ohne die Methode (andere Figur, ältere
## Fassung) dieselbe Rechnung aus seinen Stufen. Nie größer als das gezeichnete 10 x 8.
func _grid() -> Vector2i:
	var grid := Inventory.FULL
	if _agent != null and is_instance_valid(_agent):
		if _agent.has_method("grid_size"):
			var value: Variant = _agent.grid_size()
			if value is Vector2i:
				grid = value
		else:
			grid = Inventory.grid_for(AgentMods.level(_mods(), CHEST))
	return Vector2i(clampi(grid.x, 1, Inventory.COLS), clampi(grid.y, 1, Inventory.ROWS))


## Die laufende Operation des Agenten: {"part", "level", "left", "total"} – {} = keine (oder agent.gd ohne Operationen).
func _surgery() -> Dictionary:
	if _agent == null or not is_instance_valid(_agent) or not _agent.has_method("surgery_info"):
		return {}
	if _agent.has_method("in_surgery") and not bool(_agent.in_surgery()):
		return {}
	var info: Variant = _agent.surgery_info()
	if not (info is Dictionary) or String((info as Dictionary).get("part", "")) == "":
		return {}
	return info


## Liegt er gerade auf dem Tisch? Dann nimmt er nichts in die Hand (Nutzer 2026-10-12: „in der Zeit kann ich den Agent nicht steuern“).
func _sedated() -> bool:
	return not _surgery().is_empty()


## Restzeit der Operation als m:ss – "" = keine.
func _surgery_clock() -> String:
	var info := _surgery()
	return "" if info.is_empty() else _clock(float(info.get("left", 0.0)))


## Fortschritt der Operation 0..1 (info aus _surgery).
func _surgery_progress(info: Dictionary) -> float:
	var total := float(info.get("total", 0.0))
	if total <= 0.0:
		total = _surgery_total()
	return clampf(1.0 - float(info.get("left", 0.0)) / maxf(total, 0.01), 0.0, 1.0)


## Dauer einer Operation (s): CyberLabs.SURGERY_SECONDS – über die Konstantenliste gelesen, damit das Fenster auch mit einer Fassung
## von cyber_labs.gd ohne die Konstante übersetzt.
static func _surgery_total() -> float:
	var script: Script = CyberLabs
	var value: Variant = script.get_script_constant_map().get("SURGERY_SECONDS", SURGERY_FALLBACK)
	return float(value) if value is float or value is int else SURGERY_FALLBACK


## Sekunden als m:ss ("2:00", "0:07"); aufgerundet – die Anzeige erreicht 0:00 erst, wenn es so weit ist.
static func _clock(seconds: float) -> String:
	var s := maxi(ceili(seconds), 0)
	return "%d:%02d" % [floori(float(s) / 60.0), s % 60]


## Operation neu ansehen (Signal surgery_changed, jede Änderung am Agenten, alle LAB_POLL s): Teil und Zielstufe merken, das Teil
## am Körper leuchten lassen und für das Ende vormerken (_surge_part: materialisieren, sobald seine Stufe am Agenten steigt).
func _refresh_surgery() -> void:
	var info := _surgery()
	var part := String(info.get("part", ""))
	var level := int(info.get("level", 0))
	if part == _surgery_part and level == _surgery_level:
		return
	_surgery_part = part
	_surgery_level = level
	if part != "":
		_surge_part = part
	_update_body_hot()
	_update_cursor()
	_shown_mark = ""
	queue_redraw()


## Ende einer Operation bei offenem Fenster (bzw. ein sofortiger Einbau): Ton, Meldung mit der neuen Wirkung – bei der Brust auch das
## größere Raster.
func _announce_installed(part: String, level: int) -> void:
	HoloSounds.play(HoloSounds.CYRO_OUT)
	var detail := _part_effect_text(part, level)   # „8×6“ wie in der Zeile, nicht „8X6“ (Integration 2026-10-12)
	if part == CHEST:
		var grid := _grid()
		detail += "  ·  Inventory now %d×%d" % [grid.x, grid.y]
	_flash("%s LEVEL %d INSTALLED" % [AgentMods.title(part), level], detail + ".  In effect now – the agent is back on his feet.",
		COL_FIT)


## Meldung „betäubt“: Hand und Koffer bleiben, wie sie sind, solange er operiert wird.
func _flash_sedated() -> void:
	_flash("AGENT SEDATED", "Surgery in progress (%s left) – he can't take or holster anything until it is done. Moving items in the grid works."
		% _surgery_clock(), COL_NO_FIT)


## Labor-Zustand neu fragen (alle LAB_POLL s, nach jedem Signal des Agenten, nach einem Kauf): steht er in einem Cyber Lab,
## wie weit ist sonst das nächste, Guthaben, und was jeder Knopf gerade darf. Gezeichnet wird nur bei einer Änderung.
func _refresh_lab() -> void:
	_lab_wait = LAB_POLL
	if _agent == null or not is_instance_valid(_agent):
		return
	_has_profile = Profiles.enabled()
	_credits = CyberLabs.credits()
	_lab_code = ""
	_scientists = 0
	_near_code = ""
	_near_distance = -1.0
	_lab_dark = false
	var lab: Variant = CyberLabs.lab_of(_agent)
	if lab != null:
		_lab_code = _entry_code(lab)
		_scientists = CyberLabs.scientists_in(lab)
		_lab_dark = not CyberLabs.lab_powered(lab)
	elif _agent is Node3D and (_agent as Node3D).is_inside_tree():
		var near: Dictionary = CyberLabs.nearest((_agent as Node3D).global_position)
		if not near.is_empty():
			_near_code = String(near.get("code", ""))
			_near_distance = maxf(float(near.get("distance", 0.0)), 0.0)
	# PFANDHAUS (Nutzer 2026-10-13): drinnen das Verkaufsfeld, sonst wie weit das nächste ist (Erklärung der Statuszeile)
	_shop_code = ""
	_shop_near_code = ""
	_shop_near_distance = -1.0
	var shop: Variant = Pawnshops.shop_of(_agent)
	if shop != null:
		_shop_code = _entry_code(shop)
	elif _agent is Node3D and (_agent as Node3D).is_inside_tree():
		var near_shop: Dictionary = Pawnshops.nearest((_agent as Node3D).global_position)
		if not near_shop.is_empty():
			_shop_near_code = String(near_shop.get("code", ""))
			_shop_near_distance = maxf(float(near_shop.get("distance", 0.0)), 0.0)
	_chest_booked = _booked_level(CHEST)
	var sedated := _sedated()
	var mark := "%d/%s/%s/%d/%d/%d/%s/%d" % [_credits, _lab_code, _near_code, _near_meters(), _chest_booked, _scientists, _shop_code,
		int(_lab_dark)]
	for part: String in AgentMods.PARTS:
		var why := String(CyberLabs.upgrade_problem(_agent, part))
		# Dieselben Regeln noch einmal selbst (eine ältere cyber_labs.gd kennt sie nicht, und ein freier Knopf darf nie einen Kauf
		# auslösen, den das Fenster als gesperrt zeigt): eine Operation zur Zeit, ohne Brust kein anderes Teil
		if why == "" and sedated:
			why = WHY_SURGERY
		elif why == "" and _needs_chest(part):
			why = WHY_CHEST
		_problems[part] = why
		mark += "/" + why
		# Editor-Testlauf: Profiles.enabled() kann ja sagen, cyber_labs erkennt ihn aber am Trupp – dann gilt auch hier NO PROFILE
		if WHY_NO_PROFILE.has(why):
			_has_profile = false
	mark += "/%d" % int(_has_profile)
	if mark != _lab_mark:
		_lab_mark = mark
		_update_cursor()   # ein Knopf unter der Maus kann frei oder gesperrt geworden sein
		queue_redraw()


## Kennung eines Gebäudes aus building_interiors (Entry) – dieselbe wie BuildingInteriors.building_code ("3F9A").
func _entry_code(entry: Variant) -> String:
	if not (entry is Object):
		return "----"
	var body: Variant = (entry as Object).get("body")
	if body is Node3D and is_instance_valid(body) and (body as Node3D).is_inside_tree():
		return Names.building_id((body as Node3D).global_position)
	return "----"


## Abstand zum nächsten Cyber Lab in ganzen 10 m – fürs Auge genug, und die Zeile springt beim Gehen nicht jedes Viertel.
func _near_meters() -> int:
	if _near_distance < 0.0:
		return -1
	return maxi(roundi(_near_distance / 10.0) * 10, 10)


func _problem(part: String) -> String:
	return String(_problems.get(part, ""))


## Fehlen für dieses Teil Wissenschaftler im Labor (Grund aus CyberLabs.upgrade_problem)?
func _short_of_scientists(part: String) -> bool:
	return _problem(part).begins_with(WHY_SCIENTISTS)


## So viele Wissenschaftler braucht die NÄCHSTE Stufe dieses Teils (die gebuchte Stufe + 1, wie in upgrade_problem)
func _scientists_needed(part: String) -> int:
	return CyberLabs.scientists_required(_booked_level(part) + 1)


## „3 SCIENTISTS“ / „1 SCIENTIST“
static func _scientists_text(count: int) -> String:
	return "%d %s" % [count, "SCIENTIST" if count == 1 else "SCIENTISTS"]


## Satz für Infozeile und Ablehnung: „Level 3 needs 3 scientists in the lab (2 here). Bring persuaded scientists along – they
## count too.“ Sind welche in der Pause (Nutzer 2026-10-13: Wissenschaftler essen in der Noodle Bar), steht es in der Klammer:
## „(1 here · 1 at lunch)“ – sie kommen wieder.
func _scientists_sentence(part: String) -> String:
	var level := _booked_level(part) + 1
	var need := _scientists_needed(part)
	var away := ""
	var lab: Variant = CyberLabs.lab_of(_agent) if _agent != null and is_instance_valid(_agent) else null
	if lab != null:
		away = CyberLabs.away_text(CyberLabs.scientists_away(lab)).to_lower()
	return "Level %d needs %s in the lab (%d here%s). Bring persuaded scientists along – they count too." % [level,
		_scientists_text(need).to_lower(), _scientists, away]


## Gebuchte Stufe eines Teils: die höhere aus Profil + Kassenbuch der Mission (CyberLabs.level_of – gekauft, auch während der
## Operation; in einer Mission erst vorläufig, Nutzer 2026-10-12) und Agent (eingebaut; ohne Profil die einzige Quelle). Für
## die Brust-Regel – „ohne Brust“ heißt: auch keine gekauft. Dieselbe Stufe, mit der upgrade_problem rechnet.
func _booked_level(part: String) -> int:
	var level := AgentMods.level(_mods(), part)
	if CyberLabs.has_profile(_agent):   # nicht im Editor-Testlauf: dort trägt der Agent keine Stufen aus dem Profil
		var slot := CyberLabs.profile_slot(_agent)
		if slot >= 0:
			level = maxi(level, CyberLabs.level_of(slot, part))
	return level


## Braucht dieses Teil erst eine Brust? (Nutzer 2026-10-12: „Brust ist immer Pflicht, sonst kann man nichts anbauen“.) Arme, Kopf und
## Beine, solange keine Brust gebucht ist und das Teil noch nicht ausgereizt ist – schon eingebaute Stufen bleiben (Bestandsschutz),
## nur ein neuer Kauf braucht sie.
func _needs_chest(part: String) -> bool:
	return part != CHEST and _chest_booked <= 0 and AgentMods.level(_mods(), part) < AgentMods.MAX_LEVEL


## Teil, dessen nächste Stufenmarke blinkt: unter der Maus (Körper, Zeile, Knopf) oder angeklickt – und JETZT kaufbar.
func _blink_part() -> String:
	if _drag_key != "" or _agent == null:
		return ""
	var part := _selected_part
	if _hover_kind in ["body", "part", "upgrade"] and _hover_key != "":
		part = _hover_key
	if part == "" or _problem(part) != "" or AgentMods.level(_mods(), part) >= AgentMods.MAX_LEVEL:
		return ""
	return part


## UPGRADE geklickt: kaufen und operieren. CyberLabs.upgrade kauft (in einer Mission vorläufig, sonst im Profil) und legt den Agenten auf den Tisch
## (agent.begin_surgery, 120 s betäubt); die Stufe wirkt erst danach (install_mod) – dann materialisiert das Teil (_refresh_body).
## Ton cyro_in, Meldung „SURGERY STARTED – 2:00 – AGENT SEDATED“; bei einer Ablehnung weapon_sell und der Grund in der Infozeile.
func _upgrade(part: String) -> void:
	if _agent == null or not is_instance_valid(_agent):
		return
	if _problem(part) == WHY_SURGERY or _problem(part) == WHY_CHEST:
		_refuse(_problem(part), part)   # die eigene Prüfung des Fensters (_refresh_lab) – ohne sie bucht keine ältere cyber_labs.gd
		return
	var before := AgentMods.level(_mods(), part)
	var cost := Shop.mod_cost(before + 1)
	# Baut eine ältere cyber_labs.gd sofort ein, meldet install_mod inventory_changed noch IN upgrade – _refresh_body materialisiert dann
	_surge_part = part
	var bought := _command(Command.UPGRADE, part)
	var why := "" if bool(bought.get("ok", false)) else String(bought.get("why", "?"))
	if why != "":
		_surge_part = ""
		_refuse(why, part)
		return
	HoloSounds.play(HoloSounds.CYRO_IN)
	_refresh_surgery()
	_refresh_body()   # falls kein Signal kam
	_refresh_lab()
	if _surgery_part != part:
		return   # sofort eingebaut (ohne Operation): _announce_installed hat schon gemeldet
	var level := _surgery_level if _surgery_level > 0 else before + 1
	var total := float(_surgery().get("total", 0.0))
	if total <= 0.0:
		total = _surgery_total()
	_flash("SURGERY STARTED – %s – AGENT SEDATED" % _clock(total),
		"%s level %d: %s  ·  %s  ·  Takes effect when the surgery is done; until then he can't be controlled."
		% [AgentMods.title(part), level, _part_effect_text(part, level), Kit.credits_text(-cost)], COL_SURGERY)


## Ablehnung: weapon_sell wie im Menü-Labor, der Grund in der Infozeile (bei zu wenig Guthaben blinkt die Zahl rot).
func _refuse(why: String, part: String) -> void:
	HoloSounds.play(HoloSounds.WEAPON_SELL)
	var title := AgentMods.title(part)
	var head := why
	var detail := why
	var level := AgentMods.level(_mods(), part)
	if why == WHY_NOT_IN_LAB:
		head = "NOT IN A CYBER LAB"
		detail = "Body mods can only be bought and installed inside a CYBER LAB building. " + _nearest_sentence()
	elif WHY_NO_PROFILE.has(why):
		head = "NO PROFILE"
		detail = "Upgrades are booked on your user profile – choose a user in the main menu. Not in editor test runs."
	elif WHY_MAX.has(why):
		head = "%s IS FULLY UPGRADED" % title
		detail = "Level %d of %d: %s" % [level, AgentMods.MAX_LEVEL, _part_effect_text(part, level)]
	elif why == WHY_CREDITS:
		var cost := Shop.mod_cost(level + 1)
		head = "NOT ENOUGH CREDITS"
		detail = "%s level %d costs %s – %s short." % [title, level + 1, Kit.credits_text(cost),
			Kit.credits_text(maxi(cost - _credits, 0))]
	elif why == WHY_DOWN:
		detail = "Not while the agent is down."
	elif why == WHY_SAVE:
		detail = "The profile could not be saved – nothing was charged."
	elif why == WHY_SURGERY:
		head = "SURGERY IN PROGRESS"
		detail = "One part at a time – wait until the current surgery is done."
		if _surgery_part != "":
			detail = "One part at a time: %s level %d is being installed, %s left." % [AgentMods.title(_surgery_part),
				_surgery_level, _surgery_clock()]
	elif why == WHY_CHEST:
		head = "INSTALL A CHEST FIRST"
		detail = "Arms, head and legs are mounted on the chest frame – buy a CHEST upgrade first."
	elif why == WHY_NO_POWER:
		head = "NO POWER"
		detail = "The lab is dark – its power box or the block's power distributor is off or destroyed. No surgery until it is repaired (right-click the box)."
	elif why.begins_with(WHY_SCIENTISTS):
		_scientists = CyberLabs.scientists_here(_agent)   # der Kauf hat eben frisch gezählt – der Satz soll dieselbe Zahl nennen
		head = "NEEDS " + _scientists_text(_scientists_needed(part))
		detail = _scientists_sentence(part)
	_flash(head, detail, COL_NO_FIT)
	_notice_credits = why == WHY_CREDITS


## „Nearest: BLDG 3F9A, 140 m away.“ – bzw. dass es in dieser Stadt keins gibt
func _nearest_sentence() -> String:
	if _lab_code != "":
		return "This is one: BLDG %s." % _lab_code
	if _near_distance < 0.0:
		return "There is none in this city."
	return "Nearest: BLDG %s, %d m away." % [_near_code, _near_meters()]


# ==============================================================================
#  STÜCKE
# ==============================================================================

func _cargo_list() -> Array:
	var carried: Variant = _agent.get("cargo")
	return carried if carried is Array else []


func _cargo_index(key: String) -> int:
	if not key.begins_with(CARGO_PREFIX):
		return -1
	return key.substr(CARGO_PREFIX.length()).to_int()


## Zweitstücke des Agenten (agent.spares; ältere agent.gd: keine).
func _spare_list() -> Array:
	var list: Variant = _agent.get("spares") if _agent != null and is_instance_valid(_agent) else null
	return list if list is Array else []


func _spare_index(key: String) -> int:
	if not key.begins_with(SPARE_PREFIX):
		return -1
	return key.substr(SPARE_PREFIX.length()).to_int()


## Eintrag eines Zweitstücks ({} = keins).
func _spare_entry(key: String) -> Dictionary:
	var index := _spare_index(key)
	var list := _spare_list()
	if index < 0 or index >= list.size():
		return {}
	return list[index]


## Kennung hinter einem Rasterschlüssel: die Waffe selbst bzw. die Koffer-Kennung aus agent.cargo bzw. die Art eines Zweitstücks.
func _id_of(key: String) -> String:
	if key.begins_with(SPARE_PREFIX):
		return String(_spare_entry(key).get("id", ""))
	if not key.begins_with(CARGO_PREFIX):
		return key
	var index := _cargo_index(key)
	var carried := _cargo_list()
	if index < 0 or index >= carried.size():
		return ""
	return String((carried[index] as Dictionary).get("id", ""))


func _size_of_key(key: String) -> Vector2i:
	if _cells.has(key):
		return (_cells[key] as Dictionary)["size"]
	return Inventory.size_of(_id_of(key))


func _belt_count(item_id: String) -> int:
	if combat != null:
		return int(combat.item_count(_agent, item_id))
	if not _agent.carries(item_id):
		return 0
	return int(_agent.ammo.get(item_id, WeaponStats.full_ammo(item_id)))


func _weight() -> float:
	if _agent.has_method("carried_weight"):
		return float(_agent.carried_weight())
	var total := 0.0
	for key: String in _cells:
		total += Inventory.weight_of(_id_of(key))
	return total


func _mods() -> Dictionary:
	var mods: Variant = _agent.get("mods")
	return mods if mods is Dictionary else {}


# ==============================================================================
#  ZEICHNEN
# ==============================================================================

func _draw() -> void:
	if _agent == null or not is_instance_valid(_agent):
		return
	_sync()
	var font := get_theme_default_font()
	var plan := _drop_plan(_mouse) if _drag_key != "" else {}
	draw_rect(Rect2(Vector2.ZERO, size), COL_DIM)
	draw_style_box(_panel_style, _panel_rect)
	_draw_header(font)
	_draw_body(font, plan)
	_draw_grid(font, plan)
	_draw_info(font)
	_draw_foot(font)


## Deckschicht über dem Cyber-Körper (siehe Kopf – Kinder liegen über dem _draw des Fensters): die Abtastlinie einer laufenden
## Operation und das gezogene Stück.
func _draw_overlay() -> void:
	if _agent == null or not is_instance_valid(_agent):
		return
	var font := get_theme_default_font()
	if _surgery_part != "":
		_draw_surgery_scan(_overlay, font)
	if _drag_key != "":
		_draw_drag(_overlay, font, _drop_plan(_mouse))


## OPERATION über dem Körper: eine Abtastlinie mit kurzer Schleppe läuft von Kopf bis Fuß (das Labor „arbeitet“ am Agenten), unten
## ein Fortschrittsstreifen über die ganze Breite und rechts darüber die Restzeit. Links unten bleibt die Kennung frei.
func _draw_surgery_scan(ci: CanvasItem, font: Font) -> void:
	var info := _surgery()
	if info.is_empty():
		return
	var r := _figure_rect.grow(-1.0)
	var k := fmod(float(Time.get_ticks_msec()) / 1000.0 / SURGERY_SWEEP, 1.0)
	var y := r.position.y + k * r.size.y
	var trail_top := maxf(y - SURGERY_TRAIL, r.position.y)
	if y - trail_top > 0.5:
		var trail := PackedVector2Array([Vector2(r.position.x, trail_top), Vector2(r.end.x, trail_top), Vector2(r.end.x, y),
			Vector2(r.position.x, y)])
		var clear := Color(COL_SURGERY, 0.0)
		var lit := Color(COL_SURGERY, 0.1)
		ci.draw_polygon(trail, PackedColorArray([clear, clear, lit, lit]))
	ci.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), Color(COL_SURGERY, 0.6), 1.0)
	var strip := Rect2(r.position.x, r.end.y - 3.0, r.size.x, 3.0)
	ci.draw_rect(strip, Color(0.0, 0.0, 0.0, 0.65))
	ci.draw_rect(Rect2(strip.position, Vector2(strip.size.x * _surgery_progress(info), strip.size.y)), COL_SURGERY)
	var label := "SURGERY  %s" % _clock(float(info.get("left", 0.0)))
	var at := Vector2(r.position.x, r.end.y - 7.0)
	ci.draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 5.0, 9, 3, Color(0.0, 0.0, 0.0, 0.85))
	ci.draw_string(font, at, label, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x - 5.0, 9, COL_SURGERY)


## Das HQ-Fenster neben dem Inventar (hud.hq_window) – null ohne
func _hq_window() -> Control:
	var hud := get_parent()
	var window: Variant = hud.get("hq_window") if hud != null else null
	return window if window is Control and is_instance_valid(window) else null


func _draw_header(font: Font) -> void:
	var p := _panel_rect.position
	draw_string(font, p + Vector2(PAD, PAD + 13.0), "AGENT %d  ·  INVENTORY" % int(_agent.number),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 15, COL_TITLE)
	draw_string(font, p + Vector2(PAD, PAD + 29.0), HINT_SHOP if _in_shop() else HINT_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 10,
		COL_HINT)
	# Knopf HQ (eigenes Hauptquartier, ui/hq_window.gd) – nur, wenn es das Fenster gibt
	if _hq_window() != null:
		var hq_lit := _hover_kind == "hq" and _drag_key == ""
		draw_rect(_hq_rect, Color(COL_GOLD, 0.16 if hq_lit else 0.07))
		draw_rect(_hq_rect, COL_GOLD if hq_lit else Color(COL_GOLD, 0.6), false, 1.0)
		draw_string(font, _hq_rect.position + Vector2(0.0, 13.0), "HQ", HORIZONTAL_ALIGNMENT_CENTER, _hq_rect.size.x, 11,
			Color.WHITE if hq_lit else COL_GOLD)
	# Schließen-Kreuz
	var lit := _hover_kind == "close" and _drag_key == ""
	var c := _close_rect.grow(-3.0)
	var col := Color.WHITE if lit else COL_HINT
	draw_line(c.position, c.end, col, 1.5)
	draw_line(Vector2(c.end.x, c.position.y), Vector2(c.position.x, c.end.y), col, 1.5)


# --- Körper ------------------------------------------------------------------------------------------------------------------

func _draw_body(font: Font, plan: Dictionary) -> void:
	_caption(font, "HAND", Rect2(_hand_rect.position.x, _body_rect.position.y, _hand_rect.size.x, SLOT_TOP - 2.0))
	_caption(font, "OFF HAND", Rect2(_off_rect.position.x, _body_rect.position.y, _off_rect.size.x, SLOT_TOP - 2.0))
	_draw_slot(_hand_rect, _slot_edge("hand", plan))
	_draw_slot(_off_rect, _slot_edge("off", plan))
	_draw_hand(font)
	_draw_off_hand(font)
	_draw_cyber_back(font)
	_caption(font, "BELT", Rect2(_belt_area.position.x, _belt_area.position.y - 14.0, _belt_area.size.x, 12.0))
	for entry: Array in _belt_rects:
		_draw_belt(font, String(entry[0]), entry[1])
	_draw_drop_button(font, _drop_hand_rect, "drop_hand", String(_agent.weapon_name) != "")
	_draw_drop_button(font, _drop_off_rect, "drop_off", not _cargo_list().is_empty())
	if _in_shop():
		# Im Pfandhaus gelten die Mod-Zeilen nicht – an ihrer Stelle das Verkaufsfeld (Nutzer 2026-10-13)
		_caption(font, "PAWNSHOP", Rect2(_mod_area.position.x, _mod_area.position.y - 14.0, _mod_area.size.x, 12.0))
		_draw_sell_box(font, plan)
	else:
		_caption(font, "CYBER MODS", Rect2(_mod_area.position.x, _mod_area.position.y - 14.0, _mod_area.size.x, 12.0))
		var mods := _mods()
		var blink := _blink_part()
		for entry: Array in _part_rects:
			_draw_part(font, String(entry[0]), entry[1], mods, blink)
	_draw_status(font)


## VERKAUFSFELD des Pfandhauses (statt der Mod-Zeilen): links eine Münze, rechts SELL, darunter was gerade passiert – beim Ziehen
## darüber Name und Erlös (grün) bzw. der Grund (rot), sonst die Regel und wann ausgezahlt wird; in einer Mission die bisherigen
## vorläufigen Verkäufe. Gestrichelter Innenrand = hier ablegen. Beim Ziehen leuchtet das ganze Feld golden (es ist ein Ziel).
func _draw_sell_box(font: Font, plan: Dictionary) -> void:
	var r := _mod_area
	var over := _drag_key != "" and String(plan.get("action", "")) == "sell"
	var ok := over and bool(plan.get("ok", false))
	var edge := COL_PAWN.darkened(0.25)
	if over:
		edge = COL_FIT if ok else COL_NO_FIT
	elif _drag_key != "" or _hover_kind == "sell":
		edge = COL_PAWN
	_draw_slot(r, edge)
	draw_rect(r.grow(-1.0), Color(edge, 0.12) if over else COL_PAWN_FILL)
	var zone := r.grow(-7.0)
	var dash := Color(edge, 0.75 if (_drag_key != "" or over) else 0.4)
	for side: Array in [[zone.position, Vector2(zone.end.x, zone.position.y)], [Vector2(zone.end.x, zone.position.y), zone.end],
			[zone.end, Vector2(zone.position.x, zone.end.y)], [Vector2(zone.position.x, zone.end.y), zone.position]]:
		draw_dashed_line(side[0], side[1], dash, 1.0, 5.0)
	# Münze links
	var coin := Vector2(zone.position.x + 34.0, zone.get_center().y)
	draw_circle(coin, 22.0, Color(0.0, 0.0, 0.0, 0.55))
	draw_circle(coin, 19.0, Color(COL_PAWN, 0.9 if (ok or not over) else 0.45))
	draw_arc(coin, 14.0, 0.0, TAU, 28, COL_PAWN.darkened(0.5), 1.5)
	_center_text(font, Rect2(coin - Vector2(19.0, 19.0), Vector2(38.0, 38.0)), "CR", 13, COL_PAWN.darkened(0.7))
	var x := coin.x + 34.0
	var w := zone.end.x - 8.0 - x
	# Textblock senkrecht mittig neben der Münze: drei Zeilen (56 px), mit vorläufigen Verkäufen vier
	var sold := CyberLabs.pending_sale_list()
	var y := zone.get_center().y - (56.0 + (15.0 if not sold.is_empty() else 0.0)) / 2.0 + 14.0
	draw_string(font, Vector2(x, y), "SELL", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, COL_PAWN if not over or ok else COL_NO_FIT)
	var share := "PAYS %d %% OF THE SHOP PRICE" % roundi(Pawnshops.SELL_SHARE * 100.0)
	draw_string(font, Vector2(x + 52.0, y - 1.0), share, HORIZONTAL_ALIGNMENT_LEFT, w - 52.0, 9, COL_HINT.lightened(0.1))
	y += 22.0
	var line := "DRAG A WEAPON HERE"
	var line_color := COL_TEXT
	if over:
		var item := Weapons.display_name(_id_of(_drag_key)).to_upper()
		if ok:
			line = "%s  ·  %s" % [item, Pawnshops.amount_text(Pawnshops.sell_price(_id_of(_drag_key)))]
			line_color = COL_FIT
		else:
			line = String(plan.get("why", ""))
			line_color = COL_NO_FIT
	elif _drag_key == "" and _hover_kind == "item":
		var hint := _sell_hint(_hover_key)
		line = "%s  ·  %s" % [Weapons.display_name(_id_of(_hover_key)).to_upper(), hint]
		line_color = COL_PAWN if hint.begins_with("SELL ") else COL_DROP
	draw_string(font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, w, _fit_size(font, line, w, 12, 8), line_color)
	y += 17.0
	var terms := "PAID WHEN THE MISSION IS WON" if CyberLabs.mission_open() else "PAID OUT AT ONCE"
	# Nur Beute (pawnshops.gd, AUSGEGEBENE AUSRÜSTUNG): die Startausrüstung kauft das Pfandhaus nicht
	var rule := terms + "  ·  FIELD PICKUPS ONLY"
	draw_string(font, Vector2(x, y), rule, HORIZONTAL_ALIGNMENT_LEFT, w, _fit_size(font, rule, w, 9, 7), COL_HINT)
	if not sold.is_empty():
		y += 15.0
		var total := 0
		for entry: Variant in sold:
			total += CyberLabs.sale_credit(entry)
		var text := "SOLD THIS MISSION: %d  ·  %s PENDING" % [sold.size(), Pawnshops.amount_text(total)]
		draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, w, _fit_size(font, text, w, 9, 7), COL_PAWN.darkened(0.1))


## Randfarbe eines Platzes: grün/rot, wenn das gezogene Stück gerade darüber hängt, hell unter der Maus, sonst ruhig.
func _slot_edge(kind: String, plan: Dictionary) -> Color:
	if _drag_key != "":
		if String(plan.get("action", "")) == kind:
			return COL_FIT if bool(plan["ok"]) else COL_NO_FIT
		return COL_SLOT_EDGE
	return COL_SLOT_HOVER if _hover_kind == kind else COL_SLOT_EDGE


func _draw_slot(rect: Rect2, edge: Color) -> void:
	draw_rect(rect, COL_SLOT)
	if edge == COL_FIT or edge == COL_NO_FIT:
		draw_rect(rect, Color(edge, 0.14))
	draw_line(rect.position + Vector2(1.0, 1.5), Vector2(rect.end.x - 1.0, rect.position.y + 1.5), Color(0.0, 0.0, 0.0, 0.6), 1.0)
	draw_rect(rect, edge, false, 1.0)


## HAND: die Waffe aufrecht (Mündung oben) wie die Waffen in den Händen bei Diablo; weggesteckt gedämpft. Unten Munition bzw. Zustand.
func _draw_hand(font: Font) -> void:
	var weapon := String(_agent.weapon_name)
	if weapon == "":
		_center_text(font, Rect2(_hand_rect.position, Vector2(_hand_rect.size.x, _hand_rect.size.y - 12.0)), "EMPTY", 10, COL_HINT)
		_center_text(font, Rect2(_hand_rect.position, Vector2(_hand_rect.size.x, _hand_rect.size.y + 12.0)), "HAND", 10, COL_HINT)
		return
	var drawn := bool(_agent.weapon_drawn)
	var tint := Color.WHITE if drawn else COL_HOLSTERED
	if _drag_hand:
		tint.a *= 0.3
	var art := Rect2(_hand_rect.position + Vector2(6.0, 6.0), _hand_rect.size - Vector2(12.0, 26.0))
	_draw_upright(weapon, art, tint)
	var status := ""
	var status_color := COL_TEXT
	if not drawn:
		status = "HOLSTERED"
		status_color = COL_HINT
	elif combat != null:
		var state: Dictionary = combat.weapon_state(_agent)
		if int(state.get("mag_size", 0)) > 0:
			status = "%d·%d" % [int(state.get("mag", 0)), int(state.get("reserve", 0))]
	if status != "":
		draw_string(font, Vector2(_hand_rect.position.x, _hand_rect.end.y - 7.0), status, HORIZONTAL_ALIGNMENT_CENTER,
			_hand_rect.size.x, 9, status_color)


## Symbol um 90° gedreht in rect: Die Original-Symbole zeigen die Mündung nach LINKS, gedreht steht sie oben.
func _draw_upright(item_id: String, rect: Rect2, tint: Color) -> void:
	var tex := InventoryArt.icon(item_id)
	var turned := Rect2(-Vector2(rect.size.y, rect.size.x) * 0.5, Vector2(rect.size.y, rect.size.x))
	draw_set_transform(rect.get_center().floor(), PI * 0.5, Vector2.ONE)
	InventoryArt.draw_fit(self, tex, turned, tint)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## OFF HAND: der Koffer, den er sichtbar in der linken Hand trägt (cargo[0]), mit Kurzname; trägt er mehr, steht die Zahl darüber.
func _draw_off_hand(font: Font) -> void:
	var carried := _cargo_list()
	if carried.is_empty():
		_center_text(font, _off_rect, "—", 14, COL_HINT)
		return
	var cargo_id := String((carried[0] as Dictionary).get("id", ""))
	var tint := Color.WHITE
	if _drag_key == CARGO_PREFIX + "0":
		tint.a = 0.3
	var art := Rect2(_off_rect.position + Vector2(6.0, 24.0), Vector2(_off_rect.size.x - 12.0, _off_rect.size.y - 64.0))
	InventoryArt.draw_fit(self, InventoryArt.icon(cargo_id), art, tint)
	draw_string(font, Vector2(_off_rect.position.x, _off_rect.end.y - 8.0), Cargo.short_name(cargo_id).to_upper(),
		HORIZONTAL_ALIGNMENT_CENTER, _off_rect.size.x, 9, COL_CARGO)
	if carried.size() > 1:
		draw_string(font, Vector2(_off_rect.position.x, _off_rect.end.y - 20.0), "+%d MORE" % (carried.size() - 1),
			HORIZONTAL_ALIGNMENT_CENTER, _off_rect.size.x, 8, COL_HINT)


## Ein Gürtelplatz: Symbol links, Ladungen rechts. Leuchtend = JETZT benutzbar (Klick), gedämpft = Leben voll oder Pause, grau = leer.
func _draw_belt(font: Font, item_id: String, rect: Rect2) -> void:
	var count := _belt_count(item_id)
	var usable: bool = combat != null and bool(combat.can_use_medikit(_agent, item_id))
	var lit := usable and _drag_key == "" and _hover_kind == "belt" and _hover_key == item_id
	_draw_slot(rect, COL_SLOT_HOVER if lit else COL_SLOT_EDGE)
	if lit:
		draw_rect(rect.grow(-1.0), Color(COL_SLOT_HOVER, 0.14))
	var tint := Color.WHITE
	if count <= 0:
		tint = Color(0.5, 0.5, 0.62, 0.3)
	elif not usable:
		tint = Color(0.65, 0.75, 0.85, 0.65)
	var art := Rect2(rect.position + Vector2(3.0, 3.0), Vector2(rect.size.x * 0.62 - 3.0, rect.size.y - 6.0))
	InventoryArt.draw_fit(self, InventoryArt.icon(item_id), art, tint)
	var count_color := COL_NO_FIT if count <= 0 else (Color.WHITE if usable else COL_TEXT)
	draw_string(font, Vector2(rect.position.x + rect.size.x * 0.62, rect.get_center().y + 4.0), "×%d" % count,
		HORIZONTAL_ALIGNMENT_CENTER, rect.size.x * 0.38, 11, count_color)


## DROP unter HAND bzw. OFF HAND – nur, wenn dort etwas liegt und weapon_drops da ist. Gedämpft, solange er nichts hinlegen kann.
func _draw_drop_button(font: Font, rect: Rect2, kind: String, present: bool) -> void:
	if weapon_drops == null or not present:
		return
	var able := _can_put_down()
	var lit := able and _drag_key == "" and _hover_kind == kind
	var edge := COL_DROP if able else COL_DROP.darkened(0.55)
	draw_rect(rect, COL_ITEM_HOVER if lit else COL_ITEM)
	draw_rect(rect, edge, false, 1.0)
	_center_text(font, rect, "DROP", 10, Color.WHITE if lit else edge)


## Grund hinter dem Cyber-Körper (der Körper selbst ist ein Kind darüber): Verlauf mit Bodenschein, Rahmen und unten links die
## Kennung des Agenten (links stehen am Körper die Beschriftungen von Brust und Beinen weiter oben; unten rechts während einer
## Operation die Restzeit).
func _draw_cyber_back(font: Font) -> void:
	var r := _figure_rect
	var corners := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	draw_polygon(corners, PackedColorArray([COL_BODY_TOP, COL_BODY_TOP, COL_BODY_BOTTOM, COL_BODY_BOTTOM]))
	draw_set_transform(Vector2(r.get_center().x, r.end.y - 8.0), 0.0, Vector2(1.0, 0.22))
	draw_circle(Vector2.ZERO, r.size.x * 0.3, COL_FLOOR_GLOW)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_rect(r, Color(COL_SURGERY, 0.7) if _surgery_part != "" else COL_SLOT_EDGE, false, 1.0)
	draw_string(font, Vector2(r.position.x + 5.0, r.end.y - 7.0), Names.agent_id(int(_agent.number)), HORIZONTAL_ALIGNMENT_LEFT, -1,
		9, COL_HINT)


## Eine Mod-Zeile: Name, Stufenmarken, UPGRADE-Knopf; darunter die Wirkung der jetzigen Stufe VOLLSTÄNDIG, in bis zu drei Zeilen
## (Kopf und Brust tragen seit 2026-10-12 je zwei alte Teile – eine gekürzte Zeile verschwiege die Hälfte). Angeklickt = Cyan-Rand,
## unter der Maus = hell, aufgerüstet = Türkis, in Operation = Cyan mit Fortschrittsbalken statt Knopf. blink = Teil, dessen nächste
## Marke gerade blinkt (gemeint und kaufbar).
func _draw_part(font: Font, part: String, rect: Rect2, mods: Dictionary, blink: String) -> void:
	var level := AgentMods.level(mods, part)
	var operating := part == _surgery_part
	var hovered := _drag_key == "" and _hover_kind in ["part", "upgrade", "body"] and _hover_key == part
	var selected := _selected_part == part
	var edge := COL_SLOT_EDGE
	if selected:
		edge = COL_CURRENT
	elif operating:
		edge = COL_SURGERY
	elif hovered:
		edge = COL_SLOT_HOVER
	elif level > 0:
		edge = COL_MOD_EDGE
	_draw_slot(rect, edge)
	if selected or hovered:
		draw_rect(rect.grow(-1.0), Color(COL_CURRENT if selected else COL_SLOT_HOVER, 0.08))
	elif operating:
		draw_rect(rect.grow(-1.0), Color(COL_SURGERY, 0.06))
	var x := rect.position.x + 7.0
	var title_color := Color.WHITE if selected or operating else (COL_TEXT if level > 0 else COL_HINT)
	draw_string(font, Vector2(x, rect.position.y + 16.0), AgentMods.title(part), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, title_color)
	# In Operation blinkt die Marke, die gerade eingebaut wird
	_draw_pips(Vector2(x + 44.0, rect.position.y + 8.0), level, blink == part or operating)
	var button := _upgrade_rect(part)
	if operating:
		_draw_install_bar(font, button)
	elif _show_upgrades():
		_draw_upgrade(font, part, button, level, selected)
	var effect_w := rect.size.x - 14.0
	var font_size := 9
	var lines := _wrap_pieces(font, _part_effect_text(part, level), effect_w, font_size)
	if lines.size() > EFFECT_LINES:
		font_size = 8
		lines = _wrap_pieces(font, _part_effect_text(part, level), effect_w, font_size)
	var color := COL_CURRENT.darkened(0.12) if level > 0 else COL_HINT
	for i in mini(lines.size(), EFFECT_LINES):
		var line := lines[i]
		draw_string(font, Vector2(x, rect.position.y + EFFECT_TOP + float(i) * EFFECT_STEP), line, HORIZONTAL_ALIGNMENT_LEFT,
			effect_w, _fit_size(font, line, effect_w, font_size, 7), color)


## Wirkung einer Stufe für die Mod-Zeile: CyberLab.part_effect, bei der Brust dazu das Raster, das sie freigibt (die Brust trägt seit
## 2026-10-12 das Inventar: „weniger Inventarplatz – es sei denn, du hast ein Chest-Upgrade“) – falls die Wirkung es nicht schon nennt.
func _part_effect_text(part: String, level: int) -> String:
	var effect := CyberLab.part_effect(part, level)
	if part == CHEST:
		var grid := Inventory.grid_for(level)
		# part_effect schreibt alles groß: Aus dem ASCII-„8x6“ von AgentMods.describe wird „8X6“ – im Fenster steht das Raster
		# überall als „8×6“ (Review 2026-10-12: Stufe 0 zeigte „GRID 8×4“, Stufe 1 „GRID 8X6“)
		effect = effect.replace("%dX%d" % [grid.x, grid.y], "%d×%d" % [grid.x, grid.y])
		var upper := effect.to_upper()
		if not ("GRID" in upper or "INVENTORY" in upper):
			effect += "  ·  GRID %d×%d" % [grid.x, grid.y]
	return effect


## Wirkung in Zeilen, die in width passen. Getrennt wird nur an „·“ (so reiht AgentMods.describe mehrere Wirkungen) – eine
## Wirkung („STAMINA -15 %“) bleibt immer ganz; im Fenster stehen die Stücke mit etwas mehr Luft („  ·  “) wie überall hier.
static func _wrap_pieces(font: Font, text: String, width: float, font_size: int) -> Array[String]:
	var lines: Array[String] = []
	var line := ""
	for raw: String in text.split("·", false):
		var piece := raw.strip_edges()
		if piece == "":
			continue
		var trial := piece if line == "" else line + "  ·  " + piece
		if line != "" and font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
			lines.append(line)
			line = piece
		else:
			line = trial
	if line != "":
		lines.append(line)
	return lines


## Drei schräge Stufenmarken wie im Menü-Labor (CyberLab.Pips): erreichte Cyan, die nächste blinkt, wenn sie gemeint und kaufbar ist
## (bzw. gerade eingebaut wird).
func _draw_pips(at: Vector2, level: int, blink: bool) -> void:
	var w := 9.0
	var h := 7.0
	var slant := 2.5
	for i in AgentMods.MAX_LEVEL:
		var x := at.x + float(i) * (w + 3.0)
		var pts := PackedVector2Array([Vector2(x + slant, at.y), Vector2(x + w, at.y), Vector2(x + w - slant, at.y + h),
			Vector2(x, at.y + h)])
		var closed := pts.duplicate()
		closed.append(pts[0])
		if i < level:
			draw_colored_polygon(pts, Color(InventoryArt.LINE, 0.85))
			draw_polyline(closed, Color(0.74, 0.99, 0.99, 0.9), 1.0)
		elif i == level and blink:
			var k := 0.25 + 0.35 * (0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.009))
			draw_colored_polygon(pts, Color(InventoryArt.LINE, k))
			draw_polyline(closed, Color.WHITE, 1.0)
		else:
			draw_polyline(closed, COL_PIP_OFF, 1.0)


## UPGRADE-Knopf einer Zeile: frei nur, wenn CyberLabs.upgrade_problem leer ist; gesperrt grau (der Grund steht in der Infozeile),
## ohne Brust „CHEST FIRST“, ganz ausgebaut „MAX“.
func _draw_upgrade(font: Font, part: String, rect: Rect2, level: int, selected: bool) -> void:
	var maxed := level >= AgentMods.MAX_LEVEL
	var able := not maxed and _problem(part) == ""
	var lit := _drag_key == "" and _hover_kind == "upgrade" and _hover_key == part
	var text := "MAX"
	if maxed:
		draw_rect(rect, Color(COL_MOD_EDGE, 0.12))
		draw_rect(rect, Color(COL_MOD_EDGE, 0.6), false, 1.0)
		_center_text(font, rect, text, 9, COL_MOD_EDGE.lightened(0.3))
		return
	text = "UPGRADE  " + Kit.credits_text(Shop.mod_cost(level + 1))
	if able:
		var fill := COL_UPGRADE_FILL
		if lit:
			fill.a = 0.9
		draw_rect(rect, fill)
		draw_rect(rect, Color.WHITE if lit or selected else COL_CURRENT, false, 1.0)
		_center_text(font, rect, text, _fit_size(font, text, rect.size.x - 6.0, 8, 7), Color.WHITE if lit else COL_TEXT.lightened(0.3))
		return
	var text_color := COL_HINT.darkened(0.15)
	if _needs_chest(part):
		# Brust fehlt: der Knopf sagt es selbst – sonst sähe er aus wie „nur nicht im Labor“
		text = "CHEST FIRST"
		text_color = COL_DROP.darkened(0.1)
	elif _problem(part) == WHY_NO_POWER:
		# Dunkles Labor (power_grid.gd): der Knopf sagt es selbst, wie bei Brust und Wissenschaftlern (Nutzer 2026-10-13)
		text = WHY_NO_POWER
		text_color = COL_DROP.darkened(0.1)
	elif _short_of_scientists(part):
		# Im Labor, aber zu wenige Wissenschaftler für diese Stufe: auch das sagt der Knopf selbst (Nutzer 2026-10-12)
		text = "NEEDS " + _scientists_text(_scientists_needed(part))
		text_color = COL_DROP.darkened(0.1)
	draw_rect(rect, COL_ITEM if not lit else COL_ITEM_HOVER)
	draw_rect(rect, COL_SLOT_HOVER if lit or selected else COL_SLOT_EDGE, false, 1.0)
	_center_text(font, rect, text, _fit_size(font, text, rect.size.x - 6.0, 8, 7), text_color)


## Statt des Knopfs in der Zeile des Teils in Operation: „INSTALLING m:ss“ auf einem Balken, der sich bis zum Einbau füllt.
func _draw_install_bar(font: Font, rect: Rect2) -> void:
	var info := _surgery()
	var progress := 0.0
	if not info.is_empty():
		progress = _surgery_progress(info)
	draw_rect(rect, Color(0.0, 0.0, 0.0, 0.55))
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * progress, rect.size.y)), Color(COL_SURGERY, 0.36))
	draw_rect(rect, Color(COL_SURGERY, 0.9), false, 1.0)
	var text := "INSTALLING  " + _surgery_clock()
	_center_text(font, rect, text, _fit_size(font, text, rect.size.x - 6.0, 8, 7), Color.WHITE)


## UPGRADE-Knöpfe gibt es nur IM Cyber Lab (Nutzer 2026-10-12: „Upgrade-Buttons erst anzeigen im Cyber Lab“) – draußen zeigen die
## Zeilen nur Teil, Stufe und Wirkung; wo das nächste Labor ist, sagt die Statuszeile. Eine laufende Operation behält ihren Balken.
func _show_upgrades() -> bool:
	return _lab_code != ""


func _upgrade_rect(part: String) -> Rect2:
	for entry: Array in _upgrade_rects:
		if String(entry[0]) == part:
			return entry[1]
	return Rect2()


## Statuszeile unter den Mods: links das Guthaben des Profils, rechts ob er in einem Cyber Lab steht – sonst wie weit das nächste
## ist (bzw. NO PROFILE). Nach einer Ablehnung wegen Guthaben steht die Zahl so lange wie die Meldung rot.
func _draw_status(font: Font) -> void:
	var r := _status_rect
	var lit := _drag_key == "" and _hover_kind == "status"
	_draw_slot(r, COL_SLOT_HOVER if lit else COL_SLOT_EDGE)
	var base := r.get_center().y + 4.0
	var x := r.position.x + 8.0
	draw_string(font, Vector2(x, base), "CREDITS", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, COL_HINT)
	x += font.get_string_size("CREDITS", HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x + 6.0
	var credits := Kit.credits_text(_credits) if _has_profile else "---- CR"
	var credit_color := COL_GOLD if _has_profile else COL_HINT
	if _notice_credits and _notice != "":
		credit_color = COL_NO_FIT
	draw_string(font, Vector2(x, base + 0.5), credits, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, credit_color)
	x += font.get_string_size(credits, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14.0
	var status := _lab_status()   # [Text, Farbe]
	var text := String(status[0])
	var status_color: Color = status[1]
	var room := r.end.x - 8.0 - x - 12.0
	var font_size := _fit_size(font, text, room, 9, 7)
	var text_w := minf(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, room)
	var text_x := r.end.x - 8.0 - text_w
	draw_circle(Vector2(text_x - 8.0, r.get_center().y), 3.0, status_color)
	draw_string(font, Vector2(text_x, base), text, HORIZONTAL_ALIGNMENT_LEFT, room, font_size, status_color)


## Text und Farbe der Labor-Anzeige in der Statuszeile – während einer Operation deren Restzeit.
func _lab_status() -> Array:
	if _surgery_part != "":
		return ["SURGERY  ·  AGENT SEDATED  ·  %s" % _surgery_clock(), COL_SURGERY]
	if not _has_profile:
		return ["NO PROFILE", COL_HINT]
	if _shop_code != "":
		return ["PAWNSHOP  ·  BLDG %s" % _shop_code, COL_PAWN]
	if _lab_code != "" and _lab_dark:
		return ["IN CYBER LAB  ·  NO POWER  ·  BLDG %s" % _lab_code, COL_DROP.darkened(0.15)]
	if _lab_code != "":
		return ["IN CYBER LAB  ·  %s  ·  BLDG %s" % [_scientists_text(_scientists), _lab_code], COL_LAB]
	if _near_distance < 0.0:
		return ["UPGRADES ONLY IN A CYBER LAB  ·  NONE IN THIS CITY", COL_DROP.darkened(0.15)]
	return ["UPGRADES ONLY IN A CYBER LAB  ·  NEAREST %d M" % _near_meters(), COL_DROP.darkened(0.15)]


## Größte Schriftgröße von size abwärts bis smallest, in der text in width passt (sonst die kleinste – draw_string kürzt dann).
static func _fit_size(font: Font, text: String, width: float, font_size: int, smallest: int) -> int:
	var s := font_size
	while s > smallest and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > width:
		s -= 1
	return s


# --- Raster ------------------------------------------------------------------------------------------------------------------

## Raster: IMMER 10 x 8 Felder gezeichnet, benutzbar ist nur agent.grid_size() (die Brust gibt Platz frei, Nutzer 2026-10-12). Die
## gesperrten Felder liegen dunkel und schraffiert da, in ihrer größeren Fläche steht, welche Brust-Stufe sie freigibt – wie die noch
## verschlossenen Felder des erweiterten Diablo-Inventars; die benutzbare Fläche bekommt einen hellen Rand.
func _draw_grid(font: Font, plan: Dictionary) -> void:
	var g := _grid_rect
	var grid := _grid()
	# Fugen = Grundfarbe, jedes Feld eingelassen darüber (Diablo: dunkle Felder, dünne Linien dazwischen)
	draw_rect(g, COL_GRID_LINE)
	for y in Inventory.ROWS:
		for x in Inventory.COLS:
			var usable := x < grid.x and y < grid.y
			draw_rect(Rect2(g.position + Vector2(x, y) * CELL + Vector2(1.0, 1.0), Vector2(CELL - 1.0, CELL - 1.0)),
				COL_CELL if usable else COL_LOCKED_CELL)
	var locked := grid != Inventory.FULL
	if locked:
		_draw_locked(font, grid)
	for key: String in _cells:
		_draw_item(font, key, _cells[key])
	if _drag_key != "" and String(plan.get("action", "")) == "move":
		var at: Vector2i = plan["at"]
		var footprint := Rect2(g.position + Vector2(at) * CELL, Vector2(_size_of_key(_drag_key)) * CELL)
		var col := COL_FIT if bool(plan["ok"]) else COL_NO_FIT
		draw_rect(footprint, Color(col, 0.22))
		draw_rect(footprint.grow(-0.5), Color(col, 0.9), false, 1.0)
	draw_rect(g, COL_BORDER, false, 1.0)
	if locked:
		draw_rect(Rect2(g.position, Vector2(grid) * CELL), COL_USABLE_EDGE, false, 1.0)


## Gesperrte Fläche: rechts neben und unter dem benutzbaren Raster. Schraffur über beide (durchgehend – die Linien liegen auf dem
## Raster des ganzen Fensters, nicht je Feld), Ansage in der größeren: was gesperrt ist, welche Brust-Stufe es freigibt bzw. dass die
## Brust gerade eingebaut wird.
func _draw_locked(font: Font, grid: Vector2i) -> void:
	var g := _grid_rect
	var right := Rect2(g.position + Vector2(grid.x, 0.0) * CELL, Vector2(Inventory.COLS - grid.x, grid.y) * CELL)
	var bottom := Rect2(g.position + Vector2(0.0, grid.y) * CELL, Vector2(Inventory.COLS, Inventory.ROWS - grid.y) * CELL)
	for area: Rect2 in [right, bottom]:
		if area.has_area():
			_draw_hatch(area)
	var room := bottom if bottom.get_area() >= right.get_area() else right
	if not room.has_area():
		return
	var lines: Array = [["LOCKED  ·  CHEST UPGRADE", 11, COL_LOCKED_TEXT]]
	var chest := AgentMods.level(_mods(), CHEST)
	if _surgery_part == CHEST:
		var soon := Inventory.grid_for(_surgery_level)
		lines.append(["CHEST SURGERY  ·  %s  ·  THEN %d×%d" % [_surgery_clock(), soon.x, soon.y], 9, COL_SURGERY])
	elif chest < AgentMods.MAX_LEVEL:
		var next := Inventory.grid_for(chest + 1)
		lines.append(["CHEST LV %d UNLOCKS %d×%d" % [chest + 1, next.x, next.y], 9, COL_HINT.lightened(0.15)])
		lines.append(["UPGRADE IN A CYBER LAB", 8, COL_HINT])
	var height := 0.0
	var plate_w := 0.0
	for line: Array in lines:
		var w := minf(font.get_string_size(String(line[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(line[1])).x, room.size.x - 16.0)
		plate_w = maxf(plate_w, w)
		height += float(int(line[1])) + 5.0
	var plate_size := Vector2(plate_w + 16.0, height + 6.0)
	if plate_size.y > room.size.y - 4.0:
		lines.resize(1)   # flache Fläche: nur die erste Zeile
		plate_size.y = float(int(lines[0][1])) + 11.0
	var plate := Rect2((room.get_center() - plate_size * 0.5).floor(), plate_size)
	draw_rect(plate, Color(COL_LOCKED_CELL, 0.92))
	draw_rect(plate, Color(COL_SLOT_EDGE, 0.8), false, 1.0)
	var y := plate.position.y + 3.0
	for i in lines.size():
		var line: Array = lines[i]
		var text := String(line[0])
		var font_size := int(line[1])
		var color: Color = line[2]
		y += float(font_size) + 5.0
		draw_string(font, Vector2(plate.position.x + 8.0, y - 4.0), text, HORIZONTAL_ALIGNMENT_CENTER, plate.size.x - 16.0,
			_fit_size(font, text, plate.size.x - 16.0, font_size, 7), color)


## Feine Schräglinien (x + y = k, Abstand HATCH) über area – k zählt ab der linken oberen Ecke des Rasters, so laufen die Linien
## über Feld- und Flächengrenzen ohne Versatz weiter.
func _draw_hatch(area: Rect2) -> void:
	var o := _grid_rect.position
	var x0 := area.position.x - o.x
	var y0 := area.position.y - o.y
	var x1 := area.end.x - o.x
	var y1 := area.end.y - o.y
	var k := ceilf((x0 + y0) / HATCH) * HATCH
	while k <= x1 + y1:
		var a := Vector2(maxf(x0, k - y1), 0.0)
		a.y = k - a.x
		var b := Vector2(minf(x1, k - y0), 0.0)
		b.y = k - b.x
		if b.x - a.x > 0.5:
			draw_line(o + a, o + b, COL_LOCKED_HATCH, 1.0)
		k += HATCH


## Ein Stück auf seiner Fläche: getönter Grund, Symbol, Schnellwahl-Nummer oben links (nur Waffen, Lesereihenfolge), Marken HAND
## (Waffe in der Hand – abgedunkelt, sie liegt nur hier, solange sie in der Hand ist) bzw. HELD (Koffer in der linken Hand).
func _draw_item(font: Font, key: String, entry: Dictionary) -> void:
	var at: Vector2i = entry["at"]
	var cells: Vector2i = entry["size"]
	var rect := Rect2(_grid_rect.position + Vector2(at) * CELL, Vector2(cells) * CELL).grow(-1.0)
	var cargo := key.begins_with(CARGO_PREFIX)
	var spare := key.begins_with(SPARE_PREFIX)
	var item_id := _id_of(key)
	var in_hand := not cargo and not spare and item_id == String(_agent.weapon_name)
	var held := cargo and _cargo_index(key) == 0
	var lifted := key == _drag_key and not _drag_hand
	var hovered := _drag_key == "" and _hover_kind == "item" and _hover_key == key
	var fill := COL_CARGO_FILL if cargo else COL_WEAPON_FILL
	if hovered:
		fill = Color(fill.lightened(0.3), minf(fill.a + 0.18, 1.0))
	if in_hand:
		fill = Color(fill.darkened(0.45), fill.a)
	if lifted:
		fill.a *= 0.3
	draw_rect(rect, fill)
	draw_rect(rect, Color(fill.lightened(0.35), minf(fill.a + 0.35, 1.0)), false, 1.0)
	var tint := COL_IN_HAND_ART if in_hand else Color.WHITE
	if lifted:
		tint.a *= 0.3
	InventoryArt.draw_fit(self, InventoryArt.icon(item_id), rect.grow(-3.0), tint)
	if not cargo and not spare:
		var slot := _order.find(item_id)
		if slot >= 0 and slot < 10:
			var num := str((slot + 1) % 10)
			var at_px := rect.position + Vector2(3.0, 10.0)
			draw_string_outline(font, at_px, num, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, Color(0.0, 0.0, 0.0, 0.9))
			draw_string(font, at_px, num, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, COL_CURRENT)
	if in_hand:
		_draw_tag(font, rect, "HAND", COL_CURRENT)
	elif held:
		_draw_tag(font, rect, "HELD", COL_CARGO)


## Kleine Marke unten rechts im Stück.
func _draw_tag(font: Font, rect: Rect2, text: String, color: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x + 6.0
	var tag := Rect2(rect.end.x - w - 2.0, rect.end.y - 12.0, w, 10.0)
	draw_rect(tag, Color(0.0, 0.0, 0.0, 0.7))
	draw_rect(tag, Color(color, 0.7), false, 1.0)
	draw_string(font, Vector2(tag.position.x + 3.0, tag.end.y - 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, color)


## Das gezogene Stück am Zeiger (Mitte am Zeiger). Außerhalb des Fensters orange (= ablegen) bzw. rot (geht gerade nicht).
## Gezeichnet auf ci = der Deckschicht (_overlay), damit es auch über dem Cyber-Körper liegt.
func _draw_drag(ci: CanvasItem, font: Font, plan: Dictionary) -> void:
	var cells := Vector2(_size_of_key(_drag_key)) * CELL
	var rect := Rect2((_mouse - cells * 0.5).floor(), cells)
	var action := String(plan.get("action", ""))
	var ok := bool(plan.get("ok", false))
	var fill := COL_CARGO_FILL if _drag_key.begins_with(CARGO_PREFIX) else COL_WEAPON_FILL
	if action == "drop":
		fill = Color(COL_DROP if ok else COL_NO_FIT, 0.3)
	ci.draw_rect(rect, fill)
	ci.draw_rect(rect, Color(fill.lightened(0.4), 0.9), false, 1.0)
	InventoryArt.draw_fit(ci, InventoryArt.icon(_id_of(_drag_key)), rect.grow(-3.0), Color(1.0, 1.0, 1.0, 0.92))
	if action == "drop":
		var label := "DROP" if ok else "CAN'T DROP NOW"
		var at := Vector2(rect.position.x - 40.0, rect.end.y + 13.0)
		ci.draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x + 80.0, 11, 4, Color(0.0, 0.0, 0.0, 0.9))
		ci.draw_string(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x + 80.0, 11, COL_DROP if ok else COL_NO_FIT)
	elif action == "sell":
		# Über dem Verkaufsfeld: der Erlös bzw. der Grund direkt unter dem Stück
		var label := "SELL  " + Pawnshops.amount_text(Pawnshops.sell_price(_id_of(_drag_key))) if ok else String(plan.get("why", ""))
		var at := Vector2(rect.position.x - 60.0, rect.end.y + 13.0)
		ci.draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x + 120.0, 11, 4, Color(0.0, 0.0, 0.0, 0.9))
		ci.draw_string(font, at, label, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x + 120.0, 11, COL_PAWN if ok else COL_NO_FIT)


# --- Infozeile und Gewicht ---------------------------------------------------------------------------------------------------

## Infozeile unter dem Raster (sie füllt bis zum Gewicht): Titel, darunter die Angaben, dann die Beschreibung – bzw. bei Körperteilen
## eigene Zeilen mit Farbe (6. Eintrag von _info). Der Hinweis steht rechts neben dem Titel, wenn er dort Platz hat, sonst unten.
func _draw_info(font: Font) -> void:
	var r := _info_rect
	draw_rect(r, COL_SLOT)
	draw_rect(r, COL_SLOT_EDGE, false, 1.0)
	var info := _info()   # [Titel, Angaben, Beschreibung, Hinweis, Titelfarbe, (Zeilen: [[Text, Farbe], …])]
	var title := String(info[0])
	var meta := String(info[1])
	var text := String(info[2])
	var hint := String(info[3])
	var title_color: Color = info[4]
	var lines: Array = info[5] if info.size() > 5 and info[5] is Array else []
	var x := r.position.x + 9.0
	var w := r.size.x - 18.0
	var base := r.position.y + 17.0
	var title_w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	var hint_w := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x if hint != "" else 0.0
	var hint_top := hint != "" and title_w + 16.0 + hint_w <= w
	draw_string(font, Vector2(x, base), title, HORIZONTAL_ALIGNMENT_LEFT, w - (hint_w + 16.0 if hint_top else 0.0), 13, title_color)
	if hint_top:
		draw_string(font, Vector2(r.end.x - 9.0 - hint_w, base), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_CURRENT.darkened(0.15))
	var y := base
	if meta != "":
		y += 15.0
		draw_string(font, Vector2(x, y), meta, HORIZONTAL_ALIGNMENT_LEFT, w, 10, COL_HINT)
	y += 7.0   # Oberkante der ersten Textzeile (draw_multiline_string setzt die Grundlinie eine Zeilenhöhe tiefer)
	var bottom := r.end.y - 5.0
	if hint != "" and not hint_top:
		bottom -= 15.0
		draw_string(font, Vector2(x, r.end.y - 8.0), hint, HORIZONTAL_ALIGNMENT_LEFT, w, 10, COL_CURRENT.darkened(0.15))
	var line_h := font.get_height(11)
	if lines.is_empty() and text != "":
		lines = [[text, COL_TEXT]]
	for line: Variant in lines:
		if not (line is Array) or (line as Array).size() < 2:
			continue
		var line_text := String(line[0])
		var line_color: Color = line[1]
		var room := floori((bottom - y) / line_h)
		if room <= 0:
			break
		if line_text == "":
			y += line_h * 0.4   # Leerzeile = kleiner Absatz
			continue
		var used := font.get_multiline_string_size(line_text, HORIZONTAL_ALIGNMENT_LEFT, w, 11, room).y
		draw_multiline_string(font, Vector2(x, y + font.get_ascent(11)), line_text, HORIZONTAL_ALIGNMENT_LEFT, w, 11, room, line_color)
		y += maxf(used, line_h)


## Wo Diablo das Gold zeigt: das GEWICHT (Nutzer 2026-10-12), rechts daneben die belegten Felder.
func _draw_foot(font: Font) -> void:
	var y := _foot_rect.position.y
	var box := Rect2(_grid_rect.position.x, y, 200.0, FOOT_H)
	draw_rect(box, COL_SLOT)
	draw_rect(box, COL_SLOT_EDGE, false, 1.0)
	var base := box.get_center().y + 4.5
	_draw_weight_glyph(Vector2(box.position.x + 13.0, box.get_center().y + 0.5), COL_TITLE)
	draw_string(font, Vector2(box.position.x + 26.0, base), "WEIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, COL_HINT)
	var label_w := font.get_string_size("WEIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	draw_string(font, Vector2(box.position.x + 34.0 + label_w, base + 0.5), "%.1f KG" % _weight(), HORIZONTAL_ALIGNMENT_LEFT,
		-1, 13, COL_TITLE)
	# Belegt von BENUTZBAR (Brust): ohne Brust-Mod „14 / 32 CELLS“, davor die Rastergröße, solange ein Teil gesperrt ist
	var grid := _grid()
	var used := Inventory.used_cells(_cells)
	var text := "%d / %d CELLS" % [used, grid.x * grid.y]
	if grid != Inventory.FULL:
		text = "GRID %d×%d  ·  %s" % [grid.x, grid.y, text]
	draw_string(font, Vector2(_grid_rect.position.x, base), text, HORIZONTAL_ALIGNMENT_RIGHT, _grid_rect.size.x, 10, COL_HINT)


## Gewichtsstein: Trapez mit Ring obendrauf.
func _draw_weight_glyph(center: Vector2, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([center + Vector2(-5.5, 5.0), center + Vector2(5.5, 5.0),
		center + Vector2(3.5, -2.5), center + Vector2(-3.5, -2.5)]), color)
	draw_arc(center + Vector2(0.0, -5.0), 2.6, 0.0, TAU, 12, color, 1.4)


## Text der Infozeile: [Titel, Angaben, Beschreibung, Hinweis rechts, Titelfarbe, (Zeilen [[Text, Farbe], …] statt der
## Beschreibung)]. Reihenfolge: Meldung, Ziehen, Maus, Hand.
func _info() -> Array:
	if _notice != "":
		return [_notice, "", _notice_text, "", _notice_color]
	if _drag_key != "":
		return _drag_info()
	var weapon := String(_agent.weapon_name)
	var sedated := _surgery_part != ""
	match _hover_kind:
		"item":
			var cargo := _hover_key.begins_with(CARGO_PREFIX)
			var hint := "CLICK: HOLD IN LEFT HAND  ·  DRAG: MOVE" if cargo else "CLICK: TAKE IN HAND  ·  DRAG: MOVE"
			if _hover_key.begins_with(SPARE_PREFIX):
				hint = "CLICK: IN HAND  ·  CTRL+CLICK: LOAD AMMO  ·  DRAG: MOVE"
			if sedated:
				hint = "SEDATED  ·  DRAG: MOVE"   # Umräumen geht, die Hand bleibt (_take_in_hand)
			elif _in_shop():
				hint = _sell_hint(_hover_key)   # im Pfandhaus: der Erlös – bzw. warum nicht (Koffer, Missionswaffe)
			return _item_info(_id_of(_hover_key), cargo, _cargo_index(_hover_key), hint, _spare_entry(_hover_key))
		"hand":
			if weapon != "":
				var hand_hint := "SEDATED" if sedated else "CLICK: HOLSTER / DRAW  ·  DRAG OUT: DROP"
				if not sedated and _in_shop():
					hand_hint = _sell_hint(weapon)
				return _item_info(weapon, false, -1, hand_hint)
		"off":
			var carried := _cargo_list()
			if not carried.is_empty():
				return _item_info(String((carried[0] as Dictionary).get("id", "")), true, 0, "SEDATED" if sedated else "DRAG OUT: DROP")
		"belt":
			var belt := _belt_info(_hover_key)
			if _in_shop():
				belt[1] = String(belt[1]) + "  ·  " + Pawnshops.ERR_BELT   # warum der Gürtel nicht verkauft wird
			return belt
		"sell":
			return _sell_info()
		"part", "upgrade":
			return _part_info(_hover_key)
		"body":
			return _part_info(_hover_key) if _hover_key != "" else _body_info()
		"locked":
			return _locked_info()
		"status":
			return _sell_info() if _in_shop() else _lab_info()
		"drop_hand":
			return ["DROP " + Weapons.display_name(weapon).to_upper(), "",
				"The agent crouches and puts it down at his feet, with the ammo left in it. Anyone can pick it up again.", "", COL_DROP]
		"drop_off":
			var carried := _cargo_list()
			if not carried.is_empty():
				return ["DROP " + Cargo.display_name(String((carried[0] as Dictionary).get("id", ""))).to_upper(), "",
					"The agent puts the case down at his feet.", "", COL_DROP]
	if sedated:
		return _surgery_text()   # nichts unter der Maus: die laufende Operation
	if weapon != "":
		return _item_info(weapon, false, -1, "")
	return ["EMPTY HAND", "", "Click a weapon in the grid to take it in hand, or pick one up off the ground.", "", COL_TITLE]


## Angaben zu einem Stück: Art, Felder, Gewicht, Schnellwahl-Taste, ob in der Hand. spare = Eintrag eines Zweitstücks (agent.spares):
## statt Taste und Hand „SPARE“ und seine eigene Munition.
func _item_info(item_id: String, cargo: bool, cargo_index: int, hint: String, spare := {}) -> Array:
	var meta: Array[String] = []
	if cargo:
		meta.append("MISSION ITEM")
	else:
		var kind := String(Weapons.WEAPONS.get(item_id, {}).get("kind", "waffe"))
		meta.append(String(KIND_NAMES.get(kind, "WEAPON")))
	var cells := Inventory.size_of(item_id)
	meta.append("%d×%d" % [cells.x, cells.y])
	meta.append("%.1f KG" % Inventory.weight_of(item_id))
	if not spare.is_empty():
		meta.append("SPARE")
		meta.append("AMMO %d" % maxi(int(spare.get("ammo", 0)), 0))
		if String(spare.get("tag", "")) != "":
			meta.append("MISSION ITEM")
	elif not cargo:
		var slot := _order.find(item_id)
		if slot >= 0 and slot < 10:
			meta.append("CTRL+%d" % ((slot + 1) % 10))
		if item_id == String(_agent.weapon_name):
			meta.append("IN HAND" if bool(_agent.weapon_drawn) else "IN HAND, HOLSTERED")
	elif cargo_index == 0:
		meta.append("HELD IN LEFT HAND")
	return [Weapons.display_name(item_id).to_upper(), "  ·  ".join(meta), Weapons.description(item_id), hint, COL_TITLE]


func _belt_info(item_id: String) -> Array:
	var count := _belt_count(item_id)
	var text := Weapons.description(item_id)
	if item_id == "auto_medikit":
		text += " Fires on its own below %d health." % int(Config.AUTO_MEDIKIT_BELOW)
	var hint := "CLICK: USE ONE NOW"
	if count <= 0:
		hint = "NO CHARGES LEFT"
	elif _agent.health >= _agent.max_health:
		hint = "HEALTH IS FULL"
	elif combat == null or not bool(combat.can_use_medikit(_agent, item_id)):
		hint = "NOT RIGHT NOW"
	return ["%s  ×%d" % [Weapons.display_name(item_id).to_upper(), count],
		"BELT  ·  %.1f KG EACH" % Inventory.weight_of(item_id), text, hint, COL_TITLE]


## Ein Körperteil: jetzige und nächste Stufe mit Preis, der Satz dazu (CyberLab.part_hint) und was gerade fehlt – bzw. dass ein
## Klick auf UPGRADE die Operation beginnt; in Operation Zielstufe und Restzeit. Rechts neben dem Titel kurz, ob der Knopf frei ist.
func _part_info(part: String) -> Array:
	var level := AgentMods.level(_mods(), part)
	var maxed := level >= AgentMods.MAX_LEVEL
	var operating := part == _surgery_part
	var problem := _problem(part)
	var lines: Array = [["NOW   " + _part_effect_text(part, level), COL_TEXT if level > 0 else COL_HINT]]
	var cost := Shop.mod_cost(level + 1)
	if operating:
		lines.append(["INSTALLING LEVEL %d  ·  %s LEFT  ·  THEN  %s" % [_surgery_level, _surgery_clock(),
			_part_effect_text(part, _surgery_level)], COL_SURGERY])
	elif maxed:
		lines.append(["FULLY UPGRADED", COL_MOD_EDGE.lightened(0.3)])
	else:
		var short := _has_profile and _credits < cost
		lines.append(["NEXT  %s  ·  %s" % [_part_effect_text(part, level + 1), Kit.credits_text(cost)],
			COL_NO_FIT if short else COL_CURRENT])
	lines.append([CyberLab.part_hint(part), COL_HINT])
	if part == CHEST:
		var steps: Array[String] = []
		for lv in AgentMods.MAX_LEVEL + 1:
			var grid := Inventory.grid_for(lv)
			steps.append("LV %d  %d×%d" % [lv, grid.x, grid.y])
		lines.append(["Inventory grid by level:  " + "  ·  ".join(steps) + ".  Arms, head and legs need a chest.", COL_HINT])
	var hint := ""
	if operating:
		hint = "SURGERY  " + _surgery_clock()
		lines.append(["", COL_HINT])
		lines.append(["The agent is sedated on the table and can't be controlled until it is done.", COL_SURGERY])
	elif not maxed:
		lines.append(["", COL_HINT])   # Absatz vor dem, was der Knopf gerade kann
		if _needs_chest(part):
			hint = "CHEST FIRST"
			lines.append(["Arms, head and legs are mounted on the chest frame – install a CHEST first.", COL_DROP])
		if problem == "":
			hint = "CLICK UPGRADE: START SURGERY"
			lines.append(["Click UPGRADE: %s of surgery – the agent is sedated and can't be controlled meanwhile."
				% _clock(_surgery_total()), COL_FIT])
			lines.append(["Scientists in the lab: %d – level %d needs %d." % [_scientists, _booked_level(part) + 1,
				_scientists_needed(part)], COL_HINT])
		elif problem == WHY_CHEST:
			pass   # steht schon da
		elif problem.begins_with(WHY_SCIENTISTS):
			hint = "NEEDS " + _scientists_text(_scientists_needed(part))
			lines.append([_scientists_sentence(part), COL_NO_FIT])
		elif problem == WHY_SURGERY:
			hint = "SURGERY IN PROGRESS"
			lines.append(["One part at a time: %s level %d is being installed, %s left." % [AgentMods.title(_surgery_part),
				_surgery_level, _surgery_clock()] if _surgery_part != "" else "One part at a time.", COL_NO_FIT])
		elif problem == WHY_NOT_IN_LAB:
			hint = hint if hint != "" else "ONLY IN A CYBER LAB"
			lines.append(["Upgrades only inside a CYBER LAB building. " + _nearest_sentence(), COL_DROP])
		elif problem == WHY_CREDITS:
			hint = hint if hint != "" else "NOT ENOUGH CREDITS"
			lines.append(["Not enough credits – %s short." % Kit.credits_text(maxi(cost - _credits, 0)), COL_NO_FIT])
		elif WHY_NO_PROFILE.has(problem):
			hint = "NO PROFILE"
			lines.append(["No profile: choose a user in the main menu. Nothing is bought in editor test runs.", COL_HINT])
		elif WHY_MAX.has(problem):
			hint = "MAX LEVEL"
		elif problem == WHY_DOWN:
			hint = "AGENT DOWN"
			lines.append(["Not while the agent is down.", COL_NO_FIT])
		else:
			hint = problem
	var meta := "CYBER MOD  ·  LEVEL %d / %d" % [level, AgentMods.MAX_LEVEL]
	if part == CHEST:
		var grid := Inventory.grid_for(level)
		meta += "  ·  GRID %d×%d" % [grid.x, grid.y]
	return [AgentMods.title(part), meta, "", hint, COL_SURGERY if operating else COL_TITLE, lines]


## Der Körper, wo kein Teil getroffen ist.
func _body_info() -> Array:
	if _surgery_part != "":
		return _surgery_text()
	return ["CYBER BODY", "", "The agent as the cryo tank sees him, with every installed mod. Point at a part for its effect, "
		+ "click it to pick its upgrade below.", "", COL_TITLE]


## Die laufende Operation (Infozeile, wenn nichts anderes unter der Maus liegt).
func _surgery_text() -> Array:
	var lines: Array = [["The agent is sedated on the operating table and can't be controlled until the surgery is done. "
		+ "Items can still be moved in the grid.", COL_TEXT],
		["THEN  " + _part_effect_text(_surgery_part, _surgery_level), COL_CURRENT]]
	if _surgery_part == CHEST:
		var grid := Inventory.grid_for(_surgery_level)
		lines.append(["The inventory grows to %d×%d – everything stays where it is." % [grid.x, grid.y], COL_HINT])
	return ["SURGERY  ·  %s LEVEL %d" % [AgentMods.title(_surgery_part), _surgery_level],
		"AGENT SEDATED  ·  %s LEFT" % _surgery_clock(), "", "", COL_SURGERY, lines]


## Gesperrtes Feld: was die Brust freigibt, Stufe für Stufe, und wo man sie bekommt.
func _locked_info() -> Array:
	var grid := _grid()
	var chest := AgentMods.level(_mods(), CHEST)
	var base := Inventory.grid_for(0)
	var steps: Array[String] = []
	for lv in AgentMods.MAX_LEVEL + 1:
		var step := Inventory.grid_for(lv)
		steps.append("LV %d  %d×%d" % [lv, step.x, step.y])
	var lines: Array = [["These cells open with a CHEST upgrade – without one an agent carries only %d×%d." % [base.x, base.y], COL_TEXT],
		["CHEST  " + "  ·  ".join(steps), COL_CURRENT]]
	if _surgery_part == CHEST:
		var soon := Inventory.grid_for(_surgery_level)
		lines.append(["Chest surgery in progress: %s left, then %d×%d." % [_surgery_clock(), soon.x, soon.y], COL_SURGERY])
	else:
		lines.append(["Buy it in a CYBER LAB: UPGRADE in the CHEST row. Items stay where they are when the grid grows.", COL_HINT])
	return ["LOCKED SPACE", "GRID %d×%d OF %d×%d  ·  CHEST LEVEL %d" % [grid.x, grid.y, Inventory.COLS, Inventory.ROWS, chest], "",
		"CHEST UPGRADE", COL_LOCKED_TEXT, lines]


## Infozeile über dem Verkaufsfeld des Pfandhauses: die Regeln, wann ausgezahlt wird, was er nicht nimmt
func _sell_info() -> Array:
	var lines: Array = [["Drag a weapon from the grid, from HAND or a spare onto SELL – the pawnshop pays %d %% of the shop price "
		% roundi(Pawnshops.SELL_SHARE * 100.0) + "and the piece is gone, with the ammo in it.", COL_TEXT],
		[_sale_terms(), COL_PAWN],
		["It buys what your agents picked up in the field. Not bought: gear issued at the mission start, mission items (cases, "
			+ "tagged weapons), belt gear (medikits) and a mission's loaned catalogue kit.", COL_HINT]]
	var meta := "PAWNSHOP  ·  BLDG %s" % _shop_code
	if _has_profile:
		meta += "  ·  CREDITS " + Kit.credits_text(_credits)
	return ["SELL TO THE PAWNSHOP", meta, "", "DRAG A WEAPON HERE", COL_PAWN, lines]


## Statuszeile: die Regel des Cyber Labs, wo er steht bzw. wo das nächste ist, und das Guthaben – während einer Operation deren Stand.
func _lab_info() -> Array:
	var lines: Array = [["Body mods can only be bought and installed inside a CYBER LAB building. Each part takes %s of surgery – "
		% _clock(_surgery_total()) + "the agent is sedated and can't be controlled meanwhile.", COL_TEXT]]
	if _surgery_part != "":
		lines.append(["Now: %s level %d, %s left." % [AgentMods.title(_surgery_part), _surgery_level, _surgery_clock()], COL_SURGERY])
	if not _has_profile:
		lines.append(["No profile: choose a user in the main menu – upgrades are booked on it. Not in editor test runs.", COL_HINT])
	elif _lab_code != "":
		lines.append(["The agent is in one now: BLDG %s, %s inside." % [_lab_code, _scientists_text(_scientists).to_lower()],
			COL_LAB])
	else:
		lines.append([_nearest_sentence(), COL_DROP])
	# Die Regel der Wissenschaftler (Nutzer 2026-10-12) – die Zahlen aus cyber_labs.gd, falls dort jemand SCIENTISTS_PER_LEVEL stellt
	lines.append(["Surgery needs scientists in the lab: level 1 needs %d, level 2 needs %d, level 3 needs %d. Lab staff, mission "
		% [CyberLabs.scientists_required(1), CyberLabs.scientists_required(2), CyberLabs.scientists_required(3)]
		+ "scientists and persuaded scientists all count.", COL_HINT])
	# Pfandhaus (Nutzer 2026-10-13): wo man Waffen zu Geld macht (steht er in einem, zeigt _info dessen Regeln statt dieser)
	lines.append(["Weapons can be sold in a PAWNSHOP (gold coin on the minimap). " + _shop_sentence(), COL_HINT])
	var meta := "CREDITS  " + Kit.credits_text(_credits) if _has_profile else "NO PROFILE"
	return ["CYBER LAB", meta, "", "", COL_TITLE, lines]


## Infozeile beim Ziehen: was beim Loslassen JETZT passiert.
func _drag_info() -> Array:
	var plan := _drop_plan(_mouse)
	var item_name := Weapons.display_name(_id_of(_drag_key)).to_upper()
	var ok := bool(plan["ok"])
	var colour := COL_TITLE if ok else COL_NO_FIT
	match String(plan["action"]):
		"move":
			return ["MOVE " + item_name, "", "Release to put it here." if ok else "It doesn't fit here – release and it goes back.",
				"ESC: CANCEL", colour]
		"hand":
			return ["TAKE IN HAND", item_name, "Release: the agent draws it." if ok else "Only weapons go in the hand.", "ESC: CANCEL", colour]
		"off":
			return ["HOLD IN LEFT HAND", item_name, "Release: the agent carries it in his left hand." if ok
				else "Only mission items go in the off hand.", "ESC: CANCEL", colour]
		"drop":
			return ["DROP " + item_name if ok else "CAN'T DROP NOW", "",
				"Release: it falls at the agent's feet." if ok else "Not while in a vehicle, knocked down or already crouching.",
				"ESC: CANCEL", COL_DROP if ok else COL_NO_FIT]
		"sell":
			if ok:
				return ["SELL " + item_name, Pawnshops.amount_text(Pawnshops.sell_price(_id_of(_drag_key))),
					"Release: the pawnshop buys it. " + _sale_terms(), "ESC: CANCEL", COL_PAWN]
			return [String(plan.get("why", "")), item_name, "Release and it goes back.", "ESC: CANCEL", COL_NO_FIT]
	return ["MOVE " + item_name, "",
		"Release on the grid to move it, on HAND to wield it, outside the window to drop it.", "ESC: CANCEL", COL_TITLE]


# --- Hilfen ------------------------------------------------------------------------------------------------------------------

## Kleine Beschriftung, mittig in rect (über einem Platz).
func _caption(font: Font, text: String, rect: Rect2) -> void:
	draw_string(font, Vector2(rect.position.x, rect.end.y - 2.0), text, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 9, COL_HINT)


## Text waagerecht und senkrecht mittig in rect.
func _center_text(font: Font, rect: Rect2, text: String, font_size: int, color: Color) -> void:
	draw_string(font, Vector2(rect.position.x, rect.get_center().y + font_size * 0.36), text, HORIZONTAL_ALIGNMENT_CENTER,
		rect.size.x, font_size, color)


static func _box(bg: Color, border: Color, border_width: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_content_margin_all(padding)
	return style
