# Kampagnenprüfung

> Historischer Prüfstand vor den Korrekturen. Die Ergebnisse nach der Überarbeitung stehen in [Kampagnenbalance und Nachprüfung](KAMPAGNEN_BALANCE_2026-12-16.md).

Stand 16. Dezember 2026 · Godot 4.8 beta 2 · Einzelspieler · EuroCorp und Church

**Beide Kampagnen haben durchgängige Freischaltketten.** In den Regeltests erreichten alle 40 Missionen mit den jeweils passenden Ereignissen den Sieg. Vier Missionen können bei bestimmten Spielverläufen ohne Sieg und ohne automatische Niederlage weiterlaufen. Weitere Fehler betreffen die Beschreibung eines Pflichtziels, zerstörbare Konsolen und die Auswahl der Enden.

## Zuerst beheben

| Mission | So entsteht die Sackgasse | Beobachtung und empfohlene Korrektur |
|---|---|---|
| EC06 False Flag | Kurier 9E1D geht verloren, bevor er seinen Auftrag erfüllt. | In der geladenen Welt blieb Ziel 3 aktiv. Nur die Regel BOMB SET setzt `retaliation`. Bei dauerhaftem Ausfall einen Ersatzweg oder eine sofortige, begründete Niederlage vorsehen. |
| EC14 C3 | Alpha oder Beta wird zerstört, solange die zugehörige Interaktion noch aussteht. | Beide Objekte sind zerbrechlich. In der Spielwelt wechselte die Berührungsprüfung nach der Zerstörung von wahr auf falsch. Beide Terminals bis zur Aktivierung schützen. |
| EC18 The Prisoner Exchange | Der erste Gefangene 6B2F stirbt vor Erreichen des Platzes. | Ziel 1 bleibt offen, Weiss erscheint nie. Die Verlustregel prüft ausschließlich Weiss. Wie in CH18 den Verlust des ersten Gefangenen bis zur Übergabe abfangen. |
| CH13 The Blackout | Der Spieler überzeugt 7EC0 vor Auftragsschritt 2. | Die Freigabe beendet den Auftrag. Der lebende NPC erfüllt auch die Ersatzbedingung `dead` nicht. Im Regeltest blieb das erste Ziel selbst mit sechs Geretteten offen. Einen alternativen Auslöser für das Ereignis ergänzen. |

Die Tests setzen gezielt einzelne Zustände in temporären Spielwelten. Sie zeigen die Folgen des Zustands, aber nicht, wie häufig Spieler ihn im normalen Spiel erreichen.

### EC06 mit lebendem Kurier

Die Stichprobe startete mit zwei als abgeschlossen markierten Zielen und ließ den Runner den Auftrag regulär starten. 9E1D bewegte sich von (−20, 46) horizontal nur um etwa 0,67 m. Der nächste Punkt auf dem Wegenetz liegt 3,5 m vom vorgesehenen Start entfernt. Die Platzierung korrigiert höchstens 3 m. Nach mehr als 40 Sekunden meldete Godot Schritt 1 als unerreichbar und übersprang ihn. Nach 60,1 Sekunden war Ziel 4 freigegeben, obwohl der Kurier die Zielzone nicht erreicht hatte. Das ist ein zusätzlicher Ablauf- und Darstellungsfehler. Startpunkt auf dem begehbaren Weg platzieren und die tatsächliche Ankunft separat prüfen.

## Einkauf in der Kampagne

**Auf keiner der 40 Kampagnenkarten ist eine Armoury eingetragen.** Alle verwenden das freie Kartenformat. Der [Hausbau](../scripts/world/freeform/house_builder.gd#L163) übernimmt dort den Gebäudetyp aus der Karte. Die zufällige Platzierung aus Free Roam greift nicht. Das [Briefing](../scripts/ui/briefing_screen.gd#L2441) verweist trotzdem auf einen Laden in der Stadt. Fehlende Ausrüstung lässt sich also in der laufenden Kampagnenmission nicht auf diesem Weg beschaffen. Für jeden Auftrag die Pflichtgeräte unabhängig vom Besitz bereitstellen. Falls Einkauf gewollt ist, passende Ladenstandorte im Kampagnengenerator festlegen. Den Briefinghinweis an tatsächlich vorhandene Läden koppeln.

## Weitere Befunde

- **EC05** verlangt zwingend das als optional beschriftete Ziel 21B0. Der Runner prüft Ziele der Reihe nach. Die Siegregel lässt zwar das dritte Ziel aus, das vierte kann davor aber nicht abgeschlossen werden. Das Bonusziel aus der Hauptkette lösen oder als Pflichtaufgabe beschriften. Zusätzlich zählt `outside` nur die beiden Schleusenzonen. Bei zwei geretteten Personen allein werden die Konsolen noch nicht freigeschaltet.
- **EC11 und CH14** haben dieselbe Schwachstelle wie EC14. Das Spiel erkennt zerstörte Konsolen nicht mehr als berührbar. In diesen beiden Missionen führt der reguläre Zeitablauf schließlich zur Niederlage. Schutz oder ein direkter Hinweis mit Fehlabschluss würde die Wartezeit vermeiden.
- **CH20** bietet LISTEN im Briefing an. Weiss steht etwa 174 m vom Kern entfernt, bewacht seinen Startpunkt und hat keinen Folgeauftrag. Die Missionsausrüstung enthält kein Überzeugungsgerät. Mit geeigneter eigener Ausrüstung kann es einen Weg geben. TRANSMIT und DESTROY bleiben Alternativen. Weiss sollte automatisch folgen oder das nötige Gerät sollte gestellt werden.
- **CH20 und EC13** können mehrere Entscheidungen zugleich registrieren. In CH20 wurden beide Flags für Zerstörung und Übertragung bereits vor dem ersten abgeschlossenen Ziel gesetzt. In EC13 waren bei gleichzeitigen Ereignissen beide Flags aktiv. Die Wahl erst in der passenden Phase zulassen und nach der ersten gültigen Entscheidung festschreiben.
- **Eigene Ausrüstung** wird durch `BriefingData.mission_gear` nur bei expliziten `persuaded`-Bedingungen geprüft. Begleitziele mit `in_zone` fehlen dort. Das betrifft insbesondere EC05, EC07, EC15, CH04, CH07 und die Wahl in CH20. Bei EC18 erfasst der automatische Hinweis nur Weiss, obwohl der erste Gefangene als Priester das stärkere Gerät braucht. Für EC18 ist die Missionsausrüstung korrekt. Der vorhandene Ausrüstungstest meldet für 41 Dateien inklusive Free Roam keine Fehler, er prüft diese indirekten Anforderungen nicht.
- **Kartenbau** verwirft neun Verbindungen auf sieben Karten. Die betroffenen Kennungen stehen in den Tabellen. In EC20 und CH20 passt die Öffnung an einem Ende der beiden Tunnel nicht in die Wand. Im Wegtest blieb für alle Pflichtzonen ein Zugang vorhanden. In EC08 und CH12 weichen die gespeicherten Stockwerksnummern von der aus der Höhe ermittelten Ebene ab. Die Prüfung des Aufzugswegs ergab dort keine Sperre.

## Prüfumfang und Grenzen

1. Godot hat die 40 Dateien normalisiert und validiert. Der Validator meldete 16 Hinweise und keine Fehler. Für beide Kampagnen wurden Reihenfolge, Niederlage, Sieg, Neuladen des Testprofils und nächster Eintrag bis zum Finale geprüft.
2. Alle 40 Karten wurden mit dem Stadtgenerator und der Navigation des Projekts aufgebaut. 781 Prüfpunkte umfassen 160 Agentenstarts, 489 Figurenpositionen inklusive späterer Spawns, 75 Zonen, 15 Gegenstände und 42 referenzierte Objekte. Für 46 Positionen über oder unter dem Erdgeschoss wurde zusätzlich die Verbindung ab dem Aufzug geprüft. Die Prüfung startet am ersten Agenten und verwendet den nächsten Navigationspunkt. Auffällige Routen wurden mit der unbegrenzten Wegsuche aus `Walker.jam_path` nachgeprüft. Ein gültiger Pfad garantiert keinen störungsfreien Lauf mit Verkehr, Begleitern oder veränderter Karte.
3. Der originale Missionsrunner prüfte 117 Ziele und 286 geladene Regeln in 47 positiven Varianten, ergänzt durch negative Fälle. Simuliert sind Weltereignisse wie Ankunft, Objektstatus und die Ergebnisse von NPC-Aufträgen. Der Test überspringt audiovisuelle Abläufe und Warteaktionen. Er lässt die eigentliche Zielreihenfolge, Regelbedingungen, Zähler, Flags und Timer vom Spiel auswerten. Er deckt nicht jede Regelkombination ab.
4. In elf zusätzlich geladenen Missionswelten wurden einzelne kritische Zustände im Editor-Testmodus untersucht. In beiden Missionen 19 existierte nach dem verzögerten Aufbau das verlangte Hauptquartier mit aktivem Radar. Für CH13 und CH17 wurden die Agenten am Start tatsächlich bewegt. Kein vollständiger manueller Durchlauf, kein Koop-Test und keine Bewertung des Schwierigkeitsgrads.
5. Die Headless-Läufe meldeten beim Start einen Zertifikatsspeicherfehler und beim Beenden teils noch referenzierte Godot-Objekte. Im Serienlauf gab es zusätzlich eine Warnung zum Grafikprofil `decay`. Daraus lässt sich kein bestimmter Kampagnenfehler ableiten.

## Einzelbefunde

**OK** bedeutet, dass die geprüften Abläufe keinen konkreten Fehler zeigten. **Blockade** bezeichnet einen Spielzustand ohne regulären Fortschritt oder automatische Niederlage. Die Spalte **Ziele / Varianten** zählt Hauptziele und positive simulierte Regelpfade.

### EuroCorp

| Mission | Ziele / Varianten | Befund | Einzelprüfung |
|---|---:|---|---|
| [EC01 · WELCOME TO EUROCORP](../missions/ec01_welcome_to_eurocorp.json) | 5 / 2 | OK | Beide Voss-Varianten führen zu Forschung und Abgabe. Zwei gesetzte Voss-Flags werden später nicht gelesen. |
| [EC02 · THE UNGUIDED](../missions/ec02_the_unguided.json) | 4 / 1 | Karte | Die drei Relais zählen einzeln. Für 4D2E gibt es einen Verlustpfad. Tunnel UG003 entfällt wegen 0,51 m Höhenversatz. |
| [EC03 · HARBINGER](../missions/ec03_harbinger.json) | 5 / 2 | OK | Beide Varianten des zweiten Ziels geprüft, Patrouillenende sowie 100-s-Timer. Die Erkennung der Leiche wurde nicht spielerisch getestet. |
| [EC04 · THE PERFECT ACCIDENT](../missions/ec04_the_perfect_accident.json) | 2 / 1 | Regel | Ziel 2 verlangt nur Vales Tod. Die Niederlagen prüfen die Brücke und Polizeientdeckung. Eine Unfallursache prüft das Spiel nicht. |
| [EC05 · CONTAINMENT](../missions/ec05_containment.json) | 4 / 1 | Fehler | Ziel 21B0 ist als optional beschriftet und sperrt dennoch die Abgabe. Beide Konsolen verlangen zusätzlich zwei registrierte Schleusenpassagen. |
| [EC06 · FALSE FLAG](../missions/ec06_false_flag.json) | 4 / 1 | Blockade | Fehlt Kurier 9E1D vor seinem Auftrag, bleibt Ziel 3 offen. Es gibt keinen zweiten Auslöser für retaliation. |
| [EC07 · THE PROTECTED](../missions/ec07_the_protected.json) | 2 / 1 | Ausrüstung | Nach 240 s muss Miriam zur Abholung. Die Missionsausrüstung enthält ein Überzeugungsgerät. Eigene Ausrüstung wird dafür nicht geprüft. |
| [EC08 · THE HOSTAGE](../missions/ec08_the_hostage.json) | 3 / 1 | Karte | Zelle und Renn liegen beide auf der erkannten Ebene 3, in der Datei auf Ebene 2. Der Aufzugsweg funktioniert rechnerisch. Alle vier Verstärkungspositionen sind mit der Spiel-Wegsuche erreichbar. |
| [EC09 · THE NINE](../missions/ec09_the_nine.json) | 1 / 1 | OK | Der Gipfel dauert 300 s. Der dritte Verlust im Vorstand löst die Niederlage aus. Die Angriffswellen wurden nicht in Echtzeit ausgespielt. |
| [EC10 · START A WAR](../missions/ec10_start_a_war.json) | 2 / 1 | Regel | Ziel 1 prüft nur den Tod von 9C1A. Die Enttarnungsregel greift nur vor Zielabschluss. Gleichzeitig eintretende Enttarnung und Tod lassen Ziel 2 beginnen. |
| [EC11 · THE WRONG MAN](../missions/ec11_the_wrong_man.json) | 3 / 1 | Fehler | Konsole 2108 wird nach Zerstörung nicht mehr erkannt. Nach der Abgabe laufen 180 s bis zur Razzia und dann 30 s bis zur Niederlage. |
| [EC12 · THE MOLE](../missions/ec12_the_mole.json) | 2 / 2 | OK | Drei Scans schalten das Erscheinen von 7E05 frei. Beide Alternativen der letzten Aufgabe passieren den Regeltest. |
| [EC13 · BLACKOUT](../missions/ec13_blackout.json) | 1 / 2 | Regel | Beide Varianten der Abschaltung funktionieren. Gleichzeitige Auslösung setzt beide Entscheidungsflags. Brücke 2149 entfällt wegen 1,22 m Höhenversatz. |
| [EC14 · C3](../missions/ec14_c3.json) | 4 / 1 | Blockade | Alpha 20AC und Beta 20AD sind zerstörbar. Der Verlust eines noch benötigten Terminals verhindert den Fortschritt zum Archiv. Kein Zeitlimit oder Ersatzweg. |
| [EC15 · THE LAST WITNESS](../missions/ec15_the_last_witness.json) | 2 / 1 | Ausrüstung | Nach 150 s und der letzten Angriffswelle muss Weiss zum Transport. Eigene Ausrüstung kann ohne das dafür vorgesehene Gerät starten. |
| [EC16 · THE CURE](../missions/ec16_the_cure.json) | 3 / 1 | Hinweis | Drei stationäre Ziele. Bei zwei liegen die Mittelpunkte auf isolierten Flächen. Zugängliche Punkte liegen ca. 4 m daneben. Keine Berührung verlangt. |
| [EC17 · SUBJECT 117](../missions/ec17_subject_117.json) | 2 / 1 | OK | Überzeugung und Begleitung von 0117 sind nacheinander erreichbar. Ihr Tod löst eine Niederlage aus. |
| [EC18 · THE PRISONER EXCHANGE](../missions/ec18_the_prisoner_exchange.json) | 3 / 1 | Blockade | 6B2F muss leben, um den Austausch zu starten. Geht er vor Ziel 1 verloren, läuft die Mission ohne Weiss weiter. |
| [EC19 · THE CODEX](../missions/ec19_the_codex.json) | 4 / 1 | OK | Kathedralenradar und Tresor geprüft. Die Regel verlangt den Radarzustand destroyed. Nur hacked genügt nicht. |
| [EC20 · ORBITAL](../missions/ec20_orbital.json) | 3 / 1 | Karte | Beide Nebentunnel 2038 und 2039 werden beim Bau verworfen. Der Weg zur Kammer bleibt verfügbar. Zum Abschluss müssen alle lebenden Agenten hinein. |

### Church

| Mission | Ziele / Varianten | Befund | Einzelprüfung |
|---|---:|---|---|
| [CH01 · THE AWAKENED](../missions/ch01_the_awakened.json) | 2 / 1 | OK | Sechs mögliche Rettungen, vier nötig. Beim dritten Verlust greift die Niederlage. Die Figuren erhalten einen Bewegungsauftrag. |
| [CH02 · THE DEFECTOR](../missions/ch02_the_defector.json) | 4 / 1 | OK | Voss und Beweis müssen gleichzeitig im Zielbereich sein. Beide Bedingungen und der Weg zur Abgabe sind vorhanden. |
| [CH03 · HARBINGER](../missions/ch03_harbinger.json) | 3 / 1 | OK | Beide Gegenstände und der Weg zum Wagen sind erreichbar. Der vierte Auftragsschritt des Ermittlers löst die Niederlage aus. |
| [CH04 · THE MAN WHO KNEW TOO MUCH](../missions/ch04_the_man_who_knew_too_much.json) | 3 / 1 | Ausrüstung | Vales eigene Route endet an der Brücke. Für den Weg zum Auto ist das Überzeugungsgerät in der Missionsausrüstung vorgesehen, bei eigener Auswahl fehlt die Prüfung. |
| [CH05 · THE EXTRACTION](../missions/ch05_the_extraction.json) | 3 / 1 | OK | Miriams Position, Überzeugung, Abholung und Verlustregel geprüft. |
| [CH06 · THE FALSE FLAG](../missions/ch06_the_false_flag.json) | 3 / 1 | OK | Vier Kisten, Begleitschutz und Rückkehr sind als Pflichtziele verkettet. |
| [CH07 · THE PROTECTED](../missions/ch07_the_protected.json) | 2 / 1 | Ausrüstung | Transport nach 240 s. Begleitung mit eigener Ausrüstung ungeprüft. Brücke 21EB entfällt, da die angesprochenen Etagen nicht nutzbar sind. |
| [CH08 · THE HOSTAGE](../missions/ch08_the_hostage.json) | 2 / 1 | Karte | Renn und die Tempelzone sind erreichbar. Brücke 2078 entfällt wegen 0,36 m Höhenversatz. |
| [CH09 · THE NINE](../missions/ch09_the_nine.json) | 3 / 1 | OK | Mast, sieben skriptgesteuerte Gegner und Ausgang sind mit der Wegsuche des Spiels erreichbar. Die erste Standardabfrage hatte Wege zu früh abgebrochen. |
| [CH10 · THE WAR](../missions/ch10_the_war.json) | 4 / 1 | OK | Der Zähler stopped hat zwei Auslöser. Die Regel BOMBER DOWN benötigt zusätzlich dead, der Editorhinweis zum automatischen Start ist hier irreführend. Die Zeitüberschreitung führt zur Niederlage. |
| [CH11 · THE WRONG MAN](../missions/ch11_the_wrong_man.json) | 2 / 1 | OK | Mercer, Gerät, Abholzone und Verlustregel vorhanden. |
| [CH12 · THE HERETIC](../missions/ch12_the_heretic.json) | 3 / 1 | Karte | 5E7A wird im Gebäude auf Ebene 2 statt Dateiebene 1 erkannt. Drei weitere Figuren liegen ebenfalls eine Ebene höher. Zugang und Gerät der Stufe 2 vorhanden. |
| [CH13 · THE BLACKOUT](../missions/ch13_the_blackout.json) | 2 / 2 | Blockade | Bei vorzeitigem Überzeugen von 7EC0 entfällt Auftragsschritt 2. Die Alternative dead bleibt ebenfalls falsch. Alle vier Startplätze bestanden den Bewegungstest. Brücke 2149 entfällt. |
| [CH14 · THE C3 ARCHIVE](../missions/ch14_the_c3_archive.json) | 3 / 1 | Fehler | Konsole 20AC lässt sich vor der Benutzung zerstören. Dann kann das Archivziel nicht fortschreiten. Der 300-s-Timer beendet die Mission später. |
| [CH15 · WEISS](../missions/ch15_weiss.json) | 3 / 1 | OK | Weiss erreichen, überzeugen und zum Transport bringen. Der Verlust wird erkannt. |
| [CH16 · THE CURE](../missions/ch16_the_cure.json) | 3 / 1 | Hinweis | Vier feste Ziele mit isolierten Mittelpunkten. Begehbare Punkte liegen jeweils rund 4 m daneben. Keine Berührung verlangt. Formel und Abgabe erreichbar. |
| [CH17 · SUBJECT 117](../missions/ch17_subject_117.json) | 3 / 1 | Hinweis | Zwei Startpunkte zeigen beim direkten Wegtest rund 1 m Abweichung. Im geladenen Spiel konnten sich alle vier Agenten bewegen. |
| [CH18 · THE PRISONER EXCHANGE](../missions/ch18_the_prisoner_exchange.json) | 3 / 1 | OK | Anders als EC18 erkennt diese Mission den Verlust des ersten Gefangenen vor der Übergabe. Der zweite Gefangene hat ebenfalls eine Verlustregel. |
| [CH19 · THE CODEX](../missions/ch19_the_codex.json) | 4 / 1 | OK | Das Versorgungsziel verlangt supplies=false. Zusätzlich sind beide festen Ziele, Startcodes auf Ebene 2 und das Shuttle im Regelablauf enthalten. |
| [CH20 · THE LAST TRANSMISSION](../missions/ch20_the_last_transmission.json) | 3 / 3 | Fehler | Weiss startet als Wache ohne Folgeauftrag. Das Startteam hat kein Überzeugungsgerät. Mehrere Abschlussentscheidungen können vor der eigentlichen Wahl auslösen. Zwei Nebentunnel fehlen wie in EC20. |

## Nachprüfung

Die Tests liegen unter [tools/bench](../tools/bench/). Die Kartenprüfung erzeugt für jede Mission zwei JSON-Dateien unter `%TEMP%\sw_campaign_audit`. Die Tests für die Zielauswertung und die Stichproben schreiben ihre Ergebnisse ins Godot-Protokoll. Die Messwerte dieses Laufs sind im [Prüfprotokoll](KAMPAGNEN_PRUEFUNG_2026-12-16.json) zusammengefasst.

```powershell
python -B tools/campaign/check_gear.py --funde
godot --headless --path . --script res://tools/bench/campaign_audit.gd
godot --headless --path . --script res://tools/bench/campaign_triggers.gd
godot --headless --path . --script res://tools/bench/campaign_sample.gd
$env:SW_LIVE_ONLY = "ec06"
$env:SW_ROUTE = "1"
godot --headless --fixed-fps 30 --path . --script res://tools/bench/campaign_sample.gd
Remove-Item Env:SW_ROUTE, Env:SW_LIVE_ONLY
```

Die Auswertung der Regeln steht in [mission_runner.gd](../scripts/mission/mission_runner.gd#L2228). Weitere maßgebliche Stellen sind die [Interaktionsprüfung](../scripts/mission/mission_objects.gd#L312), der [Abbruch bei NPC-Übernahme](../scripts/mission/mission_runner.gd#L1769), das [Überspringen eines unerreichbaren Wegpunkts](../scripts/mission/unit_orders.gd#L596) und die [Erkennung der Missionsausrüstung](../scripts/mission/briefing_data.gd#L877). Bei einer Korrektur auch die Generatoren [EuroCorp](../tools/campaign/story_eurocorp.py) und [Church](../tools/campaign/story_church.py) anpassen, damit ein erneuter Kartenbau sie beibehält.
