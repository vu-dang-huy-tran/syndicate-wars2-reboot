#!/bin/bash
# nav_stress.sh – startet tools/nav/nav_stress.gd für EINE Karte (headless, ein Godot-Prozess) und schreibt eine Statuszeile.
# Aufruf: tools/nav/nav_stress.sh <tag> <free|missionsdatei ohne .json> <N> <ausgabeordner> [seed]
#   Umgebung: GODOT (Konsolen-Exe, Vorgabe Godot 4.8 beta2 in Downloads), NS_CP, NS_WALK, NS_WALK_S, NS_LIMIT (siehe nav_stress.gd)
# Wartet bis 15 min, falls schon ein Godot läuft (nie zwei gleichzeitig; ein fremdes Godot wird NIE beendet).
# Status: <ausgabeordner>/<tag>_status.txt mit exit, Dauer, Meldungen "Invalid navigation index" (zählt auch die absichtlichen
# map_get_path-Abfragen des Tests mit), Kantenwarnungen Region/Karte (Meldungen/Summe der Fehler), Skriptfehler.
# Vergleich zweier Läufe (Tags v_<karte> und n_<karte>): python -I tools/nav/nav_stress_vergleich.py <ausgabeordner>
P="$(cd "$(dirname "$0")/../.." && pwd)"
G="${GODOT:-godot}"
TAG=$1; WHAT=$2; CNT=$3; OUT=$4; SEED=${5:-1}
mkdir -p "$OUT"
OUTW=$(cd "$OUT" && pwd -W 2>/dev/null || pwd)
ST="$OUT/${TAG}_status.txt"
warte=0
while tasklist | grep -qi godot; do
  if [ $warte -ge 900 ]; then echo "$TAG ABBRUCH: fremdes Godot seit 15 min" > "$ST"; exit 3; fi
  sleep 5; warte=$((warte+5))
done
if [ "$WHAT" = "free" ]; then MODE=free; MIS=""; else MODE=mission; MIS="res://missions/$WHAT.json"; fi
t0=$SECONDS
L="$OUT/${TAG}.log"
NS_MODE=$MODE NS_MISSION="$MIS" NS_N=$CNT NS_SEED=$SEED NS_OUT="$OUTW" NS_TAG=$TAG NS_LIMIT=${NS_LIMIT:-900} \
  timeout 1600 "$G" --headless --path "$P" --audio-driver Dummy --script res://tools/nav/nav_stress.gd > "$L" 2>&1
x=$?
wr=$(grep -a -c 'WARNING: Navigation region synchronization had' "$L")
wm=$(grep -a -c 'WARNING: Navigation map synchronization had' "$L")
sr=$(grep -a -o 'WARNING: Navigation region synchronization had [0-9]*' "$L" | awk '{s+=$NF} END {print s+0}')
sm=$(grep -a -o 'WARNING: Navigation map synchronization had [0-9]*' "$L" | awk '{s+=$NF} END {print s+0}')
echo "$TAG exit=$x s=$((SECONDS-t0)) navindex_log=$(grep -a -c 'Invalid navigation index' "$L") warn_region=$wr/$sr warn_map=$wm/$sm script=$(grep -a -c 'SCRIPT ERROR' "$L") fertig=$(grep -a -c 'NS FERTIG' "$L")" > "$ST"
cat "$ST"
