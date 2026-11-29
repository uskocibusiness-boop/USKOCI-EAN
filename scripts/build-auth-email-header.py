"""Compose the current app's untouched raster lockup and rounded slogan for email."""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/brand/premium-entry/logo.png"
FONT = ROOT / "assets/generated/uskoci-rounded.ttf"
OUTPUT = ROOT / "assets/brand/email/uskoci-auth-header.png"
SLOGAN = "Vaš partner za svaki zadatak."


def main() -> None:
    source = Image.open(SOURCE).convert("RGBA")
    bounds = source.getbbox()
    if bounds is None:
        raise ValueError("The original logo is empty")
    logo = source.crop(bounds)
    logo.thumbnail((820, 270), Image.Resampling.LANCZOS)

    canvas = Image.new("RGB", (960, 380), "#ffffff")
    canvas.paste(logo, ((960 - logo.width) // 2, 22), logo)
    draw = ImageDraw.Draw(canvas)
    font = ImageFont.truetype(str(FONT), 38)
    text_bounds = draw.textbbox((0, 0), SLOGAN, font=font)
    text_width = text_bounds[2] - text_bounds[0]
    if text_width > 880:
        raise ValueError("The slogan does not fit the email header")
    draw.text(((960 - text_width) / 2, 315 - text_bounds[1]), SLOGAN,
              font=font, fill="#244638")
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(OUTPUT, format="PNG", optimize=True)
    print(f"{OUTPUT}: {canvas.width}x{canvas.height}, {OUTPUT.stat().st_size} bytes")


if __name__ == "__main__":
    main()
