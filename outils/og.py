"""Génère les images d'aperçu (Open Graph, 1200 x 630) de sssm.fr avec l'identité visuelle 2026.

Usage : python3 outils/og.py   (depuis la racine du dépôt)
Polices : DejaVu Serif Bold (titre) et Inter (texte), installées sur le système.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT = Path(__file__).resolve().parent.parent
IMG = ROOT / "assets" / "img"
NAVY = (0, 14, 59)
RED = (227, 6, 26)
ROSE = (255, 142, 149)
W, H = 1200, 630

SERIF = "/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf"
INTER = "/usr/share/fonts/opentype/inter/Inter-{}.otf"

IMAGES = [
    # fichier, photo de fond, cadrage vertical, surtitre, titre, sous-titre
    ("og-sssm.jpg", "accueil-equipe.webp", 0.75, "Officiers de santé sapeurs-pompiers",
     "La communauté\ndu secours et\nde la santé des\nsapeurs-pompiers", "Informer • Partager • Rassembler"),
    ("og-volontaire.jpg", "photo-7.jpg", 0.5, "Le volontaire en pratique",
     "Indemnités, absences,\nretraite", "Les réponses pour s’engager au SSSM"),
    ("og-agenda.jpg", "photo-6.jpg", 0.5, "Agenda du SSSM",
     "Concours, congrès\net formations", "Les rendez-vous des officiers de santé"),
    ("og-actualites.jpg", "photo-1.jpg", 0.5, "Actualités du SSSM",
     "L’actualité des\nofficiers de santé", "Textes, formation, santé des sapeurs-pompiers"),
    ("og-emploi.jpg", "photo-9.jpg", 0.5, "Emploi au SSSM",
     "Offres d’emploi\ndes SSSM", "Médecins, infirmiers, pharmaciens… · chaque semaine"),
]


def font(path, size):
    return ImageFont.truetype(path, size)


def voile(fond_droite):
    """Dégradé marine : opaque à gauche (texte), plus léger à droite (photo)."""
    v = Image.new("RGBA", (W, H))
    px = v.load()
    for x in range(W):
        t = x / W
        a = 0.93 if t < 0.35 else 0.93 - (0.93 - fond_droite) * min(1, (t - 0.35) / 0.4)
        for y in range(H):
            px[x, y] = NAVY + (int(a * 255),)
    return v


def generer():
    logo = Image.open(IMG / "logo-sssm.webp").convert("RGBA").resize((76, 76), Image.LANCZOS)
    for nom, photo, cy, surtitre, titre, sous in IMAGES:
        fond = ImageOps.fit(Image.open(IMG / photo).convert("RGB"), (W, H), Image.LANCZOS, centering=(0.5, cy))
        im = fond.convert("RGBA")
        im.alpha_composite(voile(0.05 if photo.startswith("accueil") else 0.35))
        d = ImageDraw.Draw(im)
        x = 70
        im.alpha_composite(logo, (x, 58))
        d.text((x + 92, 96), "SSSM.FR", font=font(INTER.format("Bold"), 34), fill="white", anchor="lm")
        taille = 46 if titre.count("\n") >= 2 else 58
        y = 180 if taille == 46 else 220
        d.text((x, y), surtitre.upper(), font=font(INTER.format("SemiBold"), 20), fill=ROSE)
        y += 42
        d.multiline_text((x, y), titre, font=font(SERIF, taille), fill="white", spacing=int(taille * 0.22))
        bas = d.multiline_textbbox((x, y), titre, font=font(SERIF, taille), spacing=int(taille * 0.22))[3]
        d.text((x, bas + 26), sous, font=font(INTER.format("Medium"), 26), fill=(222, 228, 240))
        d.rectangle((x, 552, x + 120, 557), fill=RED)
        im.convert("RGB").save(IMG / nom, "JPEG", quality=86, optimize=True, progressive=True)
        print("✓", nom, (IMG / nom).stat().st_size // 1024, "Ko")


if __name__ == "__main__":
    generer()
