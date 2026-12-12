"""生成可直接打开的 DSplay 多方案布局评审 HTML。"""
import base64
import json
import re
from io import BytesIO
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
ATLAS = HERE.parent / "atlas"
REPO = HERE.parent.parent
DEST = HERE.parent / "DSplay-多方案布局评审.html"
assets = {}


def include(path, key, photographic_reference=False):
    data = path.read_bytes()
    fmt = path.suffix[1:]
    if photographic_reference:
        with Image.open(path) as img:
            buf = BytesIO()
            img.convert("RGB").save(buf, format="WEBP", quality=92, method=5)
            data, fmt = buf.getvalue(), "webp"
    assets[key] = f"data:image/{fmt};base64," + base64.b64encode(data).decode("ascii")


captures = {}
for path in sorted((ATLAS / "captures").glob("*.webp")):
    with Image.open(path) as im:
        captures[path.stem] = im.size
    include(path, "captures/" + path.name)
(HERE / "evidence.js").write_text("window.layoutCaptures=" + json.dumps(captures, separators=(",", ":")) + ";\n", encoding="utf-8")
for path in sorted((ATLAS / "art").iterdir()):
    if path.is_file():
        include(path, "art/" + path.name)
for path in sorted((HERE.parent / "mobile-tv-login").glob("*.png")):
    include(path, "ref/" + path.name, photographic_reference=True)
for name in ["login-glacier.webp", "dsplay_icon.png"]:
    include(REPO / "assets" / name, "../../assets/" + name)

html = (HERE / "index.html").read_text(encoding="utf-8")
html = re.sub(r'<link rel="stylesheet" href="([^"]+)">', lambda m: "<style>\n" + (HERE / m[1]).read_text(encoding="utf-8") + "\n</style>", html)
scripts = re.findall(r'<script defer src="([^"]+)"></script>', html)
html = re.sub(r'<script defer src="([^"]+)"></script>', "", html)
html = html.replace('="../../assets/dsplay_icon.png"', '="' + assets["../../assets/dsplay_icon.png"] + '"')
code = ['window.layoutRepoRoot="../";window.atlasAssets=' + json.dumps(assets, separators=(",", ":")) + ";"]
code.extend((HERE / file).read_text(encoding="utf-8") for file in scripts)
inline = "".join("<script>\n" + source.replace("</script", "<\\/script") + "\n</script>" for source in code)
DEST.write_text(html.replace("</body>", inline + "</body>"), encoding="utf-8")
print(f"{DEST.name}, {DEST.stat().st_size:,} bytes, {len(captures)} Flutter screenshots")
