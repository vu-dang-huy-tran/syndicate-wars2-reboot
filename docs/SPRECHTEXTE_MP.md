# SPRECHTEXTE MEHRSPIELER (Ansager der Partie)

E4a (2026-11-23), Vertrag `scratchpad e4/VERTRAG.md` 6 und 15 (Ton). Von Hand gepflegt – anders als `docs/SPRECHTEXTE.md`
(Kampagne, von `tools/campaign/build.py` erzeugt) schreibt kein Werkzeug diese Datei.

- **Stimme:** fish.audio „AI Tech Announcer“ – für den Ansager und (ab E4b) die Computer-Partner dieselbe Stimme.
- **Aufnahme:** später MIT den Nutzern (deren Konto), erst 2 Probezeilen (`pinged`, `sniper_lock`), dann alle.
- **Aufnahmeblatt:** jede Zeile mit Emotions-Tag vorn und `[pause]` am Ende (die Stille danach wird abgeschnitten).
  **Korrektur 2026-11-24:** bei Einzelzeilen (Ansager, Computer-Partner) KEIN `[pause]` am Zeilenende – es erzeugt Atem-/Klickreste
  nach der Stille; nur das Emotions-Tag vorn (`[urgent] Last two.`). Die 22 Zeilen unten wurden so neu erzeugt (Nutzer: „Ja, passt“);
  das `[pause]` in ihrer Spalte „Text“ ist nur noch Verlauf.
- **Format:** mono, 22050 Hz, 16 bit, Stille vorn/hinten weg, danach `--headless --import`.
- **Ablage:** Ansager `res://audio/sfx/announcer/<Datei>`; Computer-Partner (E4b) `res://audio/sfx/bot/<Datei>`.
- **Stille Platzhalter:** fehlt die Datei, bleibt die Zeile stumm (ohne Warnung) – das Spiel läuft gleich.
- **Code:** Schlüssel, Datei und Vorrang stehen in `scripts/ui/match_voice.gd` (`LINES`); Auslöser in beiden Rollen, in den Modi
  ELIMINATION und (seit 2026-11-24) ONSLAUGHT. Eine Zeile zugleich, Warteschlange ≤ 2, kleinerer Vorrang zuerst, Zeilen älter als 3 s
  verworfen (außer Vorrang 0); nach der Endzeile nur noch die Serienzeile (ONSLAUGHT: `ons_record`).

## Ansager (21 Zeilen aus E2 + 1 aus E4a)

| # | Schlüssel | Text (Aufnahmeblatt) | Datei | Ordner | Auslöser | Takt / Vorrang |
|---|---|---|---|---|---|---|
| 1 | `pinged` | `[calm] Your position was pinged. [pause]` | `pinged.wav` | `audio/sfx/announcer/` | erster UPLINK PING des Spiels | einmal je Spiel · 3 |
| 2 | `uplink` | `[calm] Uplink ping. [pause]` | `uplink_ping.wav` | `audio/sfx/announcer/` | jeder weitere UPLINK PING | je Ping (alle 45–60 s) · 4 |
| 3 | `sudden_death` | `[urgent] Sudden death. [pause]` | `sudden_death.wav` | `audio/sfx/announcer/` | erster Sweep = Beginn SUDDEN DEATH (nicht der Sweep von LAST TWO) | einmal je Spiel · 1 |
| 4 | `enemy_down` | `[calm] Enemy agent down. [pause]` | `enemy_agent_down.wav` | `audio/sfx/announcer/` | KILL FEED: Opfer feindlich, Täter im eigenen Team | je Abschuss · 2 |
| 5 | `agent_lost` | `[urgent] Agent lost. [pause]` | `agent_lost.wav` | `audio/sfx/announcer/` | KILL FEED: Opfer im eigenen Team | je Verlust · 1 |
| 6 | `enemy_out` | `[calm] Enemy squad eliminated. [pause]` | `enemy_squad_eliminated.wav` | `audio/sfx/announcer/` | feindliches Team aus, die Partie läuft weiter (≥ 3 Seiten) | je Team · 1 |
| 7 | `squad_out` | `[urgent] Squad eliminated. [pause]` | `squad_eliminated.wav` | `audio/sfx/announcer/` | eigener Trupp ohne Lebende, das eigene Team spielt weiter | einmal je Spiel (2-Hz-Prüfung) · 1 |
| 8 | `sniper_lock` | `[urgent] Sniper lock. [pause]` | `sniper_lock.wav` | `audio/sfx/announcer/` | LOCK an einem eigenen Agenten (an) | ≤ 1 je 6 s · 0 |
| 9 | `missile` | `[urgent] Missile inbound. [pause]` | `missile_inbound.wav` | `audio/sfx/announcer/` | MISSILE INBOUND an einem eigenen Agenten (an) | ≤ 1 je 4 s · 0 |
| 10 | `left_2` | `[calm] Player two left. [pause]` | `player_2_left.wav` | `audio/sfx/announcer/` | Spieler 2 geht (`player_gone`) | je Abgang · 2 |
| 11 | `left_3` | `[calm] Player three left. [pause]` | `player_3_left.wav` | `audio/sfx/announcer/` | Spieler 3 geht (`player_gone`) | je Abgang · 2 |
| 12 | `left_4` | `[calm] Player four left. [pause]` | `player_4_left.wav` | `audio/sfx/announcer/` | Spieler 4 geht (`player_gone`) | je Abgang · 2 |
| 13 | `takeover` | `[calm] Computer takes over. [pause]` | `computer_takes_over.wav` | `audio/sfx/announcer/` | ein Platz geht, der Computer spielt ihn weiter (Teams; ab E4a auch FFA) | je Abgang · 2 |
| 14 | `victory` | `[proud] Victory. [pause]` | `victory.wav` | `audio/sfx/announcer/` | Ende: eigenes Team gewinnt / FFA Platz 1 | Endzeile · 0 |
| 15 | `defeat` | `[grim] Defeat. [pause]` | `defeat.wav` | `audio/sfx/announcer/` | Ende: verloren / FFA letzter Platz | Endzeile · 0 |
| 16 | `draw` | `[calm] Draw. [pause]` | `draw.wav` | `audio/sfx/announcer/` | Ende DRAW | Endzeile · 0 |
| 17 | `second` | `[calm] Second place. [pause]` | `second_place.wav` | `audio/sfx/announcer/` | FFA Platz 2 (nicht letzter) | Endzeile · 0 |
| 18 | `third` | `[calm] Third place. [pause]` | `third_place.wav` | `audio/sfx/announcer/` | FFA Platz 3 (nicht letzter) | Endzeile · 0 |
| 19 | `series_won` | `[proud] Series won. [pause]` | `series_won.wav` | `audio/sfx/announcer/` | Serie entschieden, gewonnen (nach der Endzeile) | einmal · 0 |
| 20 | `series_lost` | `[grim] Series lost. [pause]` | `series_lost.wav` | `audio/sfx/announcer/` | Serie entschieden, verloren | einmal · 0 |
| 21 | `final_game` | `[urgent] Final game. [pause]` | `final_game.wav` | `audio/sfx/announcer/` | GO eines Spiels mit `game == max_games` | einmal · 2 |
| 22 | `last_two` | `[urgent] Last two. [pause]` | `last_two.wav` | `audio/sfx/announcer/` | **E4a:** LAST TWO – von ≥ 3 Seiten stehen nur noch 2 (Sweep + Banner `LAST TWO – SWEEP · 1:30 LEFT`) | einmal je Spiel · 1 |

## ONSLAUGHT (2026-11-24)

Wellenmodus (Karte DROP YARD, solo und Koop 1–4), Vertrag `scratchpad onslaught/VERTRAG.md` 7. Auslöser ist der Partie-Knoten
`MatchOnslaught` (Signal `voice(key)`, beide Rollen); `agent_lost` kommt im ONSLAUGHT aus der eigenen 2-Hz-Prüfung von `match_voice.gd`
(weniger lebende Agenten im eigenen Trupp). Endzeile aus `over.kind == "onslaught"` und `over.why` (OVERRUN → `ons_overrun`, sonst
`ons_ended`), danach `ons_record` bei NEW BEST; jede Endzeile je Partie einmal. Musik: Bosswelle (`ons_boss`) schaltet die SD-Musik an,
Wellenende (`ons_cleared`) zurück zur Playlist.

- **Stimme:** fish.audio „AI Tech Announcer“, mono 22050 Hz, 16 bit, Stille vorn/hinten weg (wie die 22 Zeilen oben).
- **KEIN `[pause]` am Zeilenende** – nur das Emotions-Tag vorn.
- **Aufnahme später mit den Nutzern;** bis dahin gibt es KEINE Platzhalter-Dateien – fehlt die Datei, bleibt die Zeile still
  (`ResourceLoader.exists`), das Spiel läuft gleich.

| # | Schlüssel | Text (Aufnahmeblatt) | Datei | Ordner | Auslöser | Vorrang |
|---|---|---|---|---|---|---|
| 23 | `ons_hold` | `[calm] Hold the line.` | `ons_hold_the_line.wav` | `audio/sfx/announcer/` | GO (Beginn der Vorbereitung) | 2 |
| 24 | `ons_wave` | `[urgent] Wave incoming.` | `ons_wave_incoming.wav` | `audio/sfx/announcer/` | Wellenbeginn (nicht Boss) | 2 |
| 25 | `ons_boss` | `[urgent] Spider inbound.` | `ons_spider_inbound.wav` | `audio/sfx/announcer/` | Bosswelle (jede fünfte) | 1 |
| 26 | `ons_rivals` | `[urgent] Rival agents inbound.` | `ons_rival_agents.wav` | `audio/sfx/announcer/` | Welle mit Shuttle-Gegnern (Rivalen) | 1 |
| 27 | `ons_cleared` | `[calm] Wave cleared.` | `ons_wave_cleared.wav` | `audio/sfx/announcer/` | Wellenende | 2 |
| 28 | `ons_supply` | `[calm] Supply drop inbound.` | `ons_supply_drop.wav` | `audio/sfx/announcer/` | Nachschub-Kiste bestellt | 3 |
| 29 | `ons_marked` | `[calm] Last hostiles marked.` | `ons_last_hostiles.wav` | `audio/sfx/announcer/` | Nachzügler markiert (≤ 3 übrig seit 25 s) | 3 |
| 30 | `ons_last_agent` | `[urgent] Last agent standing.` | `ons_last_agent.wav` | `audio/sfx/announcer/` | im Team lebt nur noch 1 Agent (einmal) | 1 |
| 31 | `ons_triple` | `[proud] Triple kill.` | `ons_triple_kill.wav` | `audio/sfx/announcer/` | TRIPLE KILL (nur beim Besitzer des Schützen) | 2 |
| 32 | `ons_overrun` | `[grim] Overrun.` | `ons_overrun.wav` | `audio/sfx/announcer/` | Ende OVERRUN (kein Agent lebt mehr) | 0 |
| 33 | `ons_ended` | `[calm] Run ended.` | `ons_run_ended.wav` | `audio/sfx/announcer/` | Ende über END RUN | 0 |
| 34 | `ons_record` | `[proud] New record.` | `ons_new_record.wav` | `audio/sfx/announcer/` | Ende mit NEW BEST (nach overrun/ended; nicht mit Cheats) | 0 |
| – | `agent_lost` | (vorhanden, Zeile 5) | `agent_lost.wav` | `audio/sfx/announcer/` | eigener Agent stirbt | 1 |

## Musik und Stiche (keine Stimme)

| Schlüssel | Datei | Auslöser |
|---|---|---|
| SD-Musik | `res://audio/music/swars_audio_track_04_mq.mp3` (*Startwert*) | Beginn SUDDEN DEATH |
| Stich Sieg | `res://audio/music/sting_victory.wav` (stiller Platzhalter) | Ende: Sieg / Platz 1 |
| Stich Niederlage | `res://audio/music/sting_defeat.wav` (stiller Platzhalter) | Ende: Niederlage / letzter Platz |

## Computer-Partner (E4b)

Etwa 25 Zeilen der Computer-Partner (`BOT CHATTER`) und der Ping-Ton kommen mit E4b (Vertrag 8.4) in eine eigene Tabelle hier –
Ordner `audio/sfx/bot/`, dieselbe Stimme, ebenfalls stille Platzhalter bis zur Aufnahme.
