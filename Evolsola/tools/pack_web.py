# -*- coding: utf-8 -*-
"""Web 包后处理：注入容器适配脚本 + 打包 evolsola-web.zip。

用法（先导出 build/web）：
    godot --headless --path Evolsola --export-release "Web" build/web/index.html
    python Evolsola/tools/pack_web.py

做的事：
  1. 把 tools/web_adapter.js 复制到 build/web/web_adapter.js；
  2. 在 build/web/index.html 的 </head> 前插入 <script src="web_adapter.js"></script>（幂等）；
  3. 把 build/web 下除 *.import 以外的全部文件打成 build/evolsola-web.zip（index.html 在最前）。
"""
import os
import shutil
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
WEB = os.path.join(ROOT, "build", "web")
OUT = os.path.join(ROOT, "build", "evolsola-web.zip")
TAG_BEGIN = "<!-- evol-adapter -->"
TAG_END = "<!-- /evol-adapter -->"


def inject():
    shutil.copyfile(os.path.join(HERE, "web_adapter.js"), os.path.join(WEB, "web_adapter.js"))
    p = os.path.join(WEB, "index.html")
    s = open(p, encoding="utf-8").read()
    while TAG_BEGIN in s and TAG_END in s:
        a = s.index(TAG_BEGIN)
        b = s.index(TAG_END) + len(TAG_END)
        s = s[:a] + s[b:]
    snip = TAG_BEGIN + '<script src="web_adapter.js"></script>' + TAG_END
    assert "</head>" in s, "index.html 缺少 </head>"
    s = s.replace("</head>", snip + "\n</head>", 1)
    open(p, "w", encoding="utf-8", newline="\n").write(s)
    return p


def pack():
    files = [f for f in os.listdir(WEB) if not f.endswith(".import") and os.path.isfile(os.path.join(WEB, f))]
    files.sort(key=lambda f: (f != "index.html", f))
    if os.path.exists(OUT):
        os.remove(OUT)
    with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for f in files:
            z.write(os.path.join(WEB, f), f)
    return files


if __name__ == "__main__":
    inject()
    fs = pack()
    print("injected web_adapter.js ->", os.path.join(WEB, "index.html"))
    print("files:", len(fs), "zip:", os.path.getsize(OUT))
