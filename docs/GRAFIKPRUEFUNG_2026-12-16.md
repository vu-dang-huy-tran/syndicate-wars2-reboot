# Grafik und Bedienbarkeit der Kampagnen

16. Dezember 2026 · Godot 4.8 beta 2 · Windows · Vulkan Forward+ · GeForce RTX 3090

[Acht Szenen im direkten Vergleich](grafikvergleich.html) · [F10 mit laufendem Funktext](../screenshots/graphics_review/ec05_graphics_1280x720.png) · [Kampagnenbalance und frühere Spieltests](KAMPAGNEN_BALANCE_2026-12-16.md)

## Was im Spiel auffiel

| Bereich | Befund und Korrektur |
|---|---|
| Sichtmodi | Bei 34 von 40 Missionsstarts überschnitten sich die vorgesehenen Flächen für Sichtmodi und Zoom. Wie viel davon sichtbar war, hing vom Zoom ab. In EC03, EC05 und EC06 lag ein Teil der Bedienelemente außerhalb der anklickbaren Fläche, in EC05 und EC06 auch über Agent 1. Drei beschriftete Schalter und die Zoomanzeige sitzen jetzt nebeneinander über der Karte. |
| Ziele | Dunkle Folgeschritte verschwanden auf hellem Untergrund. Mehr Kontrast, ein Zähler und eine größere Schrift für den aktuellen Schritt erleichtern die Orientierung. Bei Platzmangel verschwinden zuerst erledigte Schritte, dann die am weitesten entfernten künftigen Ziele. Alle Aufgaben bleiben im Missionsablauf erhalten. |
| Minikarte | Der Standardname „Downtown“ erschien sogar auf dem Mond. In der Kampagne steht hier nun der Missionsort. Dicht beieinander stehende Agenten teilen sich eine Beschriftung. Die Positionspunkte bleiben einzeln. |
| Briefing | Mehrere Nummern lagen am selben Ort. Bei Platzmangel wandern sie mit einer Verbindungslinie an eine freie Stelle. Das ursprüngliche Ziel bleibt anwählbar. Zusatztext kann entfallen, wenn er keine freie Position findet. Die interne Kartenbezeichnung „Free Map“ entfällt in der Kampagne. |
| Transparenz | Rechteckige Hintergründe an den Ausrüstungssymbolen und durchscheinende helle Konturen im Hologramm minderten die Lesbarkeit. Die Anzeige maskiert die Symbole und dämpft den Hintergrund. Die gespeicherten Bildschirmbilder allein erlauben keine Aussage über jeden einzelnen Alphakanal im Spiel. |
| Röntgensicht und Auswahl | Die Röntgenansicht überstrahlte Figuren und ihre Nummern. Die Konturen bleiben jetzt getrennt, die Nummern liegen über dem Effekt. Am Hang in CH13 war der Auswahlring abgeschnitten. Er folgt nun der Geländeneigung und zeigt die Blickrichtung. |
| Regen | Auf nassem Asphalt verzerrten Wellen die Reflexionen stark. Je kleiner die Tropfenringe im Bild werden, desto schwächer wirken sie auf die Oberfläche. Begehbare Wasserbecken haben weiterhin eigene Wellen. |
| Grafikoptionen | Die F10-Tafel sitzt rechts, lässt Platz für Karte und Zieltafel und bricht lange Messwerte um. Bei geöffnetem Fenster nutzen Durchsagen den Zwischenraum. Während eines Countdowns hat dieser Vorrang vor dem Meldungsverlauf. Der Startabgleich für Stadtverschleiß und Lichtspuren liest den zuletzt gesetzten Wert der Welt. Die frühere Warnung zu `decay` blieb beim erneuten EC05-Start aus. |

## Nachprüfung

| Test | Ergebnis |
|---|---|
| HUD | 40 Missionen aus EuroCorp und Church, 118 Ziele jeweils mit und ohne Strafkosten. Alle 236 Layouts bestanden die Prüfung der Anordnung und der Schaltflächen bei 1280 × 720, intern 1152 × 648. Die Zieltafel wird mit simuliertem Missionsfortschritt und den Maßen der Minikarte gezeichnet. |
| Briefing | 40 Karten in zwei Größen, 262 Nummernpositionen. Keine Überschneidung zwischen Nummern und keine Nummer außerhalb des Kartenbereichs. Auf den großen Karten wurde die Zielzuordnung in der Mitte jeder Nummer geprüft. |
| Spielaufnahmen | 55 vorher, 56 nachher einschließlich F10. Menü in 1024 × 768, 1280 × 720, 1920 × 810 und 1920 × 1080. Spielwelten in EC01, EC05, EC12, CH13, CH20 und Free Roam. Die Aufnahmen stammen aus getrennten Läufen. Verkehr, Wetter, Animationen und Zufallskarten können abweichen. |
| Weitere Tests | 444 Skriptdateien ohne Parserfehler. Glas G1 und G2, Untergrund, gemeinsame Shaderfunktionen, Regel- und KI-Prüfung bestanden. In den letzten Grafikläufen traten keine Skript- oder Shaderfehler auf. |

## Lösbarkeit

Alle 40 Missionsdateien, ihre Reihenfolge und die Freischaltung nach Sieg und Neuladen bestanden die Prüfung. 48 simulierte Siegwege bestanden. Alle 40 Karten bauten ein Wegenetz auf. Die 37 erfassten Läden hatten erreichbare Innenflächen.

An 9 von 781 Prüfpunkten endete der berechnete Weg mehr als 0,6 m vor dem Zielpunkt.

- **CH10, EC16 und CH16** betreffen sieben feste Objekte. Zwischen 3,81 und 4,03 m fehlen bis zum jeweiligen Mittelpunkt. Die Aufträge verlangen die Zerstörung dieser Objekte. Eine Figur muss den Mittelpunkt dafür nicht betreten. Die Prüfung deckt freie Sicht aus jeder Richtung nicht ab.
- **CH17** betrifft zwei Startpunkte mit 0,99 und 1,12 m Restabstand. Im früheren [Bewegungstest](KAMPAGNEN_PRUEFUNG_2026-12-16.md) konnten alle vier Agenten loslaufen.

Die interne Kellerebene 28 entspricht dem öffentlichen Wert −1. Bei der Auswertung wurden beide Angaben als B1 gewertet. Keine zusätzliche Abweichung bei der Stockwerkszuordnung.

Die Prüfungen ergaben keine neue bestätigte Blockade. Sie decken keine vollständigen manuellen Durchläufe, Koop-Partien, alle Kamerawinkel oder andere Grafikgeräte ab. Die Bildrate im F10-Bild ist eine Momentaufnahme. Auf einigen Karten meldete das Spiel fehlende geeignete Häuser für Fraktionszentralen. In den Tests ohne Fenster meldete Godot einen Fehler beim Lesen des Windows-Zertifikatsspeichers.

## Wiederholen

Im Projektverzeichnis mit Godot 4.8 beta 2 im Suchpfad ausführen. Die Grafikprüfung braucht ein Grafikgerät, verwendet temporäre Spielerprofile und liest die lokalen Grafikoptionen. Sie überschreibt gleichnamige Bilder in `screenshots/graphics_review`. Beide Bildordner liegen lokal und enthalten eine Aufnahme des Mehrspielermenüs, auf der eine LAN-Adresse stehen kann.

```powershell
foreach ($test in 'hud','maps','menu','ec01','ec05','ec12','ch13','ch20','free') {
    godot --path . --windowed --resolution 1280x720 --audio-driver Dummy --script res://tools/bench/graphics_audit.gd -- $test
    if ($LASTEXITCODE -ne 0) { throw "Grafikprüfung fehlgeschlagen ($test)" }
}
godot --headless --path . --script res://tools/bench/campaign_audit.gd
godot --headless --path . --script res://tools/bench/campaign_triggers.gd
godot --headless --path . --script res://tools/bench/parse_all.gd
python -B -I tools/freeform_tests/shader_drift_check.py .
```

Die Wegdaten liegen unter `%TEMP%\sw_campaign_audit` in den Dateien `*_nav.json`. Der Rückgabewert des Kampagnentests prüft die Missionsdaten. Die Pfadabstände sind gesondert auszuwerten.
