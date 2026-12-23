#!/usr/bin/env python3
"""Store pictures (1320x2868) and README pictures from plain screenshots.

usage: store-pictures.py SHOTS_DIR   (needs <screen>-light.png and <screen>-dark.png, and Google Chrome)
"""
import pathlib, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parents[3]
SHOTS = pathlib.Path(sys.argv[1]).resolve()
FONT = (ROOT / "ios/Marquee/Resources/Fonts/Figtree-ExtraBold.ttf").as_uri()
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
# screen, words, (day ground, day ink), (night ground, night ink)
PEACH, WINE, TINT = ("#FFB8A0", "#3D0A1B"), ("#6B1230", "#FFEEE7"), ("#FFE3D9", "#3D0A1B")
DEEP, NIGHT = ("#4A0C22", "#FFEEE7"), ("#571527", "#FFEEE7")
PICTURES = [
    ("home", "An hour free?<br>Here's what fits.", PEACH, DEEP),
    ("library", "Everything you've<br>seen, on one wall.", WINE, NIGHT),
    ("next", "Always know which<br>episode is next.", TINT, DEEP),
    ("log", "Rate it in seats.<br>Say why you did.", PEACH, NIGHT),
    ("stats", "See where all<br>the hours went.", WINE, DEEP),
    ("you", "Your year in films<br>and TV, in colour.", TINT, NIGHT),
]
PHONE = "border-radius:{r}px;border:{b}px solid #170509;display:block;box-sizing:content-box"


def render(html, size, out, clear=False):
    out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as work:
        page = pathlib.Path(work, "p.html")
        page.write_text(f"<meta charset=utf-8><style>@font-face{{font-family:F;src:url({FONT})}}*{{margin:0}}body{{width:{size[0]}px;height:{size[1]}px;overflow:hidden}}</style>{html}")
        command = [CHROME, "--headless=new", f"--user-data-dir={work}/c", "--allow-file-access-from-files", "--hide-scrollbars",
                   "--force-device-scale-factor=1", f"--window-size={size[0]},{size[1]}", "--virtual-time-budget=3000", f"--screenshot={out}", page.as_uri()]
        if clear:
            command.insert(2, "--default-background-color=00000000")
        subprocess.run(command, check=True, capture_output=True, timeout=60)


for number, (screen, words, day, night) in enumerate(PICTURES, 1):
    for mode, (ground, ink) in (("light", day), ("dark", night)):
        shot = (SHOTS / f"{screen}-{mode}.png").as_uri()
        render(f"""<div style="background:{ground};width:1320px;height:2868px;position:relative">
<p style="font:800 132px/1.06 F;letter-spacing:-4px;color:{ink};text-align:center;padding-top:190px">{words}</p>
<img src="{shot}" style="{PHONE.format(r=150, b=16)};width:1060px;position:absolute;left:114px;top:620px"></div>""",
               (1320, 2868), ROOT / f"docs/store/{'day' if mode == 'light' else 'night'}/{number}-{screen}.png")

for mode in ("light", "dark"):
    phones = "".join(f'<img src="{(SHOTS / f"{s}-{mode}.png").as_uri()}" style="{PHONE.format(r=52, b=6)};width:372px">'
                     for s in ("library", "show", "home", "stats", "you"))
    render(f'<div style="display:flex;gap:36px;padding:12px">{phones}</div>', (2088, 860), ROOT / f"docs/screenshots/hero-{mode}.png", clear=True)
    for screen in ("home", "show", "stats"):
        subprocess.run(["sips", "-Z", "1311", str(SHOTS / f"{screen}-{mode}.png"), "--out", str(ROOT / f"docs/screenshots/{screen}-{mode}.png")],
                       check=True, capture_output=True)
