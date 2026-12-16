# Kampagnenbalance und Nachprüfung

16. Dezember 2026 · EuroCorp und Church · Godot 4.8 beta 2

Gegnerzahl, Stärke und bestehende Zeitlimits bleiben erhalten. Die Änderungen geben dem Spieler frühere Hinweise, klare Konsequenzen bei Fehlern und zusätzliche Lösungswege. Die [erste Prüfung](KAMPAGNEN_PRUEFUNG_2026-12-16.md) und ihre JSON-Datei dokumentieren den vorherigen Stand.

## Änderungen im Spiel

| Auftrag | Was sich beim Spielen ändert |
|---|---|
| EC02, EC05, EC06, EC12, CH01, CH13 | Die Karte zeigt offene Relais, Konsolen, Scanzonen und Begleitziele. Mehrere Personen am selben Ziel teilen sich einen Ring. Die Anzeige zählt mehrteilige Ziele mit. |
| EC04, EC10 | Die Zieltexte nennen die tatsächlich geprüften Bedingungen für Polizeikontakt und Tarnung. |
| EC05 | Kern einsammeln, zwei Personen hinausbegleiten, beide Konsolen aktivieren und Personen sowie Kern zur S-Bahn bringen. Direkte Rettungen zählen auch am Ausgang. Die Tore schließen erst bei erfolgreicher Übergabe. Das Räumen des Labors ist freiwillig und gewährt einmalig bis zu 25 % Heilung. |
| EC06 | Der Kurier startet auf dem Weg. Seine tatsächliche Ankunft zählt. Bei Ausfall oder fehlender Rückmeldung nach 50 Sekunden kann ein Agent selbst zur Kirche zurückkehren. Die Gegenwelle kommt auf beiden Wegen einmal. |
| EC07, EC09, EC15, CH07 | 13 Angriffswellen erhalten neun Sekunden Vorwarnung mit Richtung. Bei Transport und Gipfel folgt ein Hinweis 30 Sekunden vor Ablauf. |
| EC11, EC14, CH14 | Pflichtkonsolen bleiben nach Kollateralschäden bedienbar. Der Schutz gilt auch für weitere als Interaktionsziel verwendete Schalter. |
| EC13, CH20 | Nur eine Entscheidung zählt. In CH20 wird die Wahl erst in der Kammer festgeschrieben. Agent 3 hat in der Standardausrüstung das Gerät für Weiss am Landeplatz. |
| EC18 | Stirbt der erste Gefangene vor der Übergabe, erklärt das Spiel sofort den Grund der Niederlage. |
| CH13 | Die frühe Anwerbung des Technikers ermöglicht die Evakuierung bei Licht. Auch dann müssen vier Menschen den Schutzraum erreichen. |

Die Ausrüstung berücksichtigt indirekte Begleitziele und die stärkere Gerätevariante für EC18. Fehlt das Gerät im Team, bekommt es ein Agent mit Platz. Bei vollem Inventar liegt es am Einstieg. In 37 Städten gibt es einen erreichbaren Laden. CH19, EC20 und CH20 haben keinen passenden Standort. Das Briefing verweist nur auf vorhandene Läden.

Neun bisher verworfene Verbindungen wurden auf EC02, EC13, EC20, CH07, CH08, CH13 und CH20 angepasst. EC08 und CH12 haben korrigierte Etagenangaben. Der [Generator](../tools/campaign/engine.py) wendet die [Anpassungen](../tools/campaign/balance.py) einmal nach dem Stadtbau an. Bei elf Karten wichen die gespeicherten Daten bereits vom Generator ab. Deshalb wurden die vorhandenen Missionen gezielt aktualisiert. Ein kompletter Neuaufbau kann weiterhin redaktionelle Änderungen überschreiben.

## Testergebnisse und Grenzen

| Prüfung | Ergebnis |
|---|---|
| Missionsdaten und Freischaltungen | 40 Missionen, 118 Hauptziele, 310 Regeln. Keine Validierungsfehler. |
| Stadtbau und Navigation | 40 Karten mit 781 Prüfpunkten, dazu 37 Ladenstandorte. Alle Läden liegen auf erreichbaren Innenflächen. |
| Missionslogik | 48 simulierte Siegvarianten und Sonderfälle in 12 Missionen bestanden. Getestet wurden unter anderem Abbruch, Fristablauf, parallele Entscheidungen und verfrühte Interaktionen. |
| Geladene Spielwelten | 13 Stichproben mit gezielt gesetzten Zuständen. Unter anderem verschwanden verwendete Markierungen, die Konsolen hielten stand und das Ersatzgerät erschien bei vollem Inventar. Der Kurier erreichte in einem separaten Lauf ab Ziel 3 selbständig sein Ziel. |
| Ausrüstung | 41 Dateien inklusive Free Roam ohne Fehler oder Hinweise. |

Die Regeltests simulieren Weltereignisse und überspringen Wartezeiten und audiovisuelle Abläufe. Der Wegtest prüft die Navigation an den gewählten Punkten. Verkehr, zerstörte Umgebung und Begleiter können die Route im Spiel verändern. Die Tests ersetzen weder vollständige manuelle Durchläufe noch eine Koop-Partie. Die Übernahme der Zielmarkierungen wurde lokal mit nachgestellten Netzwerkdaten geprüft. Die Schwierigkeit wurde nicht anhand realer Spielergruppen gemessen.

Godot meldete in den Headless-Läufen Probleme mit dem Windows-Zertifikatsspeicher, teils eine Abweichung im Grafikprofil `decay` und beim Beenden einzelner Kartenprüfungen noch referenzierte Ressourcen.

## Wiederholen

Im Projektverzeichnis mit Godot 4.8 beta 2 im Suchpfad ausführen. Für den separaten Kurierlauf setzt der Test die ersten beiden Ziele als erledigt.

```powershell
python -B tools/campaign/check_gear.py --funde
python -B -I tools/rules_check.py .
python -B -I tools/bot_check.py .
godot --headless --path . --script res://tools/bench/parse_all.gd
godot --headless --path . --script res://tools/bench/campaign_audit.gd
godot --headless --path . --script res://tools/bench/campaign_triggers.gd
godot --headless --fixed-fps 30 --path . --script res://tools/bench/campaign_sample.gd
$env:SW_LIVE_ONLY = "ec06"
$env:SW_ROUTE = "1"
godot --headless --fixed-fps 30 --path . --script res://tools/bench/campaign_sample.gd
Remove-Item Env:SW_ROUTE, Env:SW_LIVE_ONLY
```
