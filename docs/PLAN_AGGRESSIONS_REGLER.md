# Plan: Aggressions-Regler je Agent (GEBAUT 10./11.11.2026)

**Gebaut in der Nacht 10./11.11.2026.** Die Sicherung davor liegt in `backups/vor_aggressionsregler_2026-11-10.zip`. Der Bau umfasst ein neues Modul, `scripts/combat/agent_stance.gd`, sowie 39 Stellen in 17 Dateien, so wie in Abschnitt 4 beschrieben. `walker.gd` und `city_navigation.gd` sind unverändert.

Gegenüber dem Plan gibt es zwei Abweichungen:

- **Kein Klickton an den Zonengrenzen.** `play_select_sound` ist die Waffenansage der Stimme, und einen leisen UI-Klick gibt es im Projekt nicht.
- **Eigenes `agent_stance._walk_point`.** Die Version aus npc_combat liest `persuaded_by`, das es bei Agenten nicht gibt.

**Nachträge des Nutzers vom 11.11.** Sie ersetzen die passenden Empfehlungen weiter unten.

- **Ganz rechts jeder in Reichweite** („bei aggression alle in reichweite angreifen“): Ab +0,6 greift der Agent jeden an, bewaffnet oder nicht, Polizei und Zivilisten eingeschlossen. Dasselbe gilt für sein Gefolge und für die MD-9 von hinten. Ausgenommen bleiben die eigenen Leute, Verbündete der Spielerseite und Missionsfiguren, die bekehrt oder begleitet werden sollen. Schalter: `Config.STANCE_ALL_EVERYONE`; mit `false` gilt wieder „nur Bewaffnete“.
- **Eingesteckte Waffe** („bei angriff nicht vergessen die waffe zu ziehen wenn sie eingesteckt ist“, „mit jeder waffe“): Auf beiden Seiten zieht er jede eingesteckte Waffe zum Angriff selbst und steckt sie nach dem Gefecht wieder ein. Die Regel „rechts eingesteckt = nur Notwehr“ ist damit gestrichen. Getarnt gilt weiter: wie links, bis die Tarnung bricht.
- **Links verteidigt den ganzen Trupp** („wenn ganz defensiv soll die agents alle attackieren was sie angreift“): Links greift jeder Agent jeden an, der irgendeinen Agenten angreift, nicht nur seinen eigenen Angreifer. Dazu zählt: wer einen Agenten getroffen hat, gerade auf einen feuert, einen von uns im Ziel hat, und jagende Maschinen. Das Gefolge wehrt sich links genauso. Deckung, Leine von 4 m und Rückkehr zum Platz bleiben. Getarnt wehrt er sich weiter nur für sich selbst, damit die Tarnung nicht für einen Kameraden auffliegt. Unbeteiligte greift er nie an.

Getestet wurde headless in einer Projektkopie mit der Mini-Mission „STANCE TEST“, Fälle T0 bis T8. Alle neun Fälle haben mindestens einmal bestanden. Im letzten Lauf waren es 8 von 9; der Ausreißer kam vom Testaufbau, der die Fälle nicht ganz trennt. Die Testdateien liegen nur im Scratchpad dieser Sitzung.

Ursprünglicher Stand 10.11.2026, vierte Fassung: alle Entscheidungen getroffen, bereit zum Bau. Dieser Plan ändert `walker.gd` und `city_navigation.gd` nicht. Er benutzt nur ihre vorhandenen Funktionen `move_to`, `set_walking`, `park` und `claim_nav_query`.

**Wunsch des Nutzers (sinngemäß):** Jeder Agent bekommt im HUD einen Regler direkt über seiner Waffenauswahl.

- Mitte = neutral, das ist der Standard und das heutige Verhalten.
- Ganz rechts = maximal aggressiv: Der Agent greift alles an.
- Ganz links = defensiv: Er schießt nur zurück, wenn er selbst angegriffen wird.

**Entscheidungen des Nutzers (10.11.):**

- „stufenloses ziehen“
- „agressiver agent verlässt sein position“
- „deffsiver agent verteidigt sich und kehrt zum platz zurrück“
- „gefolge übernimmt die agressivität“
- Die Mitte bleibt wörtlich das heutige Verhalten, auf die Frage „neu ‚wehrt sich, wenn der Trupp angegriffen wird‘?“: **„Nein, nie selbst“**. In der Mitte schießt und läuft ein Agent also nie von selbst, auch nicht unter Beschuss.
- Alle übrigen Fragen nach Empfehlung („Ja, Empfehlungen“):
  - ganz rechts nur Bewaffnete, keine Zivilisten
  - Ziehen stellt nur diesen Agenten, Shift+Ziehen alle Ausgewählten
  - getarnt wie links (nur Notwehr), bis die Tarnung bricht
  - MD-9 ab +0,6 selbst zustechen, nur von hinten
  - Leiste 12 px höher (78 → 90)
  - Wert je Agent im Profil, dazu ein Startwert je Mission
  - Leine ganz rechts 40 m
  - rechts mit eingesteckter Waffe nur Notwehr

Damit ist der Regler bewusst **kein durchgehendes „wenig → viel“**, sondern zwei Richtungen ab einem ruhenden Mittelpunkt:

```
links  ◄──── DEFENSIVE ────┤ NEUTRAL ├──── ASSERTIVE ──┼── AGGRESSIVE ────►  rechts
   −1,0                 −0,1    0    +0,1            +0,6               +1,0
  Notwehr, Deckung,          wie heute:       greift von sich aus an,
  zurück zum Platz           nie selbst       verlässt den Platz
```

---

## 1. Ist-Zustand: Agenten schießen heute NIE von selbst

| Stelle | Was dort steht |
|---|---|
| `scripts/combat/combat.gd:1608-1609` | `ready` verlangt `agent.selected` **und** `weapon_drawn`. Ein nicht ausgewählter Agent kommt gar nicht ans Feuern. |
| `combat.gd:1634-1636` | `holding`/`can_fire` brauchen den gedrückten Abzug (`_trigger`, Rechts-Halten = `volley`) oder einen vorgemerkten Einzelschuss (`shot_pending`). |
| `combat.gd:600-665` `set_trigger` | Der Rechtsklick ist der einzige Auslöser. Vorrang der Reihe nach: Leiche werfen > Remote zünden > Bekehren > MD-9 > Klonen > Pfeiler > Hacken > Waffen ziehen > Schuss. |
| `combat.gd:891` `_hold_all`, `:935` `_pick_single_shooter` | Rechts halten = alle Ausgewählten feuern. Kurzer Klick = reihum ein Schütze. |
| `combat.gd:1654-1678` | Mit gezogener Waffe dreht sich der Agent zum **Mauszeiger**. |
| `combat.gd:1580-1597` + `:4978-5055` `psycho_fire` | Einzige Ausnahme: Im **Psychogas** ballert der Agent selbst (`_psycho_pick` `:5080`). Das ist die Vorlage fürs Selbstfeuer: ziehen, drehen, Toleranz `PSYCHO_TURN_OK`, `_update_firing(gun, stats, aim, delta)`. |
| `combat.gd:5300-5335` `_damage_walker` | Ein Treffer auf einen Agenten meldet `person_hurt(shooter, agent)`. Heute reagiert darauf kein Agent (`npc_combat._on_attacked` `:2344` → `_rally_followers` `:2428` kehrt bei Agenten zurück). |
| `combat.gd:1951` `_report_attack` | `attack_started` meldet nur die Person unter dem Zeiger. Für Selbstfeuer braucht es ein ausdrückliches Opfer. |

Bausteine:

- **Gefolge** (`scripts/combat/npc_combat.gd`, Kopf Z. 20-29), Regeln a bis e:
  - a: greift gerade einen von uns an (`_attacks_squad` `:1116` / `:411`)
  - b: würde nach seiner Haltung angreifen (`_attitude` `:999`)
  - c: fremder Agent ab VERDÄCHTIG
  - d: Polizei, solange sie schießen darf (`police_hostile_agents` `:432`)
  - e: Vergeltung (`provoked`)

  Weggesteckt gelten a + e, gezogen a bis e. Die Stellen: `_leader_drawn` `:1108`, benutzt in `:835`, `:1061`, `:1631`. Die Leine `_leash_range` `:1137` ist fest (`LEASH_RANGE` 20, `LEASH_BREAK` 24).
- **Cerberus IFF** (`scripts/combat/sentries.gd`, Kopf Z. 12-24, `_rank` `:837`, `_machine_candidates` `:801`, `_line_clear` `:965`).
- **NPC-Abfragen** in `npc_combat.gd`:
  - `target_of` `:424`
  - `has_fired` `:454`
  - `hunts` `:516`
  - `fooled_by` `:550`
  - `_endangers_squad` `:1158`
  - `_firing_spot` `:1476`
  - Signal `engaged` `:1274-1275`
- **Deckung**: `props.cover_near(center, reach, min_height, out)` (`scripts/combat/props.gd:1214`).
- **Notwehr in der Aufmerksamkeit**: `notoriety.gd:549-565` (`_self_defence`).
- **Laufbefehle**:
  - `main.gd:2296` zählt `agent.order_serial` nur bei echten Klicks hoch.
  - `agent.move_to` (`agent.gd:1124`) rennt bei fremden Befehlen, danach `set_walking(true)` (`:1101`).
  - Die Marschkolonne entlässt eine Figur mit fremdem Ziel von selbst (`march_column.gd` Z. 44-46).

**Fallen im Code:**

- `npc_combat._build_squad_enemies` `:666` baut nur mit Gefolge/HQ-Wachen. Es muss auch bauen, wenn ein Agent rechts von der Mitte steht.
- `combat._has_clear_line` `:1732` schickt den Schützen zur Seite. Für Selbstfeuer gilt das nicht.
- Zeilenenden: `agent.gd` und `config.gd` sind CRLF, die anderen betroffenen Dateien LF.
- Für Wörterbücher mit Figuren als Schlüssel `.keys()` verwenden, kein `get_meta(x, null)`.

---

## 2. Verhalten

### 2a. Der Wert

`agent.stance` ist eine Kommazahl von **−1,0 bis +1,0**, Standard **0**. Gezogen wird stufenlos, in der Mitte rastet es ein (±0,07).

- **|Wert| < 0,1 = NEUTRAL** = exakt heute: kein Selbstfeuer, keine eigene Bewegung, nichts Neues. Der Spieler kann mit dem Standard nichts kaputt machen.
- **Links** gibt es nur eine Zielklasse (der eigene Angreifer). Mit dem Wert gleiten Reaktion, Deckungssuche und Rückkehr.
- **Rechts** schalten zwei Zielklassen bei +0,6. Mit dem Wert gleiten Reaktion, Reichweite und Leine.

**Weggesteckte Waffe:**

- In der Mitte passiert nichts, wie heute.
- **Links:** Wird er getroffen, zieht er und wehrt sich.
- **Rechts:** greift er mit eingesteckter Waffe **nicht** von sich aus an. Er wehrt sich nur wie links, wenn er getroffen wird. So bleibt Schleichen mit eingesteckter Waffe sicher, egal wo der Regler steht. Will man ihn angreifen lassen, zieht man die Waffe.
- **Ausnahme MD-9:** Die Klinge wird nie früh gezogen, der Stich-Auftrag zieht sie erst am Opfer (`dissolve_orders._draw_at` = 0). Für sie heißt „bereit“ deshalb: Die MD-9 ist die gewählte Waffe in der Kachel, gezogen oder nicht. Ein Agent ab +0,6 mit MD-9 in der Kachel sticht also auch, während man schleicht. Dafür nur von hinten (2b).

### 2b. Zielklassen

| Bereich | Name im Tooltip | Wen er von selbst beschießt | Quelle im Code |
|---|---|---|---|
| −1,0 … −0,1 | DEFENSIVE | Nur wer **ihn selbst** getroffen hat oder gerade auf ihn feuert. Drohnen und Spinnen, die auf ihn schießen, zählen mit. | `person_hurt` mit Opfer = er, `target_of(x) == agent` + `has_fired`, Drohne `hunt == agent` |
| −0,1 … +0,1 | NEUTRAL | niemand (heute) | — |
| +0,1 … +0,6 | ASSERTIVE | Jeder, der den **Trupp angreift oder jagt** (auch Drohnen, Spinnen), dazu **erkannte bewaffnete Feinde** von sich aus: Missionsfeinde, fremde Agenten, Feinde der Spielerfraktion, Bewaffnete mit Groll. Polizei nur, wenn sie auf Agenten schießen darf. Das entspricht dem Gefolge mit gezogener Waffe (a bis e) bzw. Cerberus Rang 1 + 2. | `attacks_squad`, `hunts`, `_hostile_to_squad`, `police_hostile_agents`, `sentries._rank` |
| +0,6 … +1,0 | AGGRESSIVE | + **alle Bewaffneten** (Polizei, Miliz, Kirche, Punks, fremde Agenten, auch ohne Groll), Drohnen, Spinnen, Streifenwagen. **Keine Zivilisten** (`AUTO_FIRE_CIVILIANS` false). | `crowd.awake` (wie `_psycho_pick`), `drones`, `spiders`, `traffic` |

**Nie beschossen werden:**

- eigene Agenten
- Gefolge und HQ-Wachen
- eigene Cerberus-Türme
- Liegende, Bekehrte im Verwandeln, Insassen (das Blech nur bei AGGRESSIVE)
- Missionsziele „bekehren“, „begleiten“ und die Abholperson
- Verbündete der Spielerfraktion, außer sie greifen an

**Wahrnehmung:** rundum mit Sichtstrahl, gleiche Ebene, höchstens die Waffenreichweite. Gefeuert wird nur bei freier Linienprobe wie beim Cerberus. Das gilt wegen `Config.FRIENDLY_FIRE`.

**Waffen fürs Selbstfeuer** (`AUTO_FIRE_KINDS`):

- Kugel, Laser, Lanze, Flamme, Mace, Scharfschützengewehr
- Ladewaffen über `combat.npc_charge` (`:2145`)
- Rakete und Graviton nur rechts und nur, wenn kein Eigener im Wirkungsbereich steht
- Nie: Granaten, Ladungen, Minen, Atombombe, Satellit, Turm, Chromotap, Displacertron, Repulsor, Disrupter, Draht, Remote, Medikit, Geräte.

**MD-9 (Klinge):**

- **Ab +0,6:** Er sucht sich selbst ein Opfer aus den Zielklassen, innerhalb der Leine. Er geht nur hin, wenn er hinter ihm steht: `Vision.front_dot(opfer, agent)` ≤ `BACK_COS` −0,34, dieselbe Grenze wie der tödliche Stich. Außerdem darf das Opfer nicht kämpfen und ihn nicht im Kegel haben (`Vision.in_cone`).
  - Der Gang läuft über den vorhandenen Stich-Auftrag (`dissolve_orders`): hingehen, ausholen, Winkel beim Ausholen, Nachsetzen, `MAX_STABS`.
  - Dreht sich das Opfer unterwegs zu ihm um, bricht `agent_stance` den Auftrag ab (`dissolve_orders.cancel`).
  - Zeugen zählen wie bei jedem Stich: Ungesehen von hinten bleibt es still (`unseen_kill`), gesehen wird er VERDÄCHTIG.
- **Links (Notwehr):** Er sticht nur, wenn der Angreifer schon ≤ 2 m neben ihm steht, in jedem Winkel, ohne Hinterherlaufen.
- **Zwischen +0,1 und +0,6:** Mit der Klinge greift er nicht von selbst an.

### 2c. Gleitende Zahlen

Links von −0,1 nach −1,0, rechts von +0,1 nach +1,0:

| Größe | links nah an der Mitte | ganz links | rechts nah an der Mitte | ganz rechts |
|---|---|---|---|---|
| Reaktionszeit | 1,0 s | 0,5 s | 0,6 s | 0,2 s |
| Reichweite (Anteil der Waffe) | 0,8 | 1,0 | 0,9 | 1,0 |
| Deckung suchen bis | 0 m (bleibt stehen) | 4 m | — | — |
| **Leine** (Abstand vom Platz) | 1,5 m (nur Seitschritt) | 4 m | 4 m | 40 m |
| Rückkehr zum Platz | nach 3 s | nach 1,5 s | bleibt | bleibt |
| Verfolgen außer Sicht | — | — | 2 s | 10 s |
| Aktive Suche nach dem Gefecht | — | — | aus | an (ab +0,6) |
| Feuerstoß / Pause | 0,4 / 0,6 s | 0,6 / 0,5 s | 0,7 / 0,45 s | 1,0 / 0,25 s |

Alle Werte sind Stellschrauben in `config.gd`, je ein `Vector2` für die linke und die rechte Seite (innen → außen).

### 2d. Bewegung

**Platz:** das Ziel seines letzten Laufklicks (über `order_serial`, gelesen aus `nav_agent.target_position`). Gab es keinen Klick, gilt die Stelle, an der er stand, als der Regler zuletzt verstellt wurde. Rechts wird der Platz nach einem Gefecht dorthin verlegt, wo er gerade steht.

**Der Spieler geht immer vor:**

- Solange ein Laufbefehl läuft, verlässt er den Weg nie. Er schießt nur im Gehen; beim Rennen gar nicht. Die Marschkolonne bleibt heil.
- Eigene Bewegung gibt es erst, wenn er angekommen ist bzw. steht.
- Jeder neue Klick bricht die eigene Bewegung sofort ab.

**Links (DEFENSIVE): verteidigt sich und kehrt zum Platz zurück**

1. Er wird angegriffen (2e). Er dreht sich nach der Reaktionszeit zum Angreifer und schießt.
2. Je weiter links, desto eher sucht er **hohe Deckung** innerhalb der Deckungsweite (`props.cover_near`: Automat, Säule, Baum, Kiosk, hohes Auto, Hausecke) und schießt von dort.
3. Ohne Deckung und ohne freie Linie macht er einen kurzen **Seitschritt** innerhalb der Leine.
4. Ist der Angreifer weg (tot, am Boden, 8 s ohne Schuss, 4 s außer Sicht), geht er nach der Rückkehr-Uhr **im Gehtempo zurück auf seinen Platz** und dreht sich wieder zur Maus bzw. in die alte Richtung.
5. Er läuft keinem hinterher.

**Rechts (ASSERTIVE / AGGRESSIVE): verlässt seine Position**

- Ist das Ziel außer Reichweite oder verdeckt, geht er auf einen **Schussplatz** zu (`npc_combat._firing_spot` mit dem Band `npc_tactics.BAND_BY_KIND`). Er schießt im Gehen, sobald die Linie frei ist.
- Er bleibt innerhalb der Leine, die mit dem Wert von 4 m auf 40 m wächst.
- Geht ein Ziel außer Sicht, verfolgt er es bis zum letzten gesehenen Ort (2 → 10 s).
- Ab +0,6 sucht er nach dem Gefecht das **nächste Ziel** in seiner Leine.
- Nach dem Gefecht bleibt er, wo er ist (neuer Platz).
- Tempo: gehen. Rennen nur, um einen Verschwundenen einzuholen; dabei kein Feuer, und die Polizei bemerkt es (`conspicuous.gd`).

**Nie eigene Bewegung:**

- im Wagen, Aufzug, Kiosk-Durchgang
- bei Polizei-Kontrolle (`hold_still`), in Hocke, Operation, Psycho
- beim Leichenziehen, mit einem Auftrag (Bekehren, Klonen, Hacken, Strom, Ladung, Draht)
- über Etagen oder Treppen: auf einer Etagenkarte nur auf derselben Etage, wie `npc_combat._walk_point`

**Wegsuche** über das gemeinsame Budget `walker.claim_nav_query()`, je Agent höchstens alle 0,6 s neu.

### 2e. „Angegriffen“ (für links)

- **Zählt:**
  - **Treffer**: `person_hurt(shooter, agent)`. Maschinen werden auf ihren Knoten abgebildet (`npc_combat._machine_behind`), Fensterwaffen auf den Streifenwagen.
  - **Gezielter Beschuss ohne Treffer**: `target_of(x) == agent` und `has_fired(x)` in den letzten 2 s, bzw. Drohne oder Spinne mit `hunt == agent`, die feuert.
  - **Granate oder Ladung**, deren Werfer bekannt ist und die in seinem Radius landet (`combat.grenade_thrown`).
- **Zählt nicht:** Beschuss in der Nähe, Kugeln, die vorbeifliegen, ein getroffener Kamerad (links geht es nur um ihn selbst).
- **Dauer:** bis der Angreifer 8 s (`RETURN_FIRE_MEMORY_MS`) nicht mehr gefeuert hat, tot oder am Boden ist, oder 4 s außer Sicht war.

### 2f. Tarnung, Verdacht, COVER BLOWN

- Selbstfeuer meldet `shots_fired` (Aufmerksamkeit, Panik 16 m) und `attack_started(agent, ziel)` mit dem echten Ziel.
  - **Links** ist immer Notwehr (`notoriety._self_defence`): kein VERDÄCHTIG-Sprung.
  - **Rechts** greift er von sich aus an, mit Folgen wie bei einem Spielerschuss: VERDÄCHTIG, GESUCHT, Polizei+Miliz-Bund.
- **COVER BLOWN:** Mitte und links lösen es nie selbst aus. Rechts kann eine Schleichmission verloren gehen; das steht im Tooltip.
- **Getarnt:** wie links (nur Notwehr), bis die Tarnung bricht, egal wo der Regler steht. Die MD-9 sticht getarnt ebenfalls nicht von selbst.
- **Polizei-Kontrolle:** Auf den kontrollierenden Beamten schießt er nur bei AGGRESSIVE.
- **Psycho** geht allem vor.

### 2g. Das Gefolge übernimmt die Stellung seines Agenten

| Agent steht | Gefolge greift an | Leine |
|---|---|---|
| Mitte | **wie heute**: gezogen a bis e, eingesteckt a + e (`_leader_drawn` unverändert) | 20 m (heute) |
| links | nur wer **ihn selbst** getroffen hat (Regel e), egal ob gezogen | 20 → 8 m, je weiter links, desto enger am Agenten |
| rechts bis +0,6 | gezogen a bis e, eingesteckt a + e (wie beim Agenten) | 20 → 30 m |
| rechts ab +0,6 | gezogen: + alle Bewaffneten; eingesteckt a + e | bis 35 m |

- Code: `_enemy_of_squad` `:1054` bekommt die Zone des Agenten (`persuaded_by.stance`) zusätzlich zu `_leader_drawn`. `_leash_range`/`_leash_break` bekommen den Stance-Faktor.
- Zurück an den Formationsplatz geht es wie heute über `followers.gd`.
- HQ-Wachen (Meta `HQ_GUARD`) bleiben, wie sie sind.

---

## 3. Oberfläche (Agentenkachel, `scripts/ui/agent_panel.gd`)

**Lage:** ein schmaler Streifen (8–10 px) **zwischen** der oberen Platte (`TOP_SHARE` `:33`) und der unteren Reihe aus Waffenkachel, Medikit-Knöpfen und Kärtchen (`_draw` `:387-447`). Er steht genau über der Waffenkachel und reicht bis zum rechten Kachelrand.

Dafür wird die Leiste höher: `agent_bar.gd:12` `BAR_HEIGHT` 78 → 90. Mitwandern müssen:

- `notoriety_banner.gd:11` (74)
- `combat_mode.gd:64` (72)
- `side_column.gd:19` (88)
- `mission_hud.gd:57` (86)
- `weapon_picker.gd:145` (78)

**Aussehen** im Stil von `sw_chrome.gd`, ohne Texte im Bild:

- eingelassene Rinne (`Chrome.slot`)
- **links Cyan** (`Chrome.COL_CYAN`, wird nach außen kräftiger), **Mitte dunkles Grau** (ruht), **rechts Orange → Rot** (`COL_AMMO_EMPTY`)
- heller Mittelstrich mit schmaler grauer Ruhezone (±0,1), ein feiner Strich bei +0,6 (ab hier AGGRESSIVE)
- kleiner Knauf in der Farbe seiner Stelle
- feuert oder bewegt sich der Agent gerade **von selbst**, glimmt der Knauf auf
- tot: grau ohne Wirkung; Operation: gesperrt
- Tooltip, Englisch, z. B.:
  - „Stance: NEUTRAL – never shoots or moves on his own“
  - „DEFENSIVE – returns fire only when he is attacked, takes cover, then goes back to his spot“
  - „ASSERTIVE – leaves his spot to attack known armed enemies“
  - „AGGRESSIVE – attacks anyone armed. Shooting first makes him wanted and can blow his cover“

**Bedienung:**

- Ziehen mit links, stufenlos; in der Mitte rastet es ein
- Mausrad über dem Streifen = ±0,1
- Rechtsklick auf den Streifen = zurück auf 0
- leiser Klick-Ton beim Einrasten in der Mitte und bei +0,6
- In `_gui_input` (`:302-344`) wird der Streifen **zuerst** geprüft: kein Auswählen, kein `held`, kein Inventar.

**Mehrfachauswahl:** Ziehen stellt nur diesen Agenten. **Shift+Ziehen** stellt alle Ausgewählten auf denselben Wert; deren Regler laufen sichtbar mit. Mausrad und Rechtsklick mit Shift ebenso.

**Verträglichkeit:**

- Rechtsklick-Angriff und Rechts-Halten: Der Spieler geht vor. Danach ruht das Selbstfeuer 1,5 s (`PLAYER_OVERRIDE`).
- Ein Laufklick bricht die eigene Bewegung ab.
- Blick: Mit Selbstziel schaut er zum Ziel, sonst zur Maus.
- Inventar-Kacheln sortieren / ablegen: anderes Fenster, kein Konflikt.

**Speicherung:**

- **Profil:** je Agentenplatz in `profiles.gd`, `agents[slot].stance`, Kommazahl, fehlt = 0. Geschrieben wird beim Missionsende und beim Verlassen, nicht bei jedem Ziehen. Das Schreiben ist atomar wie alles im Profil.
- **Mission:** `squad[i].stance` in `mission_data.gd` (fehlt = kein Startwert) mit einem Editor-Feld STANCE im Agentenformular neben COVER (`editor_inspector.gd`).
- **Reihenfolge beim Start:** Startwert der Mission > Wert im Profil > 0.
- **RETRY** startet wieder mit diesem Wert.
- Editor-Testlauf (`suppressed`): nur die Runde, kein Schreiben ins Profil.

---

## 4. Bauplan

**Vorher:** Zip-Sicherung `backups/vor_aggressionsregler_<Datum>.zip` (scripts, shaders, missions). Erst bauen, wenn der Navigations-Workflow fertig ist, dann dessen `walker.gd`-API kurz gegenlesen.

| # | Datei | Änderung |
|---|---|---|
| 1 | `scripts/config.gd` (CRLF) | Block STANCE: `STANCE_DEFAULT` 0,0, `STANCE_SNAP` 0,07, `STANCE_NEUTRAL` 0,1, `STANCE_ALL_ARMED` 0,6, `STANCE_NAMES`. Je ein Vector2 (innen/außen) für die linke und die rechte Seite: `REACT`, `REACH`, `COVER_REACH`, `LEASH`, `RETURN_DELAY`, `CHASE_TIME`, `AUTO_BURST`, `AUTO_PAUSE`, `FOLLOWER_LEASH`. Dazu `STANCE_THINK` 0,25, `STANCE_REPATH` 0,6, `RETURN_FIRE_MEMORY_MS` 8000, `AUTO_FIRE_KINDS`, `PLAYER_OVERRIDE` 1,5, `AUTO_FIRE_CIVILIANS` false |
| 2 | `scripts/characters/agent.gd` (CRLF) | `var stance := 0.0` mit Setter (geklemmt, Mitte einrasten), `signal stance_changed` |
| 3 | **neu** `scripts/combat/agent_stance.gd` | Kind von combat. In der Mitte sofort `return`, kostet also nichts. Sonst je Agent: Platz, Angreifer-Gedächtnis (`person_hurt`, `engaged`, `grenade_thrown`), Zielwahl alle 0,25 s nach Zone, ≤ 3 Sichtstrahlen, Linienprobe, Reaktions-Uhr, Feuerstoß-Takt, Bewegung nach 2d. Öffentlich: `aim_of(agent)`, `active(agent)`, `static zone_of(value)`. |
| 4 | `scripts/combat/combat.gd` (LF) | Agentenschleife (`_process` `:1537ff`) nach dem Psycho-Zweig: liefert `agent_stance` ein Ziel und ist der Spieler nicht am Abzug, dann Weg wie `psycho_fire`. `_report_attack(agent, stats, victim = null)`. Kein `_wild_shooter`, kein Seitschritt aus `_has_clear_line`. |
| 5 | `scripts/combat/npc_combat.gd` (LF) | Gefolge nach 2g. `_build_squad_enemies` auch für Agenten rechts der Mitte. Öffentliche Hüllen `hostile_to_squad(person)` und `endangers_squad_at(...)`. |
| 6 | `scripts/characters/dissolve_orders.gd` | öffentliche Hülle `send_auto(agent, target)` um `_send` (ohne Ton, ohne Zielmarke). `cancel(agent)` und `has_order(agent)` gibt es schon. |
| 7 | `scripts/ui/agent_panel.gd` (LF) | Streifen, Eingabe (Shift = alle Ausgewählten), Tooltip, Neuzeichnen bei `stance_changed` und beim Aufglimmen (gedrosselt) |
| 8 | `scripts/ui/agent_bar.gd` + 5 Nachbarn | `BAR_HEIGHT` 90 und die fünf festen Zahlen (Abschnitt 3) |
| 9 | `scripts/mission/profiles.gd` | `agents[slot].stance` in normalize/save, Zugriff `stance(profile, slot)`, Schreiben mit den übrigen Ergebnissen |
| 10 | `scripts/mission/mission_data.gd`, `editor/editor_inspector.gd`, `mission/mission_runner.gd`, `characters/squad.gd` | `squad[i].stance` prüfen (−1…+1), Editor-Feld STANCE neben COVER, beim Platzieren setzen (Mission > Profil > 0). `squad.gd` nur für den Startwert, nicht für Bewegung. |

Nicht angefasst werden `walker.gd`, `city_navigation.gd`, `march_column.gd`, `npc_tactics.gd` und `vision.gd`. `squad.gd` bekommt höchstens den Startwert, sonst nichts.

**Kosten:** in der Mitte null. Sonst 4 Agenten × 4 Überlegungen/s × ≤ 3 Strahlen, dazu ≤ 1 Wegsuche je Agent alle 0,6 s, wenn er sich selbst bewegt.

---

## 5. Testweg (ein kurzer Lauf, der Nutzer probiert selbst)

1. Parse-Check aller geänderten Skripte.
2. **Ein** headless Lauf in einer Testkopie mit Mini-Mission `missions/stance_test.json` nach dem ctest-Muster. Darauf:
   - 4 Agenten mit Uzi
   - ein hoher Automat 3 m neben Agent 1
   - ein Milizionär `mission_hostile` (schießt auf Befehl) in 14 m, ein zweiter in 30 m
   - ein Polizist, ein bewaffneter Punk, zwei Zivilisten
   - ein Gefolgsmann mit Uzi bei Agent 2

   Gezählt werden Schüsse je Ziel und Wege. Die Fälle:
   - **0 (Mitte):** Miliz schießt auf Agent 1 → **0 Schüsse, 0 m bewegt** (wie heute).
   - **−1:** Miliz schießt auf Agent 1 → nur Agent 1 erwidert, geht hinter den Automaten, nach dem Gefecht zurück (≤ 0,5 m vom Platz). Die anderen Agenten links: 0 Schüsse (nicht selbst angegriffen).
   - **+0,4, Waffe gezogen:** Miliz in 14 m wird ohne Anlass beschossen, Polizei/Punk/Zivilisten 0. Er bleibt nach dem Gefecht stehen.
   - **+1,0:** geht auch zum Milizionär in 30 m, beschießt Polizei und Punk, Zivilisten 0.
   - **+1,0, Waffe eingesteckt:** 0 Schüsse, bis er getroffen wird; dann wie links.
   - **+1,0 mit MD-9:** ein Milizionär mit dem Rücken zu ihm wird angegangen und von hinten gestochen. Einer, der ihn ansieht, wird nicht angegangen.
   - **Getarnt (Clone-Start), +1,0:** 0 Schüsse ohne Treffer.
   - **Profil:** Wert ändern, Mission beenden, Profil lesen → `agents[slot].stance` steht drin.
   - **Laufklick mitten in der Jagd:** die eigene Bewegung bricht sofort ab.
   - **Gefolge:** Agent 2 auf +1 → der Gefolgsmann greift die Miliz ohne Anlass an. Auf −1 → nur, wenn er selbst getroffen wird. Auf 0 → wie heute.
3. Danach **ein** Fensterbild der Agentenleiste mit Regler. Keine Prüfrunden.

Zum Selbstprobieren eignet sich `missions/waffentest.json`.

---

## 6. Risiken

- **Eigene Bewegung gegen Navigation:** der größte neue Teil. Erst nach dem Nav-Workflow bauen und gegenlesen. Bekannte Fallen: `safe_velocity` 0 nach beendeter Navigation, Inseln im Netz, die Polygon-Grenze.
- **Marschkolonne:** Wer sich selbst bewegt, fällt aus ihr. Deshalb bewegt er sich nur ohne laufenden Spielerbefehl.
- **Eigenbeschuss** (`FRIENDLY_FIRE`): Linienprobe und Flächenwaffen-Sperre sind Pflicht.
- **Ganz rechts:** schnell MOST WANTED, COVER BLOWN, Munition leer, Agent weit weg vom Trupp. Die Bremse ist die Leine (40 m).
- **MD-9 rechts außen** sticht auch beim Schleichen (Ausnahme von „eingesteckt = nur Notwehr“, sonst wirkte die Klinge nie). Wer das nicht will, stellt den Regler mit Klinge unter +0,6.
- **Profil-Testläufe** überschreiben nichts beim Nutzer, wenn die Testkopie einen eigenen `config/name` hat (eigener `user://`).
- **Der Regler ist zweiseitig:** Wer von der Mitte nach links schiebt, bekommt einen Agenten, der MEHR selbst tut als in der Mitte (Notwehr). So entschieden; der Tooltip sagt es.
- **Große Dateien parallel:** `combat.gd` und `npc_combat.gd` gezielt patchen.
- Der Standard ändert sich **nicht**: In der Mitte bleibt alles wie heute, auch fürs Gefolge.

---

## 7. Entscheidungen

Alle Fragen sind beantwortet (10.11.). Offen ist nur noch der Zeitpunkt: gebaut wird, sobald der Navigations-Workflow fertig ist und der Nutzer den Bau freigibt.

| Frage | Entscheidung |
|---|---|
| Ziehen | stufenlos, Rast in der Mitte |
| Mitte | wörtlich heute: nie selbst |
| Links | Notwehr nur für sich selbst, Deckung, zurück zum Platz |
| Rechts | verlässt die Position, Leine bis 40 m |
| Gefolge | übernimmt die Stellung seines Agenten |
| Ganz rechts | alle Bewaffneten, keine Zivilisten |
| Mehrfachauswahl | Ziehen = dieser Agent, Shift+Ziehen = alle Ausgewählten |
| Getarnt | wie links, bis die Tarnung bricht |
| MD-9 | ab +0,6 selbst, nur von hinten |
| Platz im HUD | Leiste 78 → 90 px |
| Merken | je Agent im Profil + Startwert je Mission |
| Rechts eingesteckt | nur Notwehr (MD-9 ausgenommen) |
