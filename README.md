# GeoMaler

**Bitmap-Malprogramm** für das deutsche GeoWorks Ensemble 1.2 (Kernel 1.28) –
geschrieben in 8086-Assembler (NASM) mit dem SDK
[pcgeos-1-sdk-v2](https://github.com/dnesbitt142/pcgeos-1-sdk-v2).

Die Idee stammt vom Symbol-Editor: links Werkzeugleiste, Palette und
Farbfelder, in der Mitte das Bild vergrößert (Lupe), bei Platz daneben in
Originalgröße. Gemalt wird mit 256 frei einstellbaren Farben, gespeichert als
PCX, das fast jedes Bildprogramm liest.

![GeoMaler in GeoWorks 1.28](test/bilder/geomaler.png)

## Installation

`dist/GEOMALER.GEO` nach `GEOWORKS\WORLD` kopieren und GeoWorks neu starten.
Damit PCX-Dateien per Doppelklick im GeoManager mit GeoMaler aufgehen, in der
`GEOS.INI` ergänzen:

```
[fileManager]
filenameTokens = {
*.PCX = "GMAL",0,"GMAL",0
}
```

Anleitung: [`dist/LIESMICH.TXT`](dist/LIESMICH.TXT). Zum Ausprobieren:
[`TESTBILD.PCX`](TESTBILD.PCX) nach `GEOWORKS\DOCUMENT`.

## Bedienung

| Werkzeug | Taste | |
|---|---|---|
| Stift | S | malt mit gedrückter Maustaste |
| Linie | L | mit Vorschau beim Ziehen |
| Ellipse / gefüllt | K / Umschalt+K | umgebendes Rechteck aufziehen |
| Rechteck / gefüllt | Q / Umschalt+Q | von Ecke zu Ecke ziehen |
| Füllen | F | zusammenhängende Fläche |
| Radierer | X | malt mit der Hintergrundfarbe |
| Hand | H | Bildausschnitt verschieben |
| Pipette | P | Farbe aus dem Bild nehmen |
| Markieren | M | Bereich aufziehen (für Ausschneiden/Kopieren) |

- **Farben:** Klick auf ein Farbfeld (Malfarbe/Hintergrund) macht es aktiv,
  ein Klick in die Palette setzt seine Farbe. `,` `.` vorige/nächste Farbe,
  `r R g G b B` Rot/Grün/Blau −16/+16.
- **Strichstärke** 1, 2, 3, 5, 8 Punkte: Knöpfe links oder Tasten `1`–`5`,
  `<` `>`. Stift/Linie und Radierer haben je eine eigene Stärke.
- **Lupe:** Das Malfeld füllt das Fenster, auch mit Zwischenstufen (z. B.
  1,8fach). `+` `-` von Hand 1- bis 32fach, `A` wieder anpassen.
  `#` Raster zur Orientierung (Linie alle 10 Punkte, dunkler alle 50).
- **Bearbeiten / Rückgängig**, `U` oder Strg+Z – ein zweites Mal stellt es
  wieder her.
- **Bearbeiten / Ausschneiden, Kopieren, Einfügen, Alles markieren**
  Eingefügtes lässt sich mit der Maus verschieben. Die
  Zwischenablage gehört zu GeoMaler (die GeoWorks-1-Zwischenablage kennt
  bisher nur Text) und bleibt erhalten, solange GeoMaler läuft – so lassen
  sich Teile von einem Bild in ein anderes übernehmen.
- **Datei:** Neu (320 × 200), Öffnen… und Speichern unter… mit der
  Dateiauswahl von GeoWorks (Start in `GEOWORKS\DOCUMENT`), Speichern; Strg+N/O/S. Bei geändertem Bild fragt GeoMaler vor Neu und
  Öffnen. Wird GeoMaler mit ungespeichertem Bild verlassen, legt es
  `STATE\GMRETTE.PCX` an und zeigt das Bild beim nächsten Start wieder.
- **Hilfe** als echtes GeoWorks-Hilfefenster wie in GeoZeit (Textobjekt mit Bildlaufleiste, Seite hoch/runter, Schließen oder Esc).
- **Info über GeoMaler:** zentriertes Info-Fenster mit JME-Logo wie in GeoZeit und der Zeichensatz Tabelle (OK oder Esc).

## Technik

- **Bild:** bis 64000 Punkte, 1 Byte je Punkt, 256er-Palette.
- **Anzeige:** Mit 64K-/TrueColor-Treibern (z. B. BB72_64) als 24-Bit-Bitmap
  je Zeile, sonst Rechtecke mit RGB-Farbe (GeoWorks rundet auf 16 Farben).
  Erkennung über `GEOS.INI`, Taste `E` schaltet um.
- **PCX:** 8 Bit, 1 Ebene, RLE, Palette am Ende; Laden und Speichern im
  Emulatortest gegen Pillow geprüft.
- **Eigene Vis-Klasse mit Mausgriff** (wie im Kindermaler): Maus, Tastatur
  und Zeichnen gehen an ein eigenes Vis-Objekt, das beim Drücken die Maus
  greift (UI 213) und beim Loslassen freigibt (UI 204). Siehe
  [SDK-VIS-KLASSE.md](https://github.com/JMGeithain/geoworks-1-test/blob/main/SDK-VIS-KLASSE.md)
  in [geoworks-1-test](https://github.com/JMGeithain/geoworks-1-test).

## Bauen und testen

```
SDK=/pfad/zu/pcgeos-1-sdk-v2 ./build.sh        # -> out/GEOMALER.GEO
SDK=/pfad/zu/pcgeos-1-sdk-v2 ./build.sh test   # + Emulatortest (Python, unicorn, pillow)
```

| Ordner | Inhalt |
|---|---|
| `app/` | Quelltext: `geomaler.nasm` (Hauptprogramm), `tools.inc` (Zeichnen, Formen, Leiste), `extra.inc` (Strichstärke, Rückfrage, Rettungskopie), `buttons.inc`, `sel.inc` (Markieren, Zwischenablage), `info.inc` + `logo.inc` (Info-Fenster), `fdlg.inc` (Dateidialoge von GeoWorks) |
| `icon/` | Programmsymbol und `postbuild.pl` (Menüs, Vis-Klasse, Objektblock, Symbol) |
| `tools/` | Erzeugen von Werkzeugsymbolen (`gen_icons.py`) und Hilfetext (`help_de.txt` → `gen_helptext.py`) |
| `test/` | 8086-Emulatortest mit Kernel-Attrappen (132 Prüfungen) |
| `dist/` | fertige `GEOMALER.GEO` und `LIESMICH.TXT` |

## Lizenz

MIT – siehe [LICENSE](LICENSE).
