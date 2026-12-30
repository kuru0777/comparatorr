"""Logoyu uygulama simgelerine çevirir. Çalıştırma: python3 tool/make_icons.py

Çizim lib/app/logo.dart ile aynı 32 birimlik ızgaradadır. Pillow ister.
"""
import pathlib
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
CARBON, STUB, WHITE, PINK = "#1A2BC3", "#FFDD33", "#FFFFFF", "#FFB9CB"
RECTS = [  # sol, üst, genişlik, yükseklik, renk, köşe
    (6, 6, 20, 5, STUB, 0.8),
    (6, 13, 9, 13, WHITE, 0.8),
    (17, 13, 9, 13, PINK, 0.8),
    (8, 18, 5, 2.4, CARBON, 0),
    (19, 18, 5, 2.4, CARBON, 0),
]


def draw(size, radius=7.0, inset=0.0, detail=True):
    """radius: zemin köşesi (32 birimde), inset: çizimin kenardan payı."""
    ss = max(4, 512 // size) if size < 512 else 2
    n = size * ss
    k = n / 32
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((0, 0, n - 1, n - 1), radius * k, fill=CARBON)
    scale = (32 - 2 * inset) / 32
    for l, t, w, h, c, r in RECTS[: None if detail else 3]:
        x, y = (inset + l * scale) * k, (inset + t * scale) * k
        d.rounded_rectangle((x, y, x + w * scale * k - 1, y + h * scale * k - 1), r * scale * k, fill=c)
    return img.resize((size, size), Image.LANCZOS)


def small(size):
    """16-24 pikselde kenarlar tam piksele oturur, satır izleri düşer."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((0, 0, size - 1, size - 1), max(2, size // 6), fill=CARBON)
    m = round(size * 0.18)
    gap = max(1, round(size / 16))
    head = max(2, round(size * 0.17))
    half = (size - 2 * m - gap) // 2
    right = m + half + gap
    d.rectangle((m, m, right + half - 1, m + head - 1), fill=STUB)
    top = m + head + gap
    d.rectangle((m, top, m + half - 1, size - m - 1), fill=WHITE)
    d.rectangle((right, top, right + half - 1, size - m - 1), fill=PINK)
    return img


def svg():
    body = "".join(
        f'<rect x="{l}" y="{t}" width="{w}" height="{h}" rx="{r}" fill="{c}"/>' for l, t, w, h, c, r in RECTS
    )
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32" role="img" aria-label="comparatorr">'
        f'<rect width="32" height="32" rx="7" fill="{CARBON}"/>{body}</svg>\n'
    )


def main():
    (ROOT / "assets/logo.svg").write_text(svg(), encoding="utf-8")
    sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
    frames = [small(s) if s < 32 else draw(s) for s in sizes]
    frames[-1].save(
        ROOT / "windows/runner/resources/app_icon.ico",
        sizes=[(s, s) for s in sizes],
        append_images=frames[:-1],
    )
    for s in (16, 32, 64, 128, 256, 512, 1024):
        icon = small(s) if s < 32 else draw(s)
        icon.save(ROOT / f"macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_{s}.png")
    ios = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for f in ios.glob("*.png"):
        size = Image.open(f).size[0]
        draw(size, radius=0).convert("RGB").save(f)  # iOS saydamlık kabul etmez.
    for f in (ROOT / "android/app/src/main/res").glob("mipmap-*/ic_launcher.png"):
        draw(Image.open(f).size[0]).save(f)
    draw(32).save(ROOT / "web/favicon.png")
    for s in (192, 512):
        draw(s).save(ROOT / f"web/icons/Icon-{s}.png")
        draw(s, radius=0, inset=3).save(ROOT / f"web/icons/Icon-maskable-{s}.png")


if __name__ == "__main__":
    main()
