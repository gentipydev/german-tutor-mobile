# /// script
# requires-python = ">=3.10"
# dependencies = ["resvg-py==0.5.0", "Pillow==13.0.0"]
# ///
"""Sprechi's logo: every file from one drawing.

    uv run tools/brand/make_icons.py

Change the shape or the colours in assets/brand/sprechi_icon.svg (the master: a ground and three outlines on a
1024 grid), run this, and everything below is written again. Same input, same bytes.

reads   assets/brand/sprechi_icon.svg        the master
        tools/brand/sprechi_letters.svg      "Sprechi" in Nunito Black, as outlines (1000 units per em, baseline at 0)
        …/AppIcon.appiconset/Contents.json   which iOS files are needed, and at what size
writes  assets/brand/                        mark, wordmark, dark, tinted and Android SVGs; 1024 and 512 px for the stores
        ios/…/AppIcon.appiconset/*.png       every file Contents.json names
        android/…/res/mipmap-*/ic_launcher*.png

The iOS icon is square and has no transparency: iOS cuts the corners itself. Only the tinted one is see-through.

Keep two colours in the mark. iOS 26 turns a mark of one colour into see-through glass, and cream glass over indigo goes
grey; a mark of two colours keeps them (seen on iOS 26.2 to 26.5: six steps of brightness apart are enough).
"""
import io
import json
import re
from math import hypot
from pathlib import Path

import resvg_py
from PIL import Image

REPO = Path(__file__).resolve().parents[2]
BRAND = REPO / 'assets/brand'
IOS = REPO / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
RES = REPO / 'android/app/src/main/res'

NIGHT = '#12141C'   # the app's dark surface
INK = '#1D1F2A'     # the app's text colour

# Android: a layer is 108 dp, a launcher shows about the middle 72 dp, and only a circle of 66 dp is never cut.
# LOWER: in a circle the tails have less room than in a square, so the mark sits a touch lower (units of 1024).
LAYER, SAFE, MARK_DP, LOWER = 108, 66, 48, 14
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}

# Wordmark, in the letters' units. At this height the smile's line is as heavy as the letters' stems (178).
WORD_MARK, WORD_FOOT, WORD_GAP = 900, 92, 215


def num(v):
    return f'{v:.2f}'.rstrip('0').rstrip('.') or '0'


def grey(colour):
    """The grey that is as bright as the colour."""
    rgb = (int(colour[i:i + 2], 16) / 255 for i in (1, 3, 5))
    y = sum(w * (v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4) for w, v in zip((.2126, .7152, .0722), rgb))
    return '#' + f'{round(255 * (1.055 * y ** (1 / 2.4) - .055)):02X}' * 3


def outline(d):
    """Points along a path made of M, C and Z."""
    v = [float(x) for x in re.findall(r'-?\d*\.?\d+', d)]
    p = list(zip(v[::2], v[1::2]))
    out = [p[0]]
    for a, b, c, e in zip(p[0::3], p[1::3], p[2::3], p[3::3]):
        for i in range(1, 65):
            u = i / 64
            w = ((1 - u) ** 3, 3 * (1 - u) ** 2 * u, 3 * (1 - u) * u * u, u ** 3)
            out.append(tuple(w[0] * a[k] + w[1] * b[k] + w[2] * c[k] + w[3] * e[k] for k in (0, 1)))
    return out


def box(points):
    xs, ys = zip(*points)
    return min(xs), min(ys), max(xs), max(ys)


def read_master():
    """The ground's colour and the mark's parts: name, colour, outline."""
    s = (BRAND / 'sprechi_icon.svg').read_text()
    ground = re.search(r'<rect id="ground"[^>]*fill="(#\w{6})"', s).group(1)
    body = re.search(r'<g id="mark">(.*?)</g>', s, re.S).group(1)
    paths = re.findall(r'<path id="([\w-]+)" fill="(#\w{6})" d="([^"]+)"/>', body)
    for name, _, d in paths:
        if set(re.findall('[A-Za-z]', d)) - set('MCZ'):
            raise SystemExit(f'{name}: the master may only hold M, C and Z commands')
    return ground, paths


def group(paths, colour=None, move='', name='mark'):
    """The parts in their own colours, or all in one."""
    at = f' transform="{move}"' if move else ''
    body = ''.join(f'\n    <path id="{i}" fill="{colour or c}" d="{d}"/>' for i, c, d in paths)
    return f'  <g id="{name}"{at}>{body}\n  </g>'


def fill(colour):
    return f'  <rect id="ground" width="1024" height="1024" fill="{colour}"/>'


def svg(*body, view=(0, 0, 1024, 1024)):
    _, _, w, h = view
    at = ' '.join(num(v) for v in view)
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{at}" width="{num(w)}" height="{num(h)}">\n'
            + '  <title>Sprechi</title>\n' + '\n'.join(body) + '\n</svg>\n')


def picture(source, px, clear=False):
    """The SVG at px by px, drawn large and averaged down, so the small sizes get clean edges."""
    k = 8 if px <= 256 else 4
    big = Image.open(io.BytesIO(bytes(resvg_py.svg_to_bytes(svg_string=source, width=px * k, height=px * k, skip_system_fonts=True))))
    small = big.convert('RGBa').reduce(k).convert('RGBA')
    if clear:
        return small
    if small.getextrema()[3] != (255, 255):
        raise SystemExit('this icon must not be see-through')
    return small.convert('RGB')


def save(image, path):
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, optimize=True)
    written.append(path)


def write(name, text):
    (BRAND / name).write_text(text)
    written.append(BRAND / name)
    return text


written = []


def main():
    ground, mark = read_master()
    points = [p for *_, d in mark for p in outline(d)]
    x0, y0, x1, y1 = box(points)
    icon = (BRAND / 'sprechi_icon.svg').read_text()

    # For the app and the brand: the mark alone, and the mark with the name.
    write('sprechi_mark.svg', svg(group(mark, ground), view=(x0 - 2, y0 - 2, x1 - x0 + 4, y1 - y0 + 4)))
    word = (REPO / 'tools/brand/sprechi_letters.svg').read_text()
    letters = [(i, INK, d) for i, d in re.findall(r'<path id="(\w+)" d="([^"]+)"/>', word)]
    left, _, right, foot = (float(v) for v in re.search(r'data-ink="([^"]+)"', word).group(1).split())
    k = WORD_MARK / (y1 - y0)
    start = (x1 - x0) * k + WORD_GAP
    write('sprechi_wordmark.svg', svg(
        group(mark, ground, f'translate({num(-x0 * k)} {num(WORD_FOOT - y1 * k)}) scale({k:.5f})'),
        group(letters, move=f'translate({num(start - left)} 0)', name='name'),
        view=(-4, WORD_FOOT - WORD_MARK - 4, start + right - left + 8, WORD_MARK - WORD_FOOT + foot + 8)))

    # iOS
    dark = write('sprechi_icon_dark.svg', svg(fill(NIGHT), group(mark)))
    tinted = write('sprechi_icon_tinted.svg', svg(group([(i, grey(c), d) for i, c, d in mark])))
    for entry in json.loads((IOS / 'Contents.json').read_text())['images']:
        look = {a['appearance']: a['value'] for a in entry.get('appearances', [])}.get('luminosity')
        px = float(entry['size'].split('x')[0]) * int(entry.get('scale', '1x')[0])
        source = {None: icon, 'dark': dark, 'tinted': tinted}[look]
        save(picture(source, round(px), clear=look == 'tinted'), IOS / entry['filename'])

    # Android: the mark again, smaller, so that no launcher shape can touch it
    k = MARK_DP / LAYER * 1024 / (y1 - y0)
    move = f'translate({num(512 - 512 * k)} {num(512 - (512 - LOWER) * k)}) scale({k:.5f})'
    reach = max(hypot(x - 512, y - 512 + LOWER) for x, y in points) * k * LAYER / 1024
    if reach > SAFE / 2:
        raise SystemExit(f'the mark reaches {reach:.1f} dp from the middle, more than the safe {SAFE / 2} dp')
    layers = {
        'background': write('sprechi_android_background.svg', svg(fill(ground))),
        'foreground': write('sprechi_android_foreground.svg', svg(group(mark, move=move))),
        'monochrome': write('sprechi_android_monochrome.svg', svg(group(mark, '#FFFFFF', move))),
    }
    # Android 7 shows the plain file as it is, so this one brings its own rounded corners.
    old = svg(f'  <rect id="ground" x="32" y="32" width="960" height="960" rx="208" fill="{ground}"/>',
              group(mark, move='translate(32 32) scale(.9375)'))
    for density, scale in DENSITIES.items():
        for layer, source in layers.items():
            save(picture(source, round(LAYER * scale), clear=layer != 'background'), RES / f'mipmap-{density}/ic_launcher_{layer}.png')
        save(picture(old, round(48 * scale), clear=True), RES / f'mipmap-{density}/ic_launcher.png')

    # The stores: Apple takes 1024 px, Google Play only 512.
    for px in (1024, 512):
        save(picture(icon, px), BRAND / f'sprechi_icon_{px}.png')

    print(f'{len(set(written))} files written; on Android the mark reaches {reach:.1f} of the safe {SAFE / 2:.0f} dp')


if __name__ == '__main__':
    main()
