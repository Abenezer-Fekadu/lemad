"""Draws the icons of the app for every platform. Run from the repository: python3 tool/icons.py"""
import math
from PIL import Image, ImageDraw

DARK, LIGHT, INK = (9, 59, 45), (16, 105, 78), (244, 248, 245)


def mark(draw, c, unit, color):
    for ring in range(3):
        pts = []
        for i in range(721):
            a = i / 720 * 2 * math.pi
            d = ((20 - ring * 5) + math.sin(9 * a + ring * math.pi) * (3.2 - ring * .7)) * unit
            pts.append((c + math.cos(a) * d, c + math.sin(a) * d))
        draw.line(pts, fill=color, width=max(1, round(2 * unit)), joint='curve')
        # The line alone has cracks where it bends.
        for x, y in pts:
            draw.ellipse((x - unit, y - unit, x + unit, y + unit), fill=color)
    r = 3 * unit
    draw.ellipse((c - r, c - r, c + r, c + r), fill=color)


def ground(n):
    g = Image.new('RGB', (64, 64))
    g.putdata([tuple(round(a + (b - a) * (x + y) / 126) for a, b in zip(DARK, LIGHT)) for y in range(64) for x in range(64)])
    return g.resize((n, n), Image.BICUBIC)


def icon(size, scale=1.0, corner=0.0, back=True, color=INK):
    n = size * 4 if size > 200 else size * 8
    im = ground(n).convert('RGBA') if back else Image.new('RGBA', (n, n), color + (0,))
    mark(ImageDraw.Draw(im), n / 2, n / 64 * scale, color + (255,))
    if corner:
        m = Image.new('L', (n, n), 0)
        ImageDraw.Draw(m).rounded_rectangle((0, 0, n - 1, n - 1), n * corner, fill=255)
        im.putalpha(m)
    return im.resize((size, size), Image.LANCZOS)


res = 'app/android/app/src/main/res/mipmap-'
for name, d in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
    icon(round(48 * d), corner=.24).save(f'{res}{name}/ic_launcher.png')
    icon(round(108 * d), scale=.66, back=False).save(f'{res}{name}/ic_launcher_front.png')
ios = 'app/ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-'
for pt, scales in {'20x20': (1, 2, 3), '29x29': (1, 2, 3), '40x40': (1, 2, 3), '60x60': (2, 3), '76x76': (1, 2), '83.5x83.5': (2,), '1024x1024': (1,)}.items():
    for s in scales:
        icon(round(float(pt.split('x')[0]) * s)).convert('RGB').save(f'{ios}{pt}@{s}x.png')
for s, f in ((1, ''), (2, '@2x'), (3, '@3x')):
    icon(96 * s, corner=.3).save(f'app/ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage{f}.png')
for n in (192, 512):
    icon(n, corner=.24).save(f'app/web/icons/Icon-{n}.png')
    icon(n, scale=.82).convert('RGB').save(f'app/web/icons/Icon-maskable-{n}.png')
icon(180).convert('RGB').save('app/web/icons/apple-touch-icon.png')
icon(48, corner=.24).save('app/web/favicon.png')
