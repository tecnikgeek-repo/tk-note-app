"""Icone di tk-note nello stile delle app TK: quadrato navy, foglietto bianco, cartella arancione.
Uso: python tools/genera_icona.py (serve Pillow), poi: dart run flutter_launcher_icons"""
import os
from PIL import Image, ImageDraw

QUI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAVY, NAVY2, ARANCIO = (15, 23, 42), (30, 41, 59), (234, 88, 12)
NAVY3 = (148, 163, 184)
G = 4096


def sfondo(img):
    lato = img.size[0]
    grad = Image.new("RGB", (lato, lato))
    gd = ImageDraw.Draw(grad)
    for i in range(lato):
        t = i / lato
        gd.line([(0, i), (lato, i)], fill=tuple(int(NAVY2[k] + (NAVY[k] - NAVY2[k]) * t) for k in range(3)))
    maschera = Image.new("L", (lato, lato), 0)
    ImageDraw.Draw(maschera).rounded_rectangle([0, 0, lato - 1, lato - 1], radius=int(lato * .24), fill=255)
    img.paste(grad, (0, 0), maschera)


def simbolo(img, x0, y0, s):
    """Foglietto con l'angolo piegato e tre righe, bollino arancione con la cartella."""
    d = ImageDraw.Draw(img)
    x1, y1, x2, y2, a, r = x0 + s * .08, y0 + s * .08, x0 + s * .80, y0 + s * .80, s * .20, s * .08
    d.rounded_rectangle([x1, y1, x2, y2], radius=int(r), fill="white")
    for k, largo in enumerate((.52, .52, .30)):
        y = y1 + s * (.16 + .15 * k)
        d.rounded_rectangle([x1 + s * .10, y, x1 + s * (.10 + largo), y + s * .055], radius=int(s * .027), fill=NAVY3)
    cx, cy, r = x0 + s * .76, y0 + s * .76, s * .23
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=ARANCIO)
    w, h = s * .125, s * .085
    d.rounded_rectangle([cx - w, cy - h * 1.35, cx - w * .05, cy + h * .4], radius=int(s * .02), fill="white")
    d.rounded_rectangle([cx - w, cy - h * .95, cx + w, cy + h * 1.15], radius=int(s * .022), fill="white")


img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
sfondo(img)
simbolo(img, G * .14, G * .12, G * .76)
img.resize((1024, 1024), Image.LANCZOS).save(os.path.join(QUI, "assets", "icona.png"))
ad = Image.new("RGBA", (G, G), (0, 0, 0, 0))
simbolo(ad, G * .19, G * .17, G * .62)
ad.resize((1024, 1024), Image.LANCZOS).save(os.path.join(QUI, "assets", "icona-adattiva.png"))
print("icone create")
