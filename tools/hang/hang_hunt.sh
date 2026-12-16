#!/bin/bash
# hang_hunt.sh <läufe> [grenze_s] – Messfahrt wiederholen, bis eine hängt; dann hang_probe.py zweimal und Abbruch (2026-11-02).
HERE="$(cd "$(dirname "$0")" && pwd)"; ROOT="${HANG_ROOT:-$(cd "$HERE/../.." && pwd)}"
M="${GODOT:-godot}"
OUT="${HANG_OUT:-${TEMP:-/tmp}/sw2_hang}"; mkdir -p "$OUT"; N="${1:-20}"; LIMIT="${2:-170}"
for i in $(seq 1 "$N"); do
  LOG="$OUT/run_$i.log"; start=$SECONDS
  BENCH_SEED="$((4711 + i))" BENCH_TAG="hang$i" "$M" --path "$ROOT" --audio-driver Dummy --script "$HERE/${HANG_SCRIPT:-../bench/bench.gd}" --resolution 1600x900 --position 80,60 > "$LOG" 2>&1 &
  PID=$!
  hung=0
  while kill -0 $PID 2>/dev/null; do
    if [ $((SECONDS - start)) -gt "$LIMIT" ]; then hung=1; break; fi
    sleep 2
  done
  if [ $hung = 1 ]; then
    echo "LAUF $i HAENGT nach $((SECONDS-start)) s; letzte Zeilen:"; tail -3 "$LOG" | cut -c1-160
    PYTHONIOENCODING=utf-8 PYTHONUTF8=1 python -I "$HERE/hang_probe.py" Godot_v4 > "$OUT/probe_${i}_a.txt" 2>&1
    sleep 20
    PYTHONIOENCODING=utf-8 PYTHONUTF8=1 python -I "$HERE/hang_probe.py" Godot_v4 > "$OUT/probe_${i}_b.txt" 2>&1
    echo "HANG_DUMP $OUT/probe_${i}_a.txt"
    # nur diesen Lauf beenden, nie den Editor des Nutzers
    powershell.exe -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { \$_.Name -like 'Godot*' -and \$_.CommandLine -like '*bench*' } | ForEach-Object { Stop-Process -Id \$_.ProcessId -Force }" > /dev/null 2>&1
    exit 7
  fi
  wait $PID; rc=$?
  echo "lauf $i exit=$rc $((SECONDS-start)) s err=$(grep -a -c 'SCRIPT ERROR' "$LOG") $(grep -a '^BENCH ' "$LOG" | sed 's/.*(\([0-9.]* FPS\)).*/\1/' | tr '\n' ' ')"
done
echo "KEIN HAENGER in $N Laeufen"
