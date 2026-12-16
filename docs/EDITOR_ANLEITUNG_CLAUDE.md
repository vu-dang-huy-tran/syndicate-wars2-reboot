# Missionseditor & Missionsformat – Anleitung für Claude

Stand 2026-10-27. Zweck: In einer neuen Sitzung sofort wissen, **was eine Mission kann**, wie man sie **per Code** baut
(Kampagnen-Generator) und wo die **Fallen** liegen. Die eine Wahrheit über das Format ist der Kopf von
`scripts/mission/mission_data.gd` (Felder, `COND_*`, `ACT_*`) – diese Datei fasst ihn zusammen und ergänzt Praxis.

---

## 1. Wo was liegt

| Was | Datei |
|---|---|
| Format, Vorgaben, Prüfung (`validate_entries`), Laden/Speichern | `scripts/mission/mission_data.gd` |
| NPC-Befehle (`units[].orders`) | `scripts/mission/orders_data.gd` (Laufzeit `unit_orders.gd`) |
| Briefing-Auswertung (Bedrohung, Lohn, Dossiers) | `scripts/mission/briefing_data.gd` |
| Laufzeit: Ziele, Regeln, Aktionen | `scripts/mission/mission_runner.gd` (`_check`, `_do`) |
| Zwischensequenzen | `scripts/mission/cutscene_player.gd` |
| Kampagnen (EuroCorp/Church, linear) | `scripts/data/player_faction.gd` `CAMPAIGNS`, `scripts/mission/profiles.gd` |
| Städte der Weltkugel (`world_city`) | `scripts/data/world_cities.gd` (Reykjavík am 27.10. ergänzt) |
| Freie Karte (Straßen/Häuser) | `scripts/world/freeform/city_model.gd` (Format), `house_builder.gd` (Typen) |
| Original-Objekte (1.444 Modelle) | `assets/swars_objects/catalog.json` (`id`, `name_en`, `category`) |
| Editor-Oberfläche | `scripts/editor/editor_ui.gd` (Leiste, Werkzeuge, Hilfe), `editor_inspector.gd` (Formulare, INSPECT-Übersicht) |
| **Kampagnen-Generator** | `tools/campaign/{engine,common,story_eurocorp,story_church,build}.py` |
| Sprechtexte (erzeugt) | `docs/SPRECHTEXTE.md` |
| Missionen | `missions/*.json` (40 Story-Missionen + `free_roam.json`), Audio `missions/audio/<mission>/` |

## 2. Editor – Aufbau (seit dem Verschlanken 2026-10-27)

- **Obere Leiste:** `FILE ▾` (New / Open / Save as / Main menu) · `SAVE` · `UNDO` `REDO` · Titel · Datei + Speicherstand ·
  Prüf-Chip (`✔ READY` / `⚠ n PROBLEMS` → SCRIPT-Reiter) · `▶ SAVE & PLAY (F5)` · `⟳ REBUILD CITY (F6)` (nur Rasterkarten) ·
  `VIEW ▾` (Top T, Game G, Focus F, Labels L ✓, Work light ✓) · `? HELP (F1)`. Alle Tasten unverändert.
  Häkchen im VIEW-Menü: `ui.set_view_check("labels"|"light", bool)` (mission_editor ruft es beim Umschalten).
- **Werkzeuge links, gruppiert** (`editor_ui.TOOL_GROUPS`): EDIT (1 Select) · PEOPLE (2 Agents, 3 Enemy, 4 Person,
  M Spider, P Police) · MISSION (5 Item, 6 Patrol, 7 Zone, 8 Cutscene) · WORLD (9 City, 0 Furniture, B Originals).
  Darunter die Optionen des Werkzeugs (`editor_tool_panel.gd`).
- **Rechts, Reiter:** INSPECT (Auswahl; ohne Auswahl Checkliste BUILD YOUR MISSION + CURRENT TOOL) · OBJECTS (Liste +
  Suche) · SCRIPT (Ziele, Niederlage, Regeln, Sequenzen) · MISSION (Titel, Fraktion, Kampagne + Stelle, Lohn, Stadtleben,
  Weltstadt) · BRIEFING (Kopf, Text, Stimme, INTEL-Seiten, Dossiers, Karte, Waffenkammer).
- **F1-Hilfe:** oben „HOW TO BUILD A MISSION“ (6 Schritte, `editor_ui.HOW_TO`), darunter alle Tasten (`SHORTCUTS`), rollt.
- „OPEN EXAMPLE MISSION“ in der leeren INSPECT-Übersicht öffnet `ec01_welcome_to_eurocorp.json` (`EXAMPLE_MISSION`).
- Regel des Nutzers: Editor „super intuitiv“, „absolute Freiheit“, schlank – **keine Funktion entfernen**, lieber
  gruppieren/zuklappen, jede Funktion braucht Hinweistext + Live-Vorschau.

## 3. Missionsformat – was möglich ist

**Kopf:** `title`, `briefing` (Haupttext), `player_faction` (eurocorp|church|unguided; in Kampagne = Kampagnenfraktion),
`campaign` ("" | eurocorp | church), `campaign_order` (1..; n spielbar nach Sieg n-1), `world_city` (Schlüssel oder "").

**Stadt (`city`):** `base` "grid" (Rasterstadt, `blocks{"gx,gz":{archetype,type,height,district}}`, `size_blocks`) oder
"freeform" mit `layout`:
- `nodes[{id,p:[x,z]}]`, `roads[{id,a,b,pts,preset:"street",w:9,lanes:[1,1],walk:[5.5,5.5],lamps,cross,marks,seed}]`
- `houses[{id,p,yaw,size:[Front,Höhe m,Tiefe],type,door:{side,off},roof,faction,district,seed,anchor:{}, basement?, sealed?}]`
  - `door.side` 0=+Z 1=+X 2=−Z 3=−X; bei Seite 1/3 liegt die Front entlang z. Hausfront ~10,5 m von der Straßenmitte.
  - `type`: "" (generisch), `cyberlab` (großes 2-Etagen-Labor, Mods-OP), klein: `stripclub` `ripperdoc` `arkade` `nudelbar` `pfandhaus`.
  - `faction` (police|church|militia|unguided|syndicate) = **ZENTRALE**: Radar auf dem Dach, Garnison, Nachschub → `hq_down`.
  - `district`: zentrum finanz vergnuegen regierung industrie sport slums tempel wohnen (Look, Verfall).
  - `basement` 0..2 Keller; Ebenen −1/−2 in der Datei.
- `objects[{id,asset:"swo_xxxx",pos,yaw,scale,indestructible,physics,spawn}]` – Original-Modelle; Ereignis-Dinge.
  Bewährt: Relaismast `swo_0859`, Serverblock `swo_1418`, Konsole `swo_0740`, Mauer/Tor `swo_0681`, Tank `swo_0024`,
  Kisten `swo_0502/0503`, Geschütz `swo_0055`, Kuppel `swo_0142`, Raumgleiter `swo_0499`, Wrack `swo_0421`.
- `props[{id,kind,pos,yaw,spawn}]` – street_light planter bench crate bin bag bollard ad_column vending steam_vent.
- `ground` der freien Karte: concrete | dirt | asphalt_lot (Mond/Eis: dirt).

**Leben (`world`):** civilians 0..1, traffic 0..1, police bool, life_seed.

**Trupp (`squad[4]`):** pos, level, yaw, weapons[] (weapons[0] in der Hand; Gürtel z. B. medikit zählt nicht),
`disguise` (Startklon: soldier police punk zealot priest rival_agent civilian doctor hostess technician),
`disguise_unit` (Körper einer bestimmten Missionsfigur), `disguise_seconds` (0 = bis Feindtreffer).

**Einheiten (`units[]`):** `kind` person | spider | police_vehicle.
- Person: role (soldier=Miliz, police, punk, zealot, priest, rival_agent, civilian, doctor=Wissenschaftler, hostess),
  weapon, team (hostile|neutral|civilian – civilian flieht!), behavior (guard|patrol|wander), alert, health (Faktor),
  spawn (start|script), patrol{mode loop|pingpong|once, run, points[{pos,level}]}, access[{house,at}], breaks (false =
  keine Pausen), orders[].
- Spinne: role soldier, pulse_laser, darf auf Dächern stehen, Streife über Dach-/Straßenpunkte, Schwachstelle oben.
- Polizeifahrzeug: vehicle car|van|flyer, crew 1–4 (van bis 8), behavior parked|patrol|respond, team hostile|neutral.
- IDs = 4 Hex-Zeichen (Weltregel: Menschen heißen nicht, sie haben IDs; Story-Figuren mit Namen nur in Texten).

**Gegenstände (`items[]`):** weapon = Waffen-ID **oder** Missionsgegenstand `briefcase` `metal_case` `secure_case`
`data_core` (linke Hand, fällt beim Tod mit Etikett). spawn start|script.

**Zonen:** `{id,name,pos,level,radius}` – Ziele/Regeln verweisen darauf.

**Ziele (`objectives[]`):** `{text, mode all|any, when[]}` – **der Reihe nach**; ein Ziel rastet ein. `mode any` = Wahl
(„lebend raus ODER tot“, „Umspannwerk Nord ODER Süd“). Alle erfüllt → Sieg (Regeln, die beim Abschluss starten – z. B. eine
Sieg-Sequenz – halten den Sieg auf, bis sie fertig sind).

**Niederlage (`fail[]`):** Bedingungen (Vorgabe agents_dead). Mit eigenem Text besser als Regel mit `fail`-Aktion.

**Bedingungen (`{"if":…, "not":bool}`):** start · time{seconds} · dead{unit} · all_dead (feindliche) · in_zone{who,zone}
(who = any_agent | all_agents | Figuren-ID) · persuaded{unit} · taken{item} · delivered{item,zone} · flag · objective ·
agents_dead · alarm · touched{object,who,reach} (Zustand!) · destroyed{object} · damaged{object,percent} ·
counter{counter,op at_least|at_most|exactly,value} · timer{timer} · health{who,percent} · cover_blown{who,by} ·
hq_down{faction,what supply_cut|radar_down|radar_hacked|radar_destroyed|hq_destroyed} · orders_done{unit,orders} ·
orders_step{unit,orders,step} · bomb_armed{unit}.

**Aktionen (`{"do":…}`):** message · cutscene · wait · flag · alarm{units} · spawn{units,objects,items,effect} ·
move{unit,zone,run} · win · fail · remove{…} · destroy{objects} · move_object{object,offset,turn,seconds,ease,back,wait} ·
sound{file,where everywhere|zone|object} · music{file ("" = zurück)} · explode{where,zone|object,radius,damage,crater} ·
shake · kill{units} · heal{amount} (nur Agenten) · give{weapon} (nur Agenten, keine Koffer) · counter{op add|set} ·
timer{op start|stop,seconds,show,text} · rule{rule,on} (schlafende Regel `enabled:false` scharf machen) ·
orders{unit,orders} · orders_stop{unit} · detonate{unit}.

**NPC-Befehle (`units[].orders`):** `[{id:"A",name,start script|start,loop,then stay|resume|leave,steps}]`; Schritte
go{to:{zone|pos+level|item|unit|object},gait walk|run} · wait · place_bomb{weapon high_explosive|ion_mine|remote_explosive,fuse}
· pick_up{item} · drop{item|"all"} · power_off (Hauskasten → Stromnetz) · face{yaw} · leave.

**Zwischensequenzen:** `{id,name,letterbox,music,shots[{pos,zoom,yaw,pitch,move,hold,text,follow,audio,audio_volume,audio_wait}]}`
– `follow` = Figuren-ID, `text` = Untertitel, `audio_wait` hält bis Tonende. ESC/Leertaste überspringt.

**Briefing (`brief`):** codename, sender, location, time, threat (auto|low…extreme), music, voice (Sprecher des Haupttexts),
show{objectives,defeat,enemies,squad,map,targets}, pages[{title,text,image,audio}], dossiers[{thing,title,text,image}],
markers[{thing|pos,label,color}], map{auto,center,size}, armoury{choose,weapons[],max}.

**Lohn (`reward`):** credits (−1 = automatisch), replay_percent, weapons[] (Belohnung beim ersten Sieg), penalties{…}.

## 4. Fallen (beim Kampagnenbau gemessen/gelesen)

- **Fehlende Audiodatei = Prüffehler** („file not found“). Darum trägt der Generator Audio nur ein, wenn die Datei da ist.
- **`objective NOT` in derselben Auswertung:** Ziele werden VOR den Regeln geprüft. Eine Regel „X geschieht UND Ziel noch
  nicht erfüllt“ feuert nie, wenn X selbst das Ziel erfüllt. Nur für Fälle nehmen, in denen das Ziel an etwas anderem hängt
  („Vale tot UND Brücke noch nicht erreicht“).
- **`orders`-Aktion startet den Satz bei Schritt 1 neu** – nie stoppen und neu starten, um „fortzusetzen“.
- **`touched`/`in_zone` sind Zustände**: zwei Konsolen „gleichzeitig“ verlangen zwei Agenten. Lösung: je Konsole eine
  Regel mit Merker, Ziel = beide Merker.
- **Fehlschlag mit Wartezeit**: nicht `[Bedingung] → wait 25 → fail` (feuert auch, wenn der Spieler inzwischen gewonnen
  hat), sondern zweiten Countdown starten und `fail` an `[timer, objective NOT]` hängen.
- **Schutzpersonen** als `team neutral` (civilian flieht vor Schüssen). Feinde greifen eher den Trupp an als die VIP –
  Druck entsteht über Wellen (`spawn` + `move` zur Zone der VIP) und Zähler der Toten.
- **Überzeugen**: Persuadertron im Trupp nötig; überzeugte Figuren folgen ihrem Agenten → Eskorte = `in_zone(VIP, EXTRACT)`.
- **Hinweise der Prüfung** (`hint`) sind kein Fehler: „appears BY SCRIPT but no rule sends it“ = steht nur da; Merker ohne
  Abfrage = für spätere Story-Abzweigungen gesetzt.
- **Laufzeittest**: `--script` mit `Engine.set_meta("sw2_session", {"mode":"mission","path":…,"from_editor":false})` und
  `change_scene_to_file("res://node_3d.tscn")`; `main.mission_runner.units[id].spawned`. Editor: `{"mode":"editor","path":…}`
  + `res://editor.tscn`. Prüfung aller Dateien: `MissionData.validate_entries(MissionData.load_file(p))`.

## 5. Kampagnen-Generator (`tools/campaign/`)

- `python tools/campaign/build.py` – baut alle 40 Missionen neu (ÜBERSCHREIBT Editor-Änderungen an diesen Dateien!),
  legt `missions/audio/<mission>/` an, schreibt `docs/SPRECHTEXTE.md`, zählt die abgedeckten Mechaniken (Stand 86/86).
- `python tools/campaign/build.py --audio` – trägt nur vorhandene Audiodateien in die bestehenden JSON ein (Briefing-Stimme,
  Sequenz-Einstellungen nach Sequenzname, Funk-Töne hinter der passenden Meldung). Editor-Änderungen bleiben.
- Dateinamen je Mission: `briefing.mp3`, `intro_NN.mp3`, `radio_NN.mp3`, `outro_NN.mp3`, `final_NN.mp3` (nur ch20).
  Nummerierung = Reihenfolge der `say()`-Aufrufe in der Story-Funktion – **neue Zeilen nur ANS ENDE einer Art einfügen**,
  sonst passen fertige Aufnahmen nicht mehr.
- Baukasten (`engine.Mission`): `grid(cols, rows)` → `special(key, bi, bj, edge, …)` → `fill(district, skip=…)`;
  Orte `node(i,j)`, `walk(i,j,side)`, `block_center`, `door(key,out,along)`, `inside(key,dx,dz,level)`, `access(key)`;
  Dinge `agents`, `disguise`, `unit`, `squad_of`, `spider`, `police_car`, `item`, `zone`, `obj`, `prop`;
  Skript `objective`, `rule`, `intro`, `outro_and_win`, `cutscene`, `radio` (Meldung + Ton), `briefing`, `page`, `dossier`,
  `marker`, `armoury`; Regelwörter `C.*`, `A.*`, Befehlsschritte `O.*`; `common.waves`, `common.count_rules`.
- Story-Bogen: Kampagne I EuroCorp (ORDER / THE ENEMY / DOUBT), Kampagne II Church (FAITH / THE FAITH) – dieselben
  Ereignisse aus zwei Sichten; ch20 endet mit Wahl (senden / zerstören / Weiss sprechen lassen), rekonstruierter
  Zeitleiste und der Schlussszene („WHO GAVE THEM THE RIGHT?“ … „Choose.“). Thema: Systeme, die Menschen Entscheidungen
  abnehmen – keine geheime dritte Macht.
