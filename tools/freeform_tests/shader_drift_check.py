"""shader_drift_check.py - prueft, dass shaders/street_common.gdshaderinc (Freiform-Strassen) noch WOERTLICH dem
Wetter- und Korn-Code von shaders/street_surface.gdshader (Rasterstadt) entspricht.

WARUM: Die Freiform-Shader (road_surface, paving_surface, open_ground) sollen im selben Regen exakt dieselben Pfuetzen,
Wellen, Ringe und dasselbe Korn zeigen wie die Rasterstrassen. street_surface bleibt bis Phase 4 unangetastet, der Code
ist deshalb kopiert. Driftet eine Seite, sieht man an jeder Grenze Raster/Freiform eine Naht.

Geprueft wird:
  1. die Funktionen street_hash, street_patch, street_ripple, street_rain_ring: Rumpf zeilenweise identisch
     (Einrueckung und Zeilenende egal);
  2. jeder Block zwischen "// VERBATIM <name>" und "// END VERBATIM" im Include: dieselben Zeilen stehen in derselben
     Reihenfolge lueckenlos in street_surface.gdshader;
  3. die Normalen-Zeilen (Stoerung um die Geometrie-Normale, Umrechnung in den View-Raum) stehen in beiden Welten;
  4. LICHTSPUREN: alle vier Strassen-Shader setzen die Varyings gloss_k / gloss_n mit denselben Zeilen und binden
     street_gloss_light.gdshaderinc (die eine light()-Funktion) ein; keiner hat eine eigene light().

Aufruf: python tools/freeform_tests/shader_drift_check.py [Projektwurzel]   -> Exit 0 = gleich, 1 = Drift.
"""
import re
import sys
from pathlib import Path

FUNCTIONS = ["street_hash", "street_patch", "street_ripple", "street_rain_ring"]
SHARED_LINES = [
    "normalize(normalize(world_normal) + vec3(-grad.x, 0.0, -grad.y))",
]
VIEW_LINE = "NORMAL = normalize((VIEW_MATRIX * vec4(shaped, 0.0)).xyz);"
# LICHTSPUREN (street_gloss.gdshaderinc): diese Zeilen muessen in ALLEN vier Strassen-Shadern stehen – die Varyings
# werden je Shader in fragment() gesetzt, light() kommt aus EINER Datei (street_gloss_light.gdshaderinc)
GLOSS_LINES = [
    "gloss_k = gloss;",
    "gloss_n = street_gloss_normal(world_normal, gloss_grad, VIEW_MATRIX);",
    '#include "res://shaders/street_gloss_light.gdshaderinc"',
]
GLOSS_INCLUDE = '#include "res://shaders/street_gloss.gdshaderinc"'
FREEFORM_SHADERS = ["road_surface.gdshader", "paving_surface.gdshader", "open_ground.gdshader"]


def lines_of(path: Path) -> list[str]:
    return path.read_text(encoding="utf-8").replace("\r\n", "\n").split("\n")


def function_body(lines: list[str], name: str) -> list[str] | None:
    """Kopfzeile '<typ> name(' am Zeilenanfang bis zur schliessenden Klammer in Spalte 0."""
    head = re.compile(r"^\w+\s+" + re.escape(name) + r"\s*\(")
    for i, line in enumerate(lines):
        if head.match(line):
            body = []
            for j in range(i, len(lines)):
                body.append(lines[j].strip())
                if lines[j].startswith("}"):
                    return body
            return body
    return None


def verbatim_blocks(lines: list[str]) -> dict[str, list[str]]:
    blocks: dict[str, list[str]] = {}
    current = None
    for line in lines:
        s = line.strip()
        m = re.match(r"^// VERBATIM (\w+)", s)
        if m:
            current = m.group(1)
            blocks[current] = []
            continue
        if s.startswith("// END VERBATIM"):
            current = None
            continue
        if current is not None and s:
            blocks[current].append(s)
    return blocks


def contains_sequence(haystack: list[str], needle: list[str]) -> bool:
    if not needle:
        return True
    for i in range(len(haystack) - len(needle) + 1):
        if haystack[i:i + len(needle)] == needle:
            return True
    return False


def main() -> int:
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[2]
    shaders = root / "shaders"
    grid = lines_of(shaders / "street_surface.gdshader")
    common = lines_of(shaders / "street_common.gdshaderinc")
    grid_stripped = [s.strip() for s in grid if s.strip()]
    problems: list[str] = []

    for name in FUNCTIONS:
        a = function_body(grid, name)
        b = function_body(common, name)
        if a is None or b is None:
            problems.append(f"Funktion {name} fehlt ({'street_surface' if a is None else 'street_common'})")
        elif a != b:
            for k, (x, y) in enumerate(zip(a, b)):
                if x != y:
                    problems.append(f"Funktion {name}, Zeile {k + 1}:\n  raster:   {x}\n  freiform: {y}")
                    break
            else:
                problems.append(f"Funktion {name}: Laenge {len(a)} vs {len(b)} Zeilen")

    blocks = verbatim_blocks(common)
    if not blocks:
        problems.append("keine VERBATIM-Bloecke in street_common.gdshaderinc gefunden")
    for name, block in blocks.items():
        if not contains_sequence(grid_stripped, block):
            problems.append(f"VERBATIM {name}: steht so nicht (mehr) in street_surface.gdshader")

    grid_text = "\n".join(grid)
    common_text = "\n".join(common)
    for snippet in SHARED_LINES:
        if snippet not in grid_text or snippet not in common_text:
            problems.append(f"Normalen-Zeile fehlt auf einer Seite: {snippet}")
    if VIEW_LINE not in grid_text:
        problems.append(f"street_surface: Zeile fehlt: {VIEW_LINE}")
    for shader in FREEFORM_SHADERS:
        path = shaders / shader
        if not path.exists():
            problems.append(f"{shader} fehlt")
            continue
        text = path.read_text(encoding="utf-8")
        if VIEW_LINE not in text:
            problems.append(f"{shader}: Zeile fehlt: {VIEW_LINE}")
        if '#include "res://shaders/street_common.gdshaderinc"' not in text:
            problems.append(f"{shader}: bindet street_common.gdshaderinc nicht ein")

    for shader in ["street_surface.gdshader"] + FREEFORM_SHADERS:
        path = shaders / shader
        if not path.exists():
            continue
        text = path.read_text(encoding="utf-8")
        for snippet in GLOSS_LINES:
            if text.count(snippet) != 1:
                problems.append(f"{shader}: Lichtspur-Zeile fehlt oder steht mehrfach: {snippet}")
        if re.search(r"^void\s+light\s*\(", text, re.M):
            problems.append(f"{shader}: eigene light()-Funktion – sie gehoert nur in street_gloss_light.gdshaderinc")
    for name, text in (("street_surface.gdshader", grid_text), ("street_common.gdshaderinc", common_text)):
        if text.count(GLOSS_INCLUDE) != 1:
            problems.append(f"{name}: bindet street_gloss.gdshaderinc nicht (genau einmal) ein")
    for inc in ["street_gloss.gdshaderinc", "street_gloss_light.gdshaderinc"]:
        if not (shaders / inc).exists():
            problems.append(f"{inc} fehlt")

    if problems:
        print("DRIFT zwischen street_surface.gdshader und street_common.gdshaderinc:")
        for p in problems:
            print(" - " + p)
        return 1
    print(f"ok: {len(FUNCTIONS)} Funktionen und {len(blocks)} VERBATIM-Bloecke identisch")
    return 0


if __name__ == "__main__":
    sys.exit(main())
