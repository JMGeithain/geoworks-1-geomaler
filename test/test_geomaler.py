import os, random, shutil, struct
from PIL import Image
from emu import Geos, DG

LSEL, LIST_Y = 0xE2, 18 + 52
V = dict(WIN=0xB2, INIT=0xB4, LSEG=0xB6, ISEG=0xBA, USEG=0xBE, W=0xC2, H=0xC4, ZOOM=0xC6, SX=0xC8, SY=0xCA,
         VW=0xCC, VH=0xCE, MODE=0xD0, TOOL=0xD2, COL=0xD4, DOWN=0xD6, TC=0xDC, DIRTY=0xDE, HASNAME=0xEC,
         MSG=0xEE, UNDO=0xF0, BG=0xF6, ACT=0xF8, LTOP=0xE4, NENT=0xE8, NROW=0xE6)
# state block offsets (must match geomaler.nasm)
L_FULL, L_MSG, L_PAL = 256, 384, 656
CX0, CY0 = 184, 26
T_PEN,T_LINE,T_ELL,T_ELLF,T_RECT,T_RECTF,T_FILL,T_ERASE,T_HAND,T_PIP = range(10)

D = '/tmp/gmtest'
shutil.rmtree(D, ignore_errors=True); os.makedirs(D)
ok = 0
def check(cond, what):
    global ok
    if not cond: raise SystemExit('FEHLER: ' + what)
    ok += 1; print('ok  ', what)

def boot(tc=True, vw=1280, vh=700):
    g = Geos(D, vw, vh, tc_ini=tc)
    g.setv(V['WIN'], 0x55)
    g.setv(V['VW'], vw); g.setv(V['VH'], vh)
    g.call('startup')
    g.call('repaint')
    return g

def image(g):
    w, h = g.v(V['W']), g.v(V['H'])
    return w, h, g.rd(g.v(V['ISEG']), 0, w * h)

def pal(g):
    return g.rd(g.v(V['LSEG']), L_PAL, 768)

# ---------------------------------------------------------------- start
g = boot()
check(g.v(V['INIT']) == 1, 'Start: Speicher angelegt')
check(g.v(V['TC']) == 1, 'Start: 64K-Treiber aus GEOS.INI erkannt')
w, h, img = image(g)
check((w, h) == (320, 200) and set(img) == {15}, 'Neues Bild 320x200 weiss')
p = pal(g)
check(p[:3] == bytes([0, 0, 0]) and p[15*3:16*3] == bytes([255]*3) and p[16*3:17*3] == bytes([0,0,0])
      and p[231*3:232*3] == bytes([255]*3) and p[232*3:233*3] == bytes([8]*3) and p[255*3:] == bytes([238]*3),
      'Standardpalette: 16 GEOS-Farben, Farbwuerfel, Graustufen')
check(g.v(V['ZOOM']) == 26, 'Malfeld fuellt das Fenster (1280x700 -> 3,25fach)')
g.setv(V['ZOOM'], 16); g.call('repaint')
g2 = boot(tc=False)
check(g2.v(V['TC']) == 0, '16-Farben-Treiber erkannt')

# ---------------------------------------------------------------- pen
g.setv(V['COL'], 4)                       # red
z = g.v(V['ZOOM']) // 8
def scr(x, y): return CX0 + x * z + z // 2, CY0 + y * z + z // 2
x, y = scr(10, 10)
g.call('start_select', far=True, cx=x, dx=y)
check(g.v(V['DOWN']) == 1 and g.v(V['UNDO']) == 1, 'Stift: Taste gedrueckt, Rueckgaengig gemerkt')
x, y = scr(40, 25)
g.call('mouse_ptr', far=True, cx=x, dx=y, bp=0x8104)
g.call('end_select', far=True)
w, h, img = image(g)
painted = {(i % w, i // w) for i, c in enumerate(img) if c == 4}
check((10, 10) in painted and (40, 25) in painted and len(painted) == 31, 'Linie zwischen zwei Mauspunkten ohne Luecken (31 Punkte)')
check(g.v(V['DOWN']) == 0 and g.v(V['DIRTY']) == 1, 'Taste losgelassen, Bild geaendert')
check(g.grabs[-2:] == [213, 204] and not g.grab, 'Maus beim Druecken gegriffen, beim Loslassen frei')
# released without END_SELECT: the next PTR without button ends the stroke
x, y = scr(50, 40)
g.call('start_select', far=True, cx=x, dx=y)
g.call('mouse_ptr', far=True, cx=x + 20, dx=y, bp=0x8104)
check(g.grab and g.v(V['DOWN']) == 1, 'Ziehen mit gedrueckter Taste (BP=8104h)')
g.call('mouse_ptr', far=True, cx=x + 40, dx=y, bp=0x0100)
check(not g.grab and g.v(V['DOWN']) == 0, 'Taste ohne END_SELECT losgelassen: Strich beendet, Maus frei')
g.call('undo')
# screen shows the pixels in red, magnified
c = g.canvas.getpixel((CX0 + 40 * z, CY0 + 25 * z))
check(c == (170, 0, 0), 'Punkt sofort auf dem Bildschirm (Lupe)')

# ---------------------------------------------------------------- fill
# closed box with the pen, then fill inside
def box(g, x0, y0, x1, y1, col):
    seg = g.v(V['ISEG']); w = g.v(V['W'])
    for xx in range(x0, x1 + 1):
        g.wr(seg, y0 * w + xx, [col]); g.wr(seg, y1 * w + xx, [col])
    for yy in range(y0, y1 + 1):
        g.wr(seg, yy * w + x0, [col]); g.wr(seg, yy * w + x1, [col])
box(g, 100, 50, 200, 150, 0)
box(g, 120, 70, 140, 90, 0)              # island
g.setv(V['TOOL'], T_FILL); g.setv(V['COL'], 2)
g.setv(V['SX'], 0); g.setv(V['SY'], 0)
g.setv(V['ZOOM'], 1 * 8); z = 1
x, y = scr(150, 100)
g.call('start_select', far=True, cx=x, dx=y)
w, h, img = image(g)
def px(x, y): return img[y * w + x]
inside = sum(1 for yy in range(51, 150) for xx in range(101, 200) if px(xx, yy) == 2)
check(inside == 99 * 99 - 21 * 21, 'Fuellen: Flaeche innen gefuellt, Insel ausgespart')
check(px(130, 80) == 15 and px(99, 100) == 15 and px(100, 100) == 0, 'Fuellen: Rand und Aussen unberuehrt')
# undo
g.call('undo')
w, h, img = image(g)
check(px(150, 100) == 15, 'Rueckgaengig nach dem Fuellen')
g.call('undo')
w, h, img = image(g)
check(px(150, 100) == 2, 'Noch einmal U: wiederholen')
# fill whole white background (big area, uses the span stack)
g.setv(V['COL'], 200)
x, y = scr(5, 190)
g.call('start_select', far=True, cx=x, dx=y)
w, h, img = image(g)
check(px(0, 0) == 200 and px(319, 199) == 200 and px(130, 80) == 15, 'Fuellen: grosse Flaeche um Hindernisse herum')

# ---------------------------------------------------------------- pipette
g.setv(V['TOOL'], T_PIP)
x, y = scr(150, 100)
g.call('start_select', far=True, cx=x, dx=y)
check(g.v(V['COL']) == 2 and g.v(V['TOOL']) == 0, 'Pipette nimmt Farbe, zurueck zum Stift')

# ---------------------------------------------------------------- palette click
x, y = 40 + 5 * 8 + 3, 26 + 9 * 8 + 3       # column 5, row 9 -> 149
g.call('start_select', far=True, cx=x, dx=y)
check(g.v(V['COL']) == 149, 'Klick in die Palette waehlt Farbe 149')

# ---------------------------------------------------------------- keys
def key(g, ch, cs=0):
    g.call('kbd_char', far=True, cx=(cs << 8) | ord(ch) if isinstance(ch, str) else (cs << 8) | ch, dx=0)
key(g, '+'); check(g.v(V['ZOOM']) == 12, 'Taste + : Lupe 1,5fach')
key(g, '+'); key(g, '+'); key(g, '+'); check(g.v(V['ZOOM']) == 32, 'Lupe 4fach')
key(g, '-'); check(g.v(V['ZOOM']) == 24, 'Taste - : 3fach')
g.setv(V['COL'], 16)
key(g, 'R'); key(g, 'R')
check(pal(g)[16*3] == 32, 'Taste R: Rotanteil +16')
key(g, 'r'); key(g, 'r'); key(g, 'r')
check(pal(g)[16*3] == 0, 'Taste r: Rotanteil, bleibt bei 0')
g.setv(V['COL'], 231)
key(g, 'B')
check(pal(g)[231*3+2] == 255, 'Taste B: Blau bleibt bei 255')
g.setv(V['ZOOM'], 32); g.call('repaint')
key(g, 0x92, 0xff)
check(g.v(V['SX']) > 0, 'Pfeil rechts schiebt das Bild (Lupe 4fach)')
key(g, 'f'); check(g.v(V['TOOL']) == T_FILL, 'Taste F: Fuellen')
key(g, 's'); check(g.v(V['TOOL']) == 0, 'Taste S: Stift')

# ---------------------------------------------------------------- 0.2: tools
key(g, 'k'); check(g.v(V['TOOL']) == T_ELL, 'Taste K: Ellipse')
key(g, 'K'); check(g.v(V['TOOL']) == T_ELLF, 'Umschalt+K: gefuellte Ellipse')
key(g, 'Q'); check(g.v(V['TOOL']) == T_RECTF, 'Umschalt+Q: gefuelltes Rechteck')
# toolbar click
g.call('start_select', far=True, cx=6 + 10, dx=26 + 24 * 7 + 10)
check(g.v(V['TOOL']) == T_ERASE, 'Klick in die Werkzeugleiste: Radierer')
# colour fields
g.call('start_select', far=True, cx=40 + 68 + 10, dx=162 + 5)
check(g.v(V['ACT']) == 1, 'Klick aufs Hintergrund-Feld macht es aktiv')
g.call('start_select', far=True, cx=40 + 2 * 8 + 3, dx=26 + 3)
check(g.v(V['BG']) == 2 and g.v(V['COL']) == 231, 'Palette setzt jetzt die Hintergrundfarbe')
g.call('start_select', far=True, cx=40 + 10, dx=162 + 5)
check(g.v(V['ACT']) == 0, 'Malfarbe wieder aktiv')

def fresh(g):
    g.call('new_picture'); g.setv(V['ZOOM'], 2 * 8); g.setv(V['SX'], 0); g.setv(V['SY'], 0)
    g.call('repaint')
def drag(g, tool, p0, path, col=4):
    g.setv(V['TOOL'], tool); g.setv(V['COL'], col)
    Z8 = g.v(V['ZOOM'])
    sc = lambda x, y: (CX0 + (((x - g.v(V['SX'])) * Z8) >> 3) + 1, CY0 + (((y - g.v(V['SY'])) * Z8) >> 3) + 1)
    g.call('start_select', far=True, cx=sc(*p0)[0], dx=sc(*p0)[1])
    for p in path:
        g.call('mouse_ptr', far=True, cx=sc(*p)[0], dx=sc(*p)[1], bp=0x8104)
    g.call('end_select', far=True)
def pts(g, col):
    w, h, img = image(g); return {(i % w, i // w) for i, c in enumerate(img) if c == col}
def screen_matches(g):
    w, h, img = image(g); p = pal(g); z = g.v(V['ZOOM']) // 8; bad = 0
    for y in range(0, 120, 3):
        for x in range(0, 300, 3):
            sx, sy = CX0 + x * z, CY0 + y * z
            if sx + z >= g.vw - 8: continue
            c = img[y * w + x]
            if g.canvas.getpixel((sx, sy)) != tuple(p[c*3:c*3+3]): bad += 1
    return bad

fresh(g)
drag(g, T_LINE, (10, 10), [(30, 60), (5, 90), (60, 30)])
L = pts(g, 4)
check((10, 10) in L and (60, 30) in L and len(L) == 51, 'Linie: nur die letzte Lage, 51 Punkte')
check(screen_matches(g) == 0, 'Linie: Vorschau-Reste vom Bildschirm entfernt')
fresh(g)
drag(g, T_RECT, (100, 50), [(120, 90), (140, 80)])
R = pts(g, 4)
check(len(R) == 2 * (41 + 31) - 4 and (100, 50) in R and (140, 80) in R and (120, 65) not in R, 'Rechteck: Rand 41 x 31')
check(screen_matches(g) == 0, 'Rechteck: Bildschirm = Bild')
fresh(g)
drag(g, T_RECTF, (140, 80), [(100, 50)])
check(len(pts(g, 4)) == 41 * 31, 'Gefuelltes Rechteck (rueckwaerts gezogen)')
fresh(g)
drag(g, T_ELLF, (200, 20), [(230, 30), (260, 60)])
E = pts(g, 4)
xs = [p[0] for p in E]; ys = [p[1] for p in E]
import math
area = math.pi * 30.5 * 20.5
check(min(xs) == 200 and max(xs) == 260 and min(ys) == 20 and max(ys) == 60, 'Gefuellte Ellipse beruehrt alle vier Seiten')
check(abs(len(E) - area) / area < 0.03, 'Gefuellte Ellipse: Flaeche %d (ideal %d)' % (len(E), area))
check(all((460 - x, y) in E and (x, 80 - y) in E for (x, y) in E), 'Gefuellte Ellipse symmetrisch')
check(screen_matches(g) == 0, 'Ellipse: Bildschirm = Bild')
fresh(g)
drag(g, T_ELL, (20, 20), [(90, 70)])
O = pts(g, 4)
xs = [p[0] for p in O]; ys = [p[1] for p in O]
def connected(S):
    S = set(S); st = [next(iter(S))]; seen = set(st)
    while st:
        x, y = st.pop()
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                q = (x + dx, y + dy)
                if q in S and q not in seen: seen.add(q); st.append(q)
    return len(seen) == len(S)
check(min(xs) == 20 and max(xs) == 90 and min(ys) == 20 and max(ys) == 70 and connected(O), 'Ellipse (Rand) geschlossen, beruehrt alle Seiten')
check((55, 45) not in O and len(O) < 260, 'Ellipse (Rand) innen leer, %d Punkte' % len(O))
fresh(g)
drag(g, T_ELL, (5, 5), [(5, 30)])
check(len(pts(g, 4)) == 26, 'Ellipse mit Breite 1 = senkrechte Linie')
fresh(g)
drag(g, T_ELLF, (50, 50), [(51, 51)])
check(len(pts(g, 4)) == 4, 'Ellipse 2 x 2')
# eraser with background colour
fresh(g)
g.setv(V['BG'], 9)
drag(g, T_ERASE, (50, 50), [(60, 50)])
check(len(pts(g, 9)) == 3 * 13, 'Radierer: 3 Punkte breit in der Hintergrundfarbe')
# hand
fresh(g); g.setv(V['ZOOM'], 8 * 8); g.call('repaint')
g.setv(V['SX'], 40); g.setv(V['SY'], 30); g.call('repaint')
g.setv(V['TOOL'], T_HAND)
g.call('start_select', far=True, cx=600, dx=300)
g.call('mouse_ptr', far=True, cx=600 - 80, dx=300 - 40, bp=0x8104)
g.call('end_select', far=True)
check((g.v(V['SX']), g.v(V['SY'])) == (50, 35), 'Hand verschiebt den Ausschnitt (40,30 -> 50,35)')
check(len(pts(g, 15)) == 64000, 'Hand veraendert das Bild nicht')
# help: real GeoWorks help window (dialog with text object) in the GEO
g.setv(V['ZOOM'], 2 * 8)
geo = open('../out/GEOMALER.GEO', 'rb').read()
txt = open('../out/help_txt.bin', 'rb').read()
check(txt in geo and len(txt) > 3000 and b'GeoMaler \xd0 Hilfe' in txt, 'Hilfetext im Hilfefenster (%d Zeichen)' % len(txt))
check(all(m in geo for m in (b'Hilfe zu GeoMaler', b'Seite hoch', b'Seite runter', b'Schlie\xa7en')), 'Hilfefenster mit Knoepfen')
check(b'menu_help' not in open('../app/geomaler.nasm', 'rb').read(), 'keine selbst gezeichnete Hilfe mehr')

# ---------------------------------------------------------------- 0.3
# crash of 0.2: unhandled key after a message in the status bar
g.setv(V['MODE'], 0); g.setv(V['MSG'], 1)
n = getattr(g, 'supers', 0)
g.call('kbd_char', far=True, cx=0xff00 | 0x8a, dx=0)      # e.g. a shift key: not used by GeoMaler
check(g.supers == n + 1 and g.v(V['MSG']) == 0, 'Unbekannte Taste nach Meldung: Weitergabe mit richtigem ES (Absturz 0.2)')
g.setv(V['DOWN'], 0)
g.call('mouse_ptr', far=True, cx=10, dx=10, bp=0)
check(g.supers == n + 2, 'Mausbewegung ohne Taste: Weitergabe mit richtigem ES')
# grid
fresh(g); g.setv(V['ZOOM'], 8 * 8); g.setv(V['SX'], 0); g.setv(V['SY'], 0)
lseg = g.v(V['LSEG'])
g.call('kbd_char', far=True, cx=ord('#'), dx=0)
check(g.w(lseg, 6464 + 88) == 1, 'Taste #: Raster ein')
GR, GR2, WH = (170, 170, 170), (85, 85, 85), (255, 255, 255)
px = lambda x, y: g.canvas.getpixel((x, y))
check(px(CX0 + 10 * 8, CY0 + 2 * 8 + 3) == GR and px(CX0 + 3 * 8 + 7, CY0 + 2 * 8 + 3) == WH and px(CX0 + 3 * 8 + 2, CY0 + 2 * 8 + 2) == WH,
      'Raster: graue Linie alle 10 Punkte, dazwischen keine')
check(px(CX0 + 5 * 8 + 3, CY0 + 10 * 8) == GR and px(CX0 + 5 * 8 + 3, CY0 + 9 * 8 + 7) == WH, 'Raster: waagerechte Linie bei Zeile 10')
check(px(CX0 + 50 * 8, CY0 + 3) == GR2 if CX0 + 50 * 8 < g.vw - 8 else True, 'Raster: dunkler alle 50 Punkte')
drag(g, T_PEN, (3, 2), [(14, 2)])
check(px(CX0 + 5 * 8 + 2, CY0 + 2 * 8 + 2) == (170, 0, 0) and px(CX0 + 10 * 8, CY0 + 2 * 8 + 3) == GR and px(CX0 + 12 * 8 + 3, CY0 + 2 * 8 + 3) == (170, 0, 0),
      'Raster bleibt beim Malen erhalten, die Malfarbe auch nach der Linie')
drag(g, T_RECT, (20, 5), [(40, 30), (25, 10)])
check(px(CX0 + 30 * 8, CY0 + 25 * 8 + 3) == GR, 'Raster nach der Vorschau wiederhergestellt')
g.call('menu_grid', far=True)
check(g.w(lseg, 6464 + 88) == 0 and px(CX0 + 30 * 8, CY0 + 25 * 8 + 3) == WH, 'Menue Ansicht/Raster: aus')
# fit to the window
g.call('menu_fit', far=True)
z0 = g.v(V['ZOOM'])
check(z0 == 26, 'Ans Fenster anpassen: 3,25fach bei 1280x700')
key(g, '+'); check(g.v(V['ZOOM']) == 32 and g.w(lseg, 6464 + 90) == 0, '+ schaltet die Anpassung ab')
key(g, 'a'); check(g.v(V['ZOOM']) == 26, 'Taste A: wieder angepasst')
g.vw, g.vh = 1900, 1000
from PIL import Image as _I
g.canvas = _I.new('RGB', (g.vw, g.vh))
g.call('vis_draw', far=True, bp=0x77)
check(g.v(V['ZOOM']) == 38, 'Fenster vergroessert (1900x1000): Malfeld waechst auf 4,75fach')
g.vw, g.vh = 1280, 700
g.canvas = _I.new('RGB', (g.vw, g.vh))
g.call('vis_draw', far=True, bp=0x77)
check(g.v(V['ZOOM']) == 26, 'Fenster verkleinert: wieder 3,25fach')

# ---------------------------------------------------------------- 0.3 b
LV = 6464
# brush sizes
fresh(g); g.setv(V['ZOOM'], 2 * 8)
key(g, '4')
check(g.w(lseg, LV + 162) == 3, 'Taste 4: Strichstaerke 5 fuer den Stift')
drag(g, T_PEN, (50, 50), [(70, 50)])
check(len(pts(g, 4)) == 25 * 5, 'Stift 5 Punkte breit')
fresh(g)
drag(g, T_LINE, (10, 100), [(60, 100)])
check(len(pts(g, 4)) == 55 * 5, 'Linie mit Strichstaerke 5')
g.setv(V['TOOL'], T_ERASE)
key(g, '>')
check(g.w(lseg, LV + 164) == 3 and g.w(lseg, LV + 162) == 3, 'Radierer hat eigene Staerke (> : 3 -> 5)')
key(g, '<'); key(g, '<'); key(g, '<'); key(g, '<')
check(g.w(lseg, LV + 164) == 0, '< bis zur kleinsten Staerke')
g.setv(V['TOOL'], T_PEN)
g.call('start_select', far=True, cx=40 + 1 * 24 + 5, dx=222 + 66 + 5)
check(g.w(lseg, LV + 162) == 1, 'Klick auf Staerke-Knopf 2')
key(g, '1')
# hover mark and coordinates
fresh(g); g.setv(V['ZOOM'], 8 * 8); g.call('repaint')
g.call('mouse_ptr', far=True, cx=CX0 + 5 * 8 + 3, dx=CY0 + 7 * 8 + 3, bp=0)
check(g.w(lseg, LV + 166) == 1 and (g.w(lseg, LV + 168), g.w(lseg, LV + 170)) == (5, 7), 'Maus ueber dem Bild: Punkt 5,7 markiert')
g.call('mouse_ptr', far=True, cx=CX0 + 9 * 8 + 3, dx=CY0 + 7 * 8 + 3, bp=0)
check(g.canvas.getpixel((CX0 + 5 * 8 + 3, CY0 + 7 * 8 + 3)) == (255, 255, 255), 'Alte Markierung wieder entfernt')
g.call('mouse_ptr', far=True, cx=20, dx=100, bp=0)
check(g.w(lseg, LV + 166) == 0, 'Maus ueber der Leiste: keine Markierung')
# ctrl keys
fresh(g)
drag(g, T_PEN, (5, 5), [(9, 5)])
g.call('kbd_char', far=True, cx=ord('z'), dx=0x2000)
check(len(pts(g, 4)) == 0, 'Strg+Z: rueckgaengig')
g.call('kbd_char', far=True, cx=ord('z'), dx=0)
check(g.v(V['TOOL']) == T_PEN and len(pts(g, 4)) == 0, 'z ohne Strg tut nichts Falsches')
# save question
drag(g, T_PEN, (5, 5), [(9, 5)])
g.answer = 3
g.call('kbd_char', far=True, cx=ord('n'), dx=0x1000)
q = g.asked[-1]
check(q[0] == 0x0300 and '\x01' in q[1] and q[2] == 'Unbenannt' and len(pts(g, 4)) == 5,
      'Strg+N bei geaendertem Bild: GeoWorks-Frage (UserStandardDialog, Ja/Nein/Abbruch) mit dem Bildnamen')
check(g.v(V['MODE']) == 0 and len(pts(g, 4)) == 5 and g.w(g.v(V['LSEG']), LV + 160) == 0, 'Abbruch: Bild bleibt')
g.answer = 2
g.call('menu_new', far=True)
check(g.v(V['MODE']) == 0 and len(pts(g, 4)) == 0 and g.v(V['DIRTY']) == 0, 'Nein (nicht speichern): neues Bild')
# 1.0: the GeoWorks file dialogs (GenFileSelector), emulated UI side
OD_DLG, OD_FS, OD_OPEN, SD_DLG, SD_FS, SD_NAME, SD_SAVE, SD_CANCEL = 0xB0, 0xB8, 0xC0, 0xCA, 0xD2, 0xD6, 0xE0, 0xE6
FSD = 0xE8
drag(g, T_PEN, (5, 5), [(9, 5)])
g.setv(V['HASNAME'], 0)
g.answer = 1; g.ui.clear()
g.call('menu_open', far=True)                                                 # Frage: Ja
check(g.v(V['MODE']) == 0 and g.v(FSD) == 2 and (0x2200, SD_NAME, 'BILD') in g.ui and (0x4197, SD_DLG) in [u[:2] for u in g.ui],
      'Speichern ohne Namen: Dialog "Speichern unter" mit Vorschlag BILD')
sp = [u for u in g.ui if u[0] == 0x4203]
check(sp and sp[0][1] == SD_FS and sp[0][2].endswith('\\DOCUMENT'), 'Dateiauswahl beginnt in GEOWORKS\\DOCUMENT: ' + (sp[0][2] if sp else '-'))
g.ui.clear(); g.fs_text = ''
g.call('fs_action', far=True, cx=0x3333, dx=SD_SAVE)
check(not any(u[0] == 0x419b for u in g.ui) and 'Namen' in g.cstr(g.v(V['LSEG']), L_MSG), 'Ohne Namen: Dialog bleibt offen, Hinweis')
g.fs_text = 'neu 1.pcx'; g.fs_path = '\\GEOWORKS\\DOCUMENT'
g.call('fs_action', far=True, cx=0x3333, dx=SD_SAVE)
check((0x419b, SD_DLG) in [u[:2] for u in g.ui] and ('proc', 0x0c0d, 0xffff, 0xffff, 0x4000) in g.ui, 'Speichern: Dialog zu, Auftrag in die eigene Warteschlange')
g.ui.clear()
g.call('fs_action', far=True, cx=0xffff, dx=0xffff)
saved = os.path.join(D, '_GEOWORKS_DOCUMENT_NEU1.PCX')
check(os.path.exists(saved) and g.v(V['HASNAME']) == 1 and g.cstr(g.v(V['LSEG']), 256) == '\\GEOWORKS\\DOCUMENT\\NEU1.PCX', 'Gespeichert als NEU1.PCX im gewaehlten Ordner')
check(g.v(FSD) == 1 and (0x4197, OD_DLG) in [u[:2] for u in g.ui], 'Danach (Oeffnen wartete): Dialog "Oeffnen"')
check([u for u in g.ui if u[0] == 0x4203][0][2] == '\\GEOWORKS\\DOCUMENT', 'Oeffnen beginnt im Ordner des Bildes')
# Oeffnen button: ask the selector for the entry and open it
g.ui.clear(); g.fs_flags = 0x0005
g.call('fs_action', far=True, cx=0x3333, dx=OD_OPEN)
check((0x421a, OD_FS, 0x0005) in g.ui, 'Knopf Oeffnen: Eintrag oeffnen (0x421A)')
# the selector reports an opened file
g.call('menu_new', far=True); g.call('menu_new', far=True)
check(len(pts(g, 4)) == 0, 'Neues leeres Bild')
g.setv(FSD, 1); g.ui.clear(); g.fs_name = 'NEU1.PCX'
g.call('fs_action', far=True, cx=0x1234, dx=0x5678, bp=0x2000)
check((0x419b, OD_DLG) in [u[:2] for u in g.ui] and ('proc', 0x0c0d, 0xffff, 0xffff, 0x4000) in g.ui, 'Doppelklick auf eine Datei: Dialog zu')
g.call('fs_action', far=True, cx=0xffff, dx=0xffff)
check(len(pts(g, 4)) == 5 and g.v(V['HASNAME']) == 1 and g.v(FSD) == 0, 'Bild aus der Dateiauswahl geoeffnet')
g.setv(FSD, 1); g.ui.clear()
g.call('fs_action', far=True, cx=0x1234, dx=0x5678, bp=0x2000 | 0x8000)
check(not g.ui, 'Doppelklick auf einen Ordner: die Auswahl geht selbst hinein')
# Speichern unter with a name; a double clicked picture fills the name field
g.call('menu_saveas', far=True)
check(g.v(FSD) == 2 and (0x2200, SD_NAME, 'NEU1') in g.ui, 'Speichern unter: Name des Bildes vorgeschlagen')
g.ui.clear(); g.fs_name = 'ALT.PCX'
g.call('fs_action', far=True, cx=0x1234, dx=0x5678, bp=0x2000)
check((0x2200, SD_NAME, 'ALT') in g.ui and not any(u[0] == 0x419b for u in g.ui), 'Doppelklick im Speichern-Dialog: Name uebernommen')
g.es = None
lseg2 = g.v(V['LSEG']); g.wr(lseg2, LV + 160, b'\2\0')
g.call('fs_action', far=True, cx=0x3333, dx=SD_CANCEL)
check(g.v(FSD) == 0 and g.w(lseg2, LV + 160) == 0, 'Abbruch: keine wartende Aktion')
g.call('menu_new', far=True)
g.setv(V['MODE'], 0)
g.call('menu_new', far=True)
check(g.v(V['MODE']) == 0 and g.v(V['DIRTY']) == 0, 'Unveraendertes Bild: Neu ohne Frage')
# rescue copy
drag(g, T_RECTF, (10, 10), [(30, 20)])
g.call('app_close', far=True)
check(os.path.exists(os.path.join(D, 'STATE_GMRETTE.PCX')), 'Verlassen mit geaendertem Bild: Rettungskopie in STATE')
g3 = Geos(D, 1280, 700); g3.setv(V['WIN'], 0x55); g3.setv(V['VW'], 1280); g3.setv(V['VH'], 700)
g3.call('startup')
check(len(pts(g3, 4)) == 21 * 11 and g3.v(V['DIRTY']) == 1 and g3.v(V['HASNAME']) == 0 and g3.v(V['MSG']) == 1,
      'Neustart: Bild wiederhergestellt: ' + g3.cstr(g3.v(V['LSEG']), L_MSG))
check(os.path.getsize(os.path.join(D, 'STATE_GMRETTE.PCX')) == 0, 'Rettungskopie danach geleert')
g4 = Geos(D, 1280, 700); g4.setv(V['WIN'], 0x55); g4.setv(V['VW'], 1280); g4.setv(V['VH'], 700)
g4.call('startup')
check(g4.v(V['MSG']) == 0 and len(pts(g4, 4)) == 0, 'Naechster Start: normales leeres Bild, keine Meldung')
lseg = g.v(V['LSEG'])
g = boot()
lseg = g.v(V['LSEG'])

# ---------------------------------------------------------------- in-between magnifications
def xo(g, c): return CX0 + (((c - g.v(V['SX'])) * g.v(V['ZOOM'])) >> 3)
def yo(g, r): return CY0 + (((r - g.v(V['SY'])) * g.v(V['ZOOM'])) >> 3)
for Z, tc in ((12, 1), (15, 0), (21, 1), (38, 0)):
    g.call('new_picture')
    g.wr(g.v(V['LSEG']), 656, bytes(sum(([i, i, i] for i in range(256)), [])))   # grey ramp palette
    seg = g.v(V['ISEG'])
    g.wr(seg, 0, bytes(((x * 7 + y * 13) & 255) for y in range(200) for x in range(320)))
    g.setv(V['ZOOM'], Z); g.setv(V['TC'], tc); g.setv(V['SX'], 3); g.setv(V['SY'], 2)
    g.canvas.paste((1, 2, 3), (0, 0, g.vw, g.vh)); g.call('repaint')
    w, h, img = image(g); bad = n = 0
    nc = g.w(g.v(V['LSEG']), 6464 + 4)
    for c in range(3, 3 + nc - 1, 7):
        for r in range(2, 60, 5):
            x0, x1, y0, y1 = xo(g, c), xo(g, c + 1), yo(g, r), yo(g, r + 1)
            for X in range(x0, x1):
                for Y in range(y0, y1):
                    n += 1
                    if g.canvas.getpixel((X, Y))[0] != img[r * w + c]: bad += 1
    check(n > 0 and bad == 0, 'Lupe %d/8 (%s): Zellen lueckenlos und richtig, %d Bildschirmpunkte' % (Z, 'Echtfarben' if tc else '16 Farben', n))
    good = True
    for c in range(3, 30):
        for X in (xo(g, c), xo(g, c + 1) - 1):
            g.call('mouse_ptr', far=True, cx=X, dx=yo(g, 10), bp=0)
            if g.w(g.v(V['LSEG']), 6464 + 168) != c: good = False
    check(good, 'Lupe %d/8: Mausposition trifft den richtigen Bildpunkt' % Z)
g.setv(V['TC'], 1)
fresh(g); g.setv(V['ZOOM'], 26); g.setv(V['SX'], 0); g.setv(V['SY'], 0); g.call('repaint')
g.setv(V['TOOL'], T_PEN); g.setv(V['COL'], 4)
g.call('start_select', far=True, cx=xo(g, 12) + 1, dx=yo(g, 7) + 1); g.call('end_select', far=True)
check(image(g)[2][7 * 320 + 12] == 4, 'Lupe 3,25: Klick malt den getroffenen Punkt')
g.call('kbd_char', far=True, cx=ord('#'), dx=0)
check(g.canvas.getpixel((xo(g, 30), yo(g, 31) + 1)) == (170, 170, 170) and g.canvas.getpixel((xo(g, 31), yo(g, 31) + 1)) != (170, 170, 170), 'Raster bei 3,25fach sichtbar')
g.call('kbd_char', far=True, cx=ord('#'), dx=0)
g.setv(V['ZOOM'], 16); g.call('repaint')

# ---------------------------------------------------------------- 0.5b
fresh(g); g.setv(V['ZOOM'], 16); g.call('repaint')
lseg = g.v(V['LSEG'])
g.w(lseg, 6464 + 88) and g.call('menu_grid', far=True)
g.call('menu_grid', far=True)
check(g.w(lseg, 6464 + 88) == 1 and g.v(V['ZOOM']) == 16 and g.v(V['MSG']) == 1,
      'Raster bei 2fach eingeschaltet, Lupe bleibt, Meldung: ' + g.cstr(lseg, L_MSG))
g.call('menu_grid', far=True)
check(g.w(lseg, 6464 + 88) == 0 and g.cstr(lseg, L_MSG) == 'Raster aus', 'Raster aus mit Meldung')
g.call('menu_fit', far=True)
check(g.cstr(lseg, L_MSG).endswith('3,3x') and g.v(V['ZOOM']) == 26, 'Anpassen meldet die Lupe: ' + g.cstr(lseg, L_MSG))
fresh(g)
g.call('menu_undo', far=True)
check(g.v(V['MSG']) == 1 and 'R' in g.cstr(lseg, L_MSG), 'Bearbeiten/Rueckgaengig ohne Aenderung: ' + g.cstr(lseg, L_MSG))
drag(g, T_RECTF, (10, 10), [(20, 20)])
g.call('menu_undo', far=True)
check(len(pts(g, 4)) == 0, 'Bearbeiten/Rueckgaengig nimmt das Rechteck zurueck')
g.call('menu_undo', far=True)
check(len(pts(g, 4)) == 121, 'Noch einmal: wiederhergestellt')
fresh(g)
drag(g, T_ELLF, (100, 50), [(180, 100)])
E = pts(g, 4)
top = sorted(x for (x, y) in E if y == 50); bot = sorted(x for (x, y) in E if y == 100)
check(len(top) >= 9 and len(bot) >= 9, 'Ellipse: flache Kuppen oben (%d) und unten (%d), keine Zacke' % (len(top), len(bot)))

# ---------------------------------------------------------------- double click in GeoManager
def launch(path, name, files):
    for f, data in files.items():
        open(os.path.join(D, f), 'wb').write(data)
    gl = Geos(D, 1280, 700); gl.setv(V['WIN'], 0x55); gl.setv(V['VW'], 1280); gl.setv(V['VH'], 700)
    alb = 0x9000
    gl.wr(alb, 0, bytes(0x100))
    gl.wr(alb, 0, struct.pack('<H', 3))                      # S_DISK
    gl.wr(alb, 2, path.encode() + b'\0')                     # S_PATH
    gl.wr(alb, 0x6a, name.encode() + b'\0')                  # S_NAME
    gl.setv(0xEA, alb)                                       # V_ALB
    gl.call('startup')
    return gl
import io, struct
def pcxbytes(col):
    im = Image.new('P', (40, 30), col); im.putpalette(list(range(256)) * 3)
    b = io.BytesIO(); im.save(b, 'PCX'); return b.getvalue()
gl = launch('GEOWORKS\\WORLD', 'DOPPEL.PCX', {'_GEOWORKS_WORLD_DOPPEL.PCX': pcxbytes(7)})
check(gl.v(V['W']) == 40 and gl.v(V['HASNAME']) == 1 and gl.cstr(gl.v(V['LSEG']), 128) == '\\GEOWORKS\\WORLD',
      'Doppelklick: Ordner ohne fuehrenden \\ wird gefunden, Liste dort')
gl = launch('\\GEOWORKS\\WORLD', 'DOPPEL2.PCX', {'_GEOWORKS_WORLD_DOPPEL2.PCX': pcxbytes(7)})
check(gl.v(V['W']) == 40 and gl.v(V['MSG']) == 0, 'Doppelklick: Ordner mit \\')
gl = launch('C:\\IRGENDWO', 'NURNAME.PCX', {'NURNAME.PCX': pcxbytes(9)})
check(gl.v(V['W']) == 40 and gl.cstr(gl.v(V['LSEG']), 256) == 'NURNAME.PCX', 'Doppelklick: Name allein im aktuellen Ordner')
gl = launch('\\NIX', 'FEHLT.PCX', {})
check(gl.v(V['W']) == 320 and gl.v(V['MSG']) == 1 and 'FEHLT.PCX' in gl.cstr(gl.v(V['LSEG']), 384),
      'Doppelklick, Datei fehlt: ' + gl.cstr(gl.v(V['LSEG']), 384))

# ---------------------------------------------------------------- PCX save
lseg = g.v(V['LSEG'])
g.wr(lseg, L_FULL, b'TEST1.PCX\0')
g.setv(V['HASNAME'], 1)
g.call('pcx_save')
check(os.path.exists(os.path.join(D, 'TEST1.PCX')), 'PCX gespeichert: ' + g.cstr(lseg, L_MSG))
im = Image.open(os.path.join(D, 'TEST1.PCX'))
w, h, img = image(g)
check(im.mode == 'P' and im.size == (320, 200), 'Pillow liest die Datei (8 Bit, 320x200)')
check(im.tobytes() == img, 'Alle Bildpunkte stimmen')
check(bytes(im.getpalette()[:768]) == pal(g), 'Palette stimmt')
check(g.v(V['DIRTY']) == 0, 'Nach dem Speichern nicht mehr geaendert')

# ---------------------------------------------------------------- PCX load (odd width, foreign file)
random.seed(1)
src = Image.new('P', (301, 177))
pl = [random.randrange(256) for _ in range(768)]
src.putpalette(pl)
data = bytes((x * 7 + y * 3) % 256 if (x // 16 + y // 16) % 3 else 0xC5 for y in range(177) for x in range(301))
src.frombytes(data)
src.save(os.path.join(D, 'FREMD.PCX'))
g.wr(lseg, L_FULL, b'FREMD.PCX\0')
g.call('pcx_load')
w, h, img = image(g)
check((w, h) == (301, 177), 'Fremde PCX (Pillow, ungerade Breite 301) geladen: Groesse')
check(img == data, 'Fremde PCX: alle Punkte (auch Werte >= C0h)')
check(list(pal(g)) == pl, 'Fremde PCX: Palette')
check(g.v(V['UNDO']) == 0 and g.v(V['HASNAME']) == 1, 'Nach dem Laden: kein Rueckgaengig, Name gesetzt')
# round trip of the odd width
g.wr(lseg, L_FULL, b'TEST2.PCX\0')
g.call('pcx_save')
im = Image.open(os.path.join(D, 'TEST2.PCX'))
check(im.size == (301, 177) and im.tobytes() == data, 'Ungerade Breite: speichern und wieder lesen')

# too big / wrong format
Image.new('P', (400, 300)).save(os.path.join(D, 'GROSS.PCX'))
g.wr(lseg, L_FULL, b'GROSS.PCX\0')
g.call('pcx_load')
check(g.v(V['W']) == 301 and g.v(V['MSG']) == 1, 'Zu grosses Bild abgelehnt: ' + g.cstr(lseg, L_MSG))
Image.new('RGB', (40, 30)).save(os.path.join(D, 'RGB.PCX'))
g.wr(lseg, L_FULL, b'RGB.PCX\0')
g.call('pcx_load')
check(g.v(V['W']) == 301, '24-Bit-PCX abgelehnt: ' + g.cstr(lseg, L_MSG))
g.wr(lseg, L_FULL, b'FEHLT.PCX\0')
g.call('pcx_load')
check(g.v(V['W']) == 301, 'Fehlende Datei: ' + g.cstr(lseg, L_MSG))

def expect_canvas(g):
    z = g.v(V['ZOOM']) // 8; sx, sy = g.v(V['SX']), g.v(V['SY'])
    w, h, img = image(g); p = pal(g)
    bad = 0; n = 0
    for (ix, iy) in [(sx, sy), (sx + 3, sy + 7), (sx + 50, sy + 40), (sx + 99, sy + 66)]:
        if ix >= w or iy >= h: continue
        x, y = CX0 + (ix - sx) * z, CY0 + (iy - sy) * z
        if x + z > g.vw - 8 or y + z > g.vh - 8: continue
        c = img[iy * w + ix]
        for dx in range(z):
            for dy in range(z):
                n += 1
                if g.canvas.getpixel((x + dx, y + dy)) != tuple(p[c*3:c*3+3]): bad += 1
    return n, bad
# ---------------------------------------------------------------- 0.7: select, copy, paste
T_SEL = 10
g.setv(V['TC'], 1); fresh(g)
ll = g.v(V['LSEG'])
drag(g, T_RECTF, (10, 10), [(19, 14)])
R0 = pts(g, 4)
check(len(R0) == 50, 'Testrechteck 10 x 5')
before = bytes(image(g)[2])
drag(g, T_SEL, (8, 8), [(15, 12), (21, 16)])
check(g.w(ll, LV + 156) == 1 and [g.w(ll, LV + o) for o in (192, 194, 196, 198)] == [8, 8, 21, 16], 'Markieren: Bereich 8,8 - 21,16')
check(bytes(image(g)[2]) == before, 'Markieren aendert das Bild nicht')
fx, fy = CX0 + (8 - g.v(V['SX'])) * 2, CY0 + (8 - g.v(V['SY'])) * 2
check(g.canvas.getpixel((fx, fy)) == (0, 0, 0) and g.canvas.getpixel((fx + 1, fy + 1)) == (255, 255, 255), 'Rahmen schwarz/weiss um die Markierung')
check(g.canvas.getpixel((fx + 3 * 2, fy + 3 * 2)) == tuple(pal(g)[4*3:4*3+3]), 'Bild innerhalb des Rahmens bleibt sichtbar')
g.call('menu_copy', far=True)
cseg = g.w(ll, LV + 158)
check(cseg != 0 and g.w(cseg, 0) == 14 and g.w(cseg, 2) == 9, 'Kopieren: 14 x 9 Punkte in der Zwischenablage')
check(g.rd(cseg, 4 + 2 * 14 + 2, 1)[0] == 4 and g.rd(cseg, 4, 1)[0] != 4, 'Zwischenablage enthaelt das Rechteck')
check('Kopiert: 14 x 9 Punkte' in g.cstr(ll, L_MSG), 'Statuszeile: ' + g.cstr(ll, L_MSG))
g.call('kbd_char', far=True, cx=ord('v'), dx=0x3000)            # Ctrl+V
check(g.w(ll, LV + 156) == 2 and g.v(V['TOOL']) == T_SEL and bytes(image(g)[2]) == before, 'Strg+V: eingefuegt an der Markierung, verschiebbar')
drag(g, T_SEL, (12, 12), [(30, 20), (42, 32)])
check(pts(g, 4) == R0 | {(x + 30, y + 20) for (x, y) in R0}, 'Eingefuegte Kopie mit der Maus verschoben (30, 20), das Original bleibt')
check([g.w(ll, LV + o) for o in (192, 194, 196, 198)] == [38, 28, 51, 36], 'Markierung wandert mit')
n, bad = expect_canvas(g)
check(bad == 0, 'Anzeige nach dem Verschieben stimmt')
g.call('menu_undo', far=True)
check(bytes(image(g)[2]) == before and g.w(ll, LV + 156) == 0, 'Rueckgaengig: Einfuegen zurueckgenommen, keine Markierung')
drag(g, T_SEL, (10, 10), [(19, 14)])
g.call('menu_cut', far=True)
check(len(pts(g, 4)) == 0 and pts(g, g.v(V['BG'])) >= R0 and g.w(cseg, 0) == 10 and g.w(cseg, 2) == 5, 'Ausschneiden: Bereich in Hintergrundfarbe, 10 x 5 in der Zwischenablage')
drag(g, T_SEL, (100, 100), [(101, 101)])
g.call('menu_paste', far=True)
check(pts(g, 4) == {(x + 90, y + 90) for (x, y) in R0}, 'Einfuegen an der neuen Markierung')
drag(g, T_SEL, (95, 95), [(400, 400)])
check(g.w(ll, LV + 156) == 1 and [g.w(ll, LV + o) for o in (196, 198)] == [319, 199], 'Markieren ausserhalb des Eingefuegten: neue Markierung, am Bildrand begrenzt')
drag(g, T_PEN, (5, 150), [(6, 150)])
check(g.w(ll, LV + 156) == 0, 'Malen mit dem Stift hebt die Markierung auf')
g.call('menu_all', far=True)
check(g.w(ll, LV + 156) == 1 and [g.w(ll, LV + o) for o in (192, 194, 196, 198)] == [0, 0, 319, 199], 'Alles markieren')
g.call('kbd_char', far=True, cx=ord('c'), dx=0x3000)
check(g.w(cseg, 0) == 320 and g.w(cseg, 2) == 200, 'Strg+C: ganzes Bild kopiert')
c0 = g.v(V['COL']); n0 = g.supers
g.call('kbd_char', far=True, cx=ord('.'), dx=0x0800)
check(g.v(V['COL']) == c0 and g.supers == n0 + 1, 'Umsch+Entf (Ziffernblock .) geht an das Menue weiter, nicht naechste Farbe')
g.setv(V['TOOL'], T_PEN); key(g, 'm')
check(g.v(V['TOOL']) == T_SEL, 'Taste M: Werkzeug Markieren')
g.call('kbd_char', far=True, cx=ord('x'), dx=0)
check(g.v(V['TOOL']) == T_ERASE, 'x ohne Strg bleibt der Radierer')
# palette goes with the clipboard
LP = L_PAL
g.call('new_picture'); g.call('refit')
lsg = g.v(V['LSEG'])
pal0 = bytes(pal(g))
g.wr(lsg, LP + 3 * 200, bytes([1, 2, 3])); g.wr(lsg, LP + 3 * 201, bytes([250, 5, 5]))
g.wr(g.v(V['ISEG']), 0, bytes([200, 201, 200, 201]))
g.call('menu_all', far=True); g.call('menu_copy', far=True)
g.call('new_picture'); g.call('refit'); g.setv(V['DIRTY'], 0); g.setv(V['HASNAME'], 0)
check(bytes(pal(g)) == pal0, 'Neues Bild: Standardpalette')
g.call('menu_paste', far=True)
check(bytes(pal(g))[600:606] == bytes([1, 2, 3, 250, 5, 5]) and bytes(image(g)[2][:4]) == bytes([200, 201, 200, 201]),
      'Einfuegen in ein neues Bild: Palette der Zwischenablage uebernommen')
g.call('new_picture'); g.call('refit'); g.setv(V['DIRTY'], 1)
g.call('menu_paste', far=True)
p2 = pal(g); i0, i1 = image(g)[2][0], image(g)[2][1]
check(tuple(p2[i0*3:i0*3+3]) == (0, 0, 0) and p2[i1*3] > 150 and p2[i1*3+1] < 80, 'Einfuegen in ein geaendertes Bild: naechste Farben (%d, %d)' % (i0, i1))
# info dialog: the process paints the info view
calls0 = dict(g.calls)
g.call('info_exposed', far=True, cx=0x99)
check(g.calls.get(326, 0) > calls0.get(326, 0) and g.calls.get(330, 0) - calls0.get(330, 0) == 10, 'Info-Fenster: Logo und 10 Zeilen')
c169 = g.calls.get(169, 0)
g.call('menu_info', far=True)
check(g.calls.get(169, 0) == c169 + 1, 'Datei/Info ueber GeoMaler oeffnet den Dialog')
geo = open('../out/GEOMALER.GEO', 'rb').read()
check(b'Info \x9fber GeoMaler' in geo and b'Ausschneiden' in geo and b'Einf\x9fgen' in geo and bytes.fromhex('1b0f') in geo, 'Menues: Info ueber GeoMaler, Bearbeiten mit Zwischenablage')

# ---------------------------------------------------------------- screen
g.ww = None
g.wr(ll, LV + 156, b'\0\0')   # no selection frame on the canvas
for tc in (1, 0):
    for zz in (1, 3, 8):
        g.setv(V['TC'], tc); g.setv(V['ZOOM'], zz * 8); g.setv(V['SX'], 5); g.setv(V['SY'], 4)
        g.canvas.paste((1, 2, 3), (0, 0, g.vw, g.vh))
        g.call('repaint')
        n, bad = expect_canvas(g)
        check(n > 0 and bad == 0, 'Anzeige %s, Lupe %dx: %d Punkte richtig' % ('Echtfarben' if tc else '16 Farben (Rechtecke)', zz, n))
g.canvas.save('/tmp/gmtest/screen.png')
print('\nalle %d Pruefungen bestanden' % ok)
print('Kernelaufrufe:', {k: v for k, v in sorted(g.calls.items())})
