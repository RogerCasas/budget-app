#!/usr/bin/env python3
"""Makes every app icon from Roger's logo.

Run from the repository root after changing the logo:

    pip install pillow
    python3 tool/make_icons.py assets/logo/logo-source.png

The outputs are committed, so building the app does not need Python. This
script is a developer tool only: it is not part of the app.
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw

# The logo's three colours, measured from the original image.
GREEN = (0x06, 0x97, 0x6C)
ORANGE = (0xF8, 0xA2, 0x0F)
NAVY = (0x1F, 0x2A, 0x3C)
PALETTE = [GREEN, ORANGE, NAVY]
WHITE = (255, 255, 255)


# GOAL: turn the white background into transparency, keeping smooth edges.
# HOW:  every pixel is a mix of white and one of the logo's colours. Find
#       the nearest logo colour, then how far the pixel is from white
#       towards it (0 = white, 1 = full colour): that is its opacity.
#       Writing the pure colour with that opacity keeps the anti-aliased
#       edges soft on any background, without a white fringe.
# RESULT: an RGBA logo, cropped to its shapes, centred on a square.
def cut_out(src: Image.Image) -> Image.Image:
    src = src.convert("RGB")
    if src.width > 1024:  # plenty for a 512 px logo, and 4x faster
        src = src.resize((1024, round(src.height * 1024 / src.width)), Image.LANCZOS)
    out = Image.new("RGBA", src.size)
    px, po = src.load(), out.load()
    for y in range(src.height):
        for x in range(src.width):
            p = px[x, y]
            d = [255 - v for v in p]  # pixel's distance from white
            best, best_a, best_err = WHITE, 0.0, float("inf")
            for c in PALETTE:
                dc = [255 - v for v in c]
                a = sum(i * j for i, j in zip(d, dc)) / sum(j * j for j in dc)
                a = min(max(a, 0.0), 1.0)
                err = sum((i - a * j) ** 2 for i, j in zip(d, dc))
                if err < best_err:
                    best, best_a, best_err = c, a, err
            alpha = round(best_a * 255)
            po[x, y] = (*best, alpha if alpha > 8 else 0)
    box = out.getbbox()
    out = out.crop(box)
    side = max(out.size)
    square = Image.new("RGBA", (side, side))
    square.paste(out, ((side - out.width) // 2, (side - out.height) // 2))
    return square


def fit(logo: Image.Image, canvas: int, content: float) -> Image.Image:
    """The logo scaled to `content` of a transparent square `canvas`."""
    size = round(canvas * content)
    img = Image.new("RGBA", (canvas, canvas))
    small = logo.resize((size, size), Image.LANCZOS)
    img.paste(small, ((canvas - size) // 2,) * 2, small)
    return img


# GOAL: fit the logo inside a circle as big as possible (Android masks).
# HOW:  the logo is lopsided (the green tip sticks out top-right), so its
#       box centre is not the best centre. Try centres on a grid and keep
#       the one whose farthest opaque point is closest: the smallest
#       circle around the logo.
# RESULT: the logo placed so that circle has the given radius, centred.
def fit_round(logo: Image.Image, canvas: int, radius: float) -> Image.Image:
    small = logo.resize((256, 256), Image.LANCZOS)
    a = small.getchannel("A").load()
    pts = [(x, y) for y in range(0, 256, 2) for x in range(0, 256, 2) if a[x, y] > 128]
    best = None
    for cy in range(64, 193, 4):
        for cx in range(64, 193, 4):
            r = max((x - cx) ** 2 + (y - cy) ** 2 for x, y in pts) ** 0.5
            if best is None or r < best[0]:
                best = (r, cx, cy)
    r, cx, cy = best
    scale = radius * canvas / r  # canvas pixels per 256-grid pixel
    size = round(256 * scale)
    big = logo.resize((size, size), Image.LANCZOS)
    img = Image.new("RGBA", (canvas, canvas))
    img.paste(big, (round(canvas / 2 - cx * scale), round(canvas / 2 - cy * scale)), big)
    return img


def on_tile(logo: Image.Image, size: int, content: float) -> Image.Image:
    """The logo on a white rounded square (Windows, Linux, old Android)."""
    tile = Image.new("RGBA", (size, size))
    ImageDraw.Draw(tile).rounded_rectangle(
        (0, 0, size - 1, size - 1), radius=size // 5, fill=WHITE + (255,)
    )
    return Image.alpha_composite(tile, fit(logo, size, content))


def main(source: str) -> None:
    root = Path(__file__).resolve().parent.parent
    logo = cut_out(Image.open(source))
    assets = root / "assets" / "logo"
    assets.mkdir(parents=True, exist_ok=True)
    # In-app logo (lock screen, About) and the Linux window icon.
    fit(logo, 512, 1.0).save(assets / "logo.png")
    on_tile(logo, 256, 0.78).save(assets / "app_icon.png")

    # Android: adaptive icon (Android 8+; our minimum is Android 9).
    # The launcher shows only the middle 72 dp of the 108 dp square, cut
    # into a circle, squircle... So the logo goes inside a circle of
    # radius 33 dp (the "safe zone" Google gives), whatever the mask.
    res = root / "android" / "app" / "src" / "main" / "res"
    densities = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
    for name, scale in densities.items():
        folder = res / f"mipmap-{name}"
        folder.mkdir(exist_ok=True)
        fg = fit_round(logo, round(108 * scale), 33 / 108)
        fg.save(folder / "ic_launcher_foreground.png")
        # Android 13 "themed icons": one colour, the system tints it.
        mono = Image.new("RGBA", fg.size, (0, 0, 0, 0))
        mono.putalpha(fg.getchannel("A"))
        mono.save(folder / "ic_launcher_monochrome.png")
        # Plain icon for launchers that ignore adaptive icons.
        on_tile(logo, round(48 * scale), 0.78).save(folder / "ic_launcher.png")

    # Windows: one .ico holding every size Explorer and the taskbar use.
    ico = on_tile(logo, 256, 0.78)
    ico.save(
        root / "windows" / "runner" / "resources" / "app_icon.ico",
        sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (256, 256)],
    )
    print("Icons written.")


if __name__ == "__main__":
    main(sys.argv[1])
