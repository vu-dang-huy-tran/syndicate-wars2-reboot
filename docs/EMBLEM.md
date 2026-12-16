# Spielsymbol

Das transparente [Original](../assets/ui/syndicate_emblem.png) stammt aus dem integrierten Bildgenerator Imagegen. Der [Godot-Exporter für das Emblem](../tools/bench/build_emblem.gd) erstellt daraus die [Fenster- und Menütextur](../assets/ui/syndicate_icon.png) sowie das [Windows-Symbol](../assets/ui/syndicate.ico) in zehn Größen von 16 bis 256 Pixeln.

Für einen erneuten Export im Projektverzeichnis ausführen.

```powershell
godot --headless --path . --script res://tools/bench/build_emblem.gd
```

## Verwendeter Prompt

> Design one original, production-ready Windows game icon for an isometric cyberpunk tactical game. A single bold geometric monogram in the shape of an angular uppercase S, cleverly built from two opposing, interlocking folded metal chevrons, like two pieces of the same machined corporate insignia. Upper facet luminous ice silver into saturated cyan, lower facet electric violet into lavender. Cut two parallel diagonal bright slashes into the lower right terminal as a subtle Roman II. Chunky angular heavy geometry and wide deep obsidian negative spaces, crisp polished bevels, dark nearly-black midnight-blue inset backing following the silhouette of the S, fine cyan and violet edge highlights. A premium late-90s sci-fi megacorporation identity with exquisite modern game art finish. Flat frontal elevation, centered, strong, clean silhouette instantly legible at 32 pixels, nearly square proportions filling 90% of a square canvas. Outside the emblem actual transparent alpha. No square tile, no surrounding frame or badge, no other letters, no words, no extraneous floating elements, no background, no cast shadow, no atmospheric glow beyond the metal, no texture noise, no mockup. A standalone app icon ready to ship.
