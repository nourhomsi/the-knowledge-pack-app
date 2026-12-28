#!/usr/bin/env python3
"""توليد أيقونات التطبيق (ic_launcher / ic_launcher_round) بكل الأحجام.

الأيقونات ملفات PNG ثنائية لا تُرفع إلى GitHub، لذلك تُولَّد محليًا بهذا
السكربت (يتطلب Pillow: pip install Pillow). التصميم: خلفية teal مدوّرة
الزوايا (أو دائرة للنسخة الدائرية)، صندوق ذهبي بسقف فاتح وشريط كريمي،
وحرفا KP بالكريمي أسفل الصندوق.
"""
import argparse
import os
import sys

try:
    from PIL import Image, ImageDraw
except ImportError:
    sys.exit("Pillow غير مثبّتة: pip install Pillow")

# الألوان الأصلية
TEAL = (11, 85, 99, 255)
GOLD = (201, 151, 28, 255)
GOLD_LIGHT = (224, 176, 64, 255)
CREAM = (250, 246, 235, 255)

SIZES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}

# إحداثيات التصميم على شبكة 192x192، تُرسم مضاعفة ثم تُصغَّر لتنعيم الحواف
BASE = 192
SS = 8


def render(round_icon=False):
    s = BASE * SS
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def X(v):
        return v * SS

    # الخلفية
    if round_icon:
        d.ellipse([0, 0, s - 1, s - 1], fill=TEAL)
    else:
        d.rounded_rectangle([0, 0, s - 1, s - 1], radius=X(32), fill=TEAL)

    # الصندوق: سقف مثلث فاتح وجسم ذهبي وشريط كريمي في المنتصف
    d.polygon([(X(42), X(58)), (X(150), X(58)), (X(96), X(30))], fill=GOLD_LIGHT)
    d.rectangle([X(42), X(58), X(150) - 1, X(139) - 1], fill=GOLD)
    d.rectangle([X(89), X(58), X(103) - 1, X(139) - 1], fill=CREAM)

    # حرف K
    d.rectangle([X(74.5), X(152.5), X(81.5) - 1, X(176.5) - 1], fill=CREAM)
    d.polygon([(X(80), X(165)), (X(89), X(153)), (X(96), X(153)), (X(84), X(167))], fill=CREAM)
    d.polygon([(X(82), X(163)), (X(96), X(176)), (X(88), X(176)), (X(79), X(166))], fill=CREAM)

    # حرف P
    d.rectangle([X(101.5), X(152.5), X(108.5) - 1, X(176.5) - 1], fill=CREAM)
    d.rounded_rectangle([X(102), X(153), X(119) - 1, X(167) - 1], radius=X(3), fill=CREAM)
    d.rounded_rectangle([X(108), X(158.5), X(113.5) - 1, X(162.5) - 1], radius=X(2), fill=TEAL)

    return img


def main():
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--res-dir",
        default=os.path.join(root, "app", "res"),
        help="مجلد res الذي تُكتب فيه مجلدات mipmap-* (الافتراضي: app/res)",
    )
    args = parser.parse_args()

    square = render(round_icon=False)
    round_icon = render(round_icon=True)
    for density, size in SIZES.items():
        out_dir = os.path.join(args.res_dir, f"mipmap-{density}")
        os.makedirs(out_dir, exist_ok=True)
        for name, master in (("ic_launcher.png", square), ("ic_launcher_round.png", round_icon)):
            path = os.path.join(out_dir, name)
            icon = master.resize((size, size), Image.LANCZOS)
            # تكميم لوني يبقي حجم PNG قريبًا من الأيقونات الأصلية
            icon.quantize(colors=64, method=Image.FASTOCTREE).save(path, optimize=True)
            print(f"{path} ({size}x{size})")


if __name__ == "__main__":
    main()
