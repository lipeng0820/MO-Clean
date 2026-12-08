#!/usr/bin/env python3
"""
Builds a crisp Retina-ready multi-resolution DMG background TIFF (760x444 @1x + 1520x888 @2x)
from MO's luminous glass robot artwork with VisionOS-grade frosted glass cues.
"""
import subprocess
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont


def load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    candidates = [
        ("/System/Library/Fonts/PingFang.ttc", 2 if bold else 0),
        ("/System/Library/Fonts/STHeiti Medium.ttc", 0),
        ("/System/Library/Fonts/HelveticaNeue.ttc", 1 if bold else 0),
        ("/System/Library/Fonts/SFNS.ttf", 0),
    ]
    for path, idx in candidates:
        p = Path(path)
        if p.exists():
            try:
                return ImageFont.truetype(str(p), size=size, index=idx)
            except Exception:
                try:
                    return ImageFont.truetype(str(p), size=size)
                except Exception:
                    continue
    return ImageFont.load_default()


def render_canvas(source_path: Path, version: str, scale: int = 2) -> Image.Image:
    W, H = 760 * scale, 444 * scale
    src = Image.open(source_path).convert("RGBA")

    # Aspect-fill crop centered horizontally and slightly biased upward so reflection sits cleanly
    sw, sh = src.size
    target_ratio = W / H
    src_ratio = sw / sh
    if src_ratio > target_ratio:
        new_w = int(sh * target_ratio)
        left = (sw - new_w) // 2
        cropped = src.crop((left, 0, left + new_w, sh))
    else:
        new_h = int(sw / target_ratio)
        top = (sh - new_h) // 2
        cropped = src.crop((0, top, sw, top + new_h))

    base = cropped.resize((W, H), Image.Resampling.LANCZOS)
    overlay = Image.new("RGBA", (W, H), (255, 255, 255, 0))

    # 1. Pure luminous frosted-glass landing pads (using white-transparent canvas -> zero gray halo!)
    def draw_glass_pad(cx_pt: int, cy_pt: int, r_pt: int):
        cx, cy, r = cx_pt * scale, cy_pt * scale, r_pt * scale
        pad_fill = Image.new("RGBA", (W, H), (255, 255, 255, 0))
        pf = ImageDraw.Draw(pad_fill)
        pf.rounded_rectangle(
            [cx - r, cy - r, cx + r, cy + r],
            radius=28 * scale,
            fill=(255, 255, 255, 62),
        )
        pad_fill = pad_fill.filter(ImageFilter.GaussianBlur(radius=1.5 * scale))
        overlay.alpha_composite(pad_fill)

        pad_rim = Image.new("RGBA", (W, H), (255, 255, 255, 0))
        pr = ImageDraw.Draw(pad_rim)
        pr.rounded_rectangle(
            [cx - r, cy - r, cx + r, cy + r],
            radius=28 * scale,
            fill=None,
            outline=(255, 255, 255, 175),
            width=max(1, int(1.4 * scale)),
        )
        overlay.alpha_composite(pad_rim)

    draw_glass_pad(158, 192, 62)
    draw_glass_pad(602, 192, 62)

    draw = ImageDraw.Draw(overlay)

    # 2. Top brand header pill
    title_text = f"MO-Clean（摩可灵）v{version}"
    title_font = load_font(15 * scale, bold=True)
    tb = draw.textbbox((0, 0), title_text, font=title_font)
    tw, th = tb[2] - tb[0], tb[3] - tb[1]
    px, py = 20 * scale, 7 * scale
    pill_w, pill_h = tw + px * 2, th + py * 2
    pill_x = (W - pill_w) // 2
    pill_y = 22 * scale
    draw.rounded_rectangle(
        [pill_x, pill_y, pill_x + pill_w, pill_y + pill_h],
        radius=pill_h // 2,
        fill=(255, 255, 255, 185),
        outline=(255, 255, 255, 238),
        width=max(1, scale),
    )
    draw.text(
        (pill_x + px - tb[0], pill_y + py - tb[1]),
        title_text,
        font=title_font,
        fill=(18, 38, 82, 245),
    )

    # 3. Clean luminous chevrons flanking the glowing center MO emblem (Left -> Right)
    def draw_chevron(cx_pt: int, cy_pt: int, alpha: int):
        cx, cy = cx_pt * scale, cy_pt * scale
        arm = 9 * scale
        pts = [(cx - arm // 2, cy - arm), (cx + arm // 2, cy), (cx - arm // 2, cy + arm)]
        draw.line(pts, fill=(255, 255, 255, alpha), width=int(2.6 * scale), joint="curve")

    for dx, a in [(248, 130), (263, 215), (497, 130), (512, 215)]:
        draw_chevron(dx, 192, a)

    # 4. Crisp install guide pill cleanly below the floating MO emblem & above ReleaseNote.html
    hint_text = "拖拽左侧 MO.app 至右侧 Applications 完成安装  ·  双击下方查看更新日志"
    hint_font = load_font(11 * scale, bold=False)
    hb = draw.textbbox((0, 0), hint_text, font=hint_font)
    hw, hh = hb[2] - hb[0], hb[3] - hb[1]
    hpx, hpy = 16 * scale, 5 * scale
    hp_w, hp_h = hw + hpx * 2, hh + hpy * 2
    hp_x = (W - hp_w) // 2
    hp_y = 286 * scale
    draw.rounded_rectangle(
        [hp_x, hp_y, hp_x + hp_w, hp_y + hp_h],
        radius=hp_h // 2,
        fill=(255, 255, 255, 192),
        outline=(255, 255, 255, 240),
        width=max(1, scale),
    )
    draw.text(
        (hp_x + hpx - hb[0], hp_y + hpy - hb[1]),
        hint_text,
        font=hint_font,
        fill=(21, 41, 91, 235),
    )

    result = Image.alpha_composite(base, overlay).convert("RGB")
    return result


def main():
    if len(sys.argv) < 4:
        print("Usage: render_dmg_background.py <source.png> <out.tiff> <version> [preview.png]", file=sys.stderr)
        sys.exit(1)
    source = Path(sys.argv[1])
    out_tiff = Path(sys.argv[2])
    version = sys.argv[3]
    preview_png = Path(sys.argv[4]) if len(sys.argv) >= 5 else None

    out_tiff.parent.mkdir(parents=True, exist_ok=True)
    img_2x = render_canvas(source, version, scale=2)
    img_1x = img_2x.resize((760, 444), Image.Resampling.LANCZOS)

    tmp_1x = out_tiff.with_suffix(".1x.png")
    tmp_2x = out_tiff.with_suffix(".2x.png")
    img_1x.save(tmp_1x, format="PNG", dpi=(72, 72))
    img_2x.save(tmp_2x, format="PNG", dpi=(144, 144))

    if preview_png:
        preview_png.parent.mkdir(parents=True, exist_ok=True)
        img_2x.save(preview_png, format="PNG")

    subprocess.run(
        ["/usr/bin/tiffutil", "-cathidpicheck", str(tmp_1x), str(tmp_2x), "-out", str(out_tiff)],
        check=True,
    )
    tmp_1x.unlink(missing_ok=True)
    tmp_2x.unlink(missing_ok=True)
    print(f"Generated Retina DMG background: {out_tiff} ({out_tiff.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
