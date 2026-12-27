#!/usr/bin/env python3
"""Draws the template's own placeholder pictures from plain shapes, so it needs no bought art to run:

  assets/effects/fx_*.png             the soft dots, rings and stars behind sparkles and leaves
  assets/interface/avatar_panel/*.png the Avatar UI's frames, keys and icons
  store/art.png, store/poster.png     the placeholder store pictures

  python3 tools/make_placeholder_art.py      (needs Pillow: pip install pillow)

Swap any of them for art of your own with the same file name (docs/adding-your-art.md). Running this again puts the
placeholders back.
"""
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UI = os.path.join(ROOT, "assets", "interface", "avatar_panel")
FX = os.path.join(ROOT, "assets", "effects")
SS = 4   # drawn this many times larger, then shrunk, for smooth edges


def save(img, folder, name):
    os.makedirs(folder, exist_ok=True)
    img.save(os.path.join(folder, name))


def shape(size, draw):
    """An 8-bit mask of `size`, drawn large by draw(ImageDraw, k)."""
    big = Image.new("L", (size[0] * SS, size[1] * SS), 0)
    draw(ImageDraw.Draw(big), SS)
    return big.resize(size, Image.LANCZOS)


def fill(mask, top, bottom):
    """The mask filled with a colour that runs from top to bottom."""
    w, h = mask.size
    ramp = Image.linear_gradient("L").resize((w, h))
    img = Image.composite(Image.new("RGB", (w, h), bottom), Image.new("RGB", (w, h), top), ramp)
    img.putalpha(mask)
    return img


def white(mask):
    img = Image.new("RGBA", mask.size, (255, 255, 255, 0))
    img.putalpha(mask)
    return img


def chamfer(d, k, box, cut, value=255):
    x0, y0, x1, y1 = [v * k for v in box]
    c = cut * k
    d.polygon([(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c),
               (x0, y0 + c)], fill=value)


def effects():
    def glow(size, fn):
        img = Image.new("L", size)
        w, h = size
        img.putdata([int(255 * max(0.0, min(1.0, fn((x + 0.5) / w * 2 - 1, (y + 0.5) / h * 2 - 1))))
                     for y in range(h) for x in range(w)])
        return white(img)
    r = lambda x, y: (x * x + y * y) ** 0.5
    save(glow((64, 64), lambda x, y: (1 - r(x, y)) ** 1.6 if r(x, y) < 1 else 0), FX, "fx_soft_dot.png")
    save(glow((128, 128), lambda x, y: 1 - (abs(r(x, y) - 0.84) / 0.13) ** 2), FX, "fx_ring.png")
    save(glow((64, 64), lambda x, y: 1.2 * (1 - (abs(x) ** 0.5 + abs(y) ** 0.5)) + 0.9 * (1 - r(x, y) / 0.3)
              if r(x, y) < 0.3 else 1.2 * (1 - (abs(x) ** 0.5 + abs(y) ** 0.5))), FX, "fx_star.png")
    save(glow((16, 64), lambda x, y: (1 - x * x) ** 2 * (1 - y * y) ** 1.5), FX, "fx_streak.png")
    save(white(shape((64, 64), lambda d, k: d.polygon([(32 * k, 8 * k), (46 * k, 32 * k), (32 * k, 56 * k),
                                                       (18 * k, 32 * k)], fill=255))), FX, "fx_fleck.png")


def panel():
    light, low = (238, 246, 252), (196, 212, 228)
    # a key: its face, with a darker lip along the bottom 27% (the panel keeps the lip thin on any size of key)
    w, h = 256, 128
    whole = shape((w, h), lambda d, k: chamfer(d, k, (6, 4, w - 6, h - 6), 16))
    face = shape((w, h), lambda d, k: chamfer(d, k, (6, 4, w - 6, 92), 16))
    key = fill(whole, (108, 124, 150), (84, 98, 124))
    key.paste(fill(face, light, low), (0, 0), face)
    save(key, UI, "key.png")
    # the tab behind a caption: slanted on its right side
    save(fill(shape((512, 256), lambda d, k: d.polygon([(0, 0), (500 * k, 0), (440 * k, 256 * k), (0, 256 * k)], fill=255)),
              light, low), UI, "tab.png")
    # frames: a rim with nothing inside
    def frame(size, rim, cut):
        w, h = size
        out = shape(size, lambda d, k: chamfer(d, k, (4, 4, w - 4, h - 4), cut))
        hole = shape(size, lambda d, k: chamfer(d, k, (4 + rim, 4 + rim, w - 4 - rim, h - 4 - rim), cut * 0.8))
        return fill(ImageChops.subtract(out, hole), (222, 234, 246), (132, 150, 178))
    save(frame((1024, 512), 34, 96), UI, "bar_frame.png")
    save(frame((512, 512), 22, 60), UI, "portrait_frame.png")
    # icons
    def stroke(points, width):
        def draw(d, k):
            pts = [(x * k, y * k) for x, y in points]
            d.line(pts, fill=255, width=width * k, joint="curve")
            for x, y in (pts[0], pts[-1]):
                r = width * k / 2
                d.ellipse((x - r, y - r, x + r, y + r), fill=255)
        return draw
    save(fill(shape((256, 256), stroke([(92, 50), (172, 128), (92, 206)], 44)), light, low), UI, "arrow_right.png")
    save(fill(shape((256, 256), stroke([(48, 136), (104, 194), (208, 70)], 40)), light, low), UI, "confirm.png")
    # the panel shows only the middle of this one: 180 x 99 px from (90, 79)
    def back(d, k):
        d.polygon([(100 * k, 128 * k), (156 * k, 86 * k), (156 * k, 170 * k)], fill=255)
        d.rectangle((150 * k, 117 * k, 260 * k, 139 * k), fill=255)
    save(white(shape((360, 256), back)), UI, "backspace.png")
    # behind it all: a soft blur of a few colours, and a shade round the edge
    blur = Image.new("RGB", (512, 256), (44, 62, 84))
    d = ImageDraw.Draw(blur)
    for box, col in (((-40, -60, 220, 170), (70, 110, 150)), ((280, 60, 560, 300), (50, 120, 120)),
                     ((380, -40, 540, 110), (170, 130, 80)), ((120, 150, 300, 300), (60, 70, 120))):
        d.ellipse(box, fill=col)
    save(blur.filter(ImageFilter.GaussianBlur(46)), UI, "backdrop.png")
    shade = Image.new("L", (256, 256), 70)
    ImageDraw.Draw(shade).rectangle((22, 22, 234, 234), fill=230)
    save(shade.filter(ImageFilter.GaussianBlur(12)).convert("RGB"), UI, "shade.png")


def store():
    def font(weight, size):
        return ImageFont.truetype(os.path.join(ROOT, "assets", "fonts", "Outfit-%s.ttf" % weight), size)
    for name, (w, h) in (("art.png", (1536, 1024)), ("poster.png", (1024, 1384))):
        img = Image.composite(Image.new("RGB", (w, h), (61, 108, 156)), Image.new("RGB", (w, h), (156, 199, 230)),
                              Image.linear_gradient("L").resize((w, h)))
        d = ImageDraw.Draw(img)
        d.text((w / 2, h * 0.24), "New Experience", font=font("Bold", w // 12), fill="white", anchor="mm")
        d.polygon([(w * 0.33, h * 0.5), (w * 0.67, h * 0.5), (w * 0.78, h * 0.82), (w * 0.22, h * 0.82)],
                  outline=(233, 180, 76), width=6)
        d.text((w / 2, h * 0.92), "Placeholder art: replace with your game's own", font=font("Medium", w // 46),
               fill="white", anchor="mm")
        save(img, os.path.join(ROOT, "store"), name)


if __name__ == "__main__":
    effects()
    panel()
    store()
    print("placeholder art drawn")
