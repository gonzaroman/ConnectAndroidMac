#!/usr/bin/env python3
"""Writes the website (GitHub Pages serves docs/): the home page, the guides (their text is in guides.py) and sitemap.xml."""
import html, json, pathlib, re
from guides import GUIDES

ROOT = pathlib.Path(__file__).resolve().parent.parent
SITE = "https://gonzaroman.github.io/ConnectAndroidMac/"
REPO = "https://github.com/gonzaroman/ConnectAndroidMac"
DMG = REPO + "/releases/latest/download/CableToMac.dmg"
LINE = "curl -fsSL https://raw.githubusercontent.com/gonzaroman/ConnectAndroidMac/main/install.sh | bash"
VERSION = re.search(r"CFBundleShortVersionString</key><string>([^<]+)", (ROOT / "Resources/Info.plist").read_text())[1]

T = dict(
    title="Connect Android to Mac by USB: Free App | CableToMac",
    desc="Connect your Android phone to your Mac with a USB cable. Transfer photos and files, or open the phone in Finder. Free and open source.",
    h1="Connect Android to Mac",
    lead="Plug the phone in and it shows up on your Mac: photos, files, battery, and a disk in Finder. All it takes is the USB cable.",
    download="Download for Mac", source="View on GitHub",
    fine="Free and open source. macOS 14 or later, Apple silicon and Intel.",
    hero=("connect-android-to-mac", "CableToMac showing a connected Android phone: battery, storage and latest photos"),
    why="Plug in an iPhone and your Mac shows it. Plug in an Android and nothing happens.",
    why2="Finder can't read the protocol Android uses to share files over USB. CableToMac can, so your phone appears as soon as you connect it.",
    rows=[
        ("Transfer photos from Android to Mac", "“Import new” copies only the photos and videos you haven't saved yet, sorted into folders by month. Or browse the whole gallery, play videos without copying them, and drag what you want to Finder.", ("transfer-photos-from-android-to-mac", "Android photo gallery on a Mac, sorted by month")),
        ("Manage the files on your phone", "Create folders, rename, delete, and copy in both directions by dragging. Files over 4 GB work too. Deleting is permanent on Android, so the app always asks first.", ("android-file-manager-for-mac", "Folders of an Android phone in CableToMac's file manager")),
        ("Only charging? It tells you what to tap", "Most Android phones only charge until you allow file transfer. CableToMac notices, and shows you the three taps that fix it.", ("android-only-charging-on-mac", "Steps to turn on File transfer when an Android phone is only charging")),
    ],
    finder=("Your Android phone in Finder", "The phone appears under Locations with its own name, like a USB drive. Open, save and copy from any app, and eject it when you're done.", "Locations", "Your Mac", "Trash"),
    how="How to connect an Android phone to a Mac",
    steps=[("Open CableToMac", "It lives in the menu bar and waits for your phone."), ("Plug in the USB cable", "Use one that carries data. Some cables only charge."), ("Choose “File transfer” on the phone", "Swipe down, tap the USB notification and pick it.")],
    install="Install", line="With one line", line_p="Open Terminal, paste this and press Return. It downloads the latest version, checks that it arrived intact and copies it to Applications.",
    copy="Copy", copied="Copied", hand="By hand",
    hand_p="Download the .dmg and drag the app to Applications. The first time, macOS will block it, because the app isn't registered in Apple's paid developer program. Go to System Settings → Privacy &amp; Security and click <b>Open Anyway</b>. You only do this once.",
    faq_h="Questions",
    faq=[
        ("Why doesn't my Android phone show up on my Mac?", "Finder doesn't support MTP, the protocol Android uses to share files over USB, so it shows nothing. You need an app that does. If the phone doesn't show up in CableToMac either, try another cable, unlock the phone, check that it is set to “File transfer”, and quit similar apps, because only one can use the phone at a time."),
        ("How do I transfer photos from Android to Mac?", "Connect the phone with a USB cable, open CableToMac and click “Import new”. It copies the photos and videos you haven't saved yet to your Pictures folder, sorted by month. You can also pick some in the gallery and drag them to Finder."),
        ("Does it work with Samsung, Pixel or Xiaomi?", "It should work with any Android phone that offers “File transfer”. So far it is tested with a Xiaomi 14T and a Xiaomi Mi 10 Lite 5G. If you try another one, tell us on GitHub how it goes."),
        ("Do I need USB debugging, or an app on the phone?", "No. Nothing to install or change on the phone. Just the cable."),
        ("How fast is it?", "About 39 MB/s from phone to Mac and 24 MB/s from Mac to phone, copying a 4.4 GB file with a Xiaomi Mi 10 Lite 5G. It depends on the phone and the cable."),
        ("Is it really free? What about my data?", "It is free, with no ads or accounts, and the code is public under the MIT license. Your files go through the cable and nowhere else. The app only goes online to look for new versions on GitHub and download them if you say so."),
    ],
    foot="CableToMac is an independent project, not affiliated with Google or Apple. Android is a trademark of Google LLC. Mac is a trademark of Apple Inc.",
    issues="Report a problem", license="MIT license")

CSS = """
:root{--ink:#0d1b34;--soft:#50607c;--paper:#fff;--wash:#eaf3ff;--line:#d3e0f2;--blue:#1268e8;--deep:#0b3fae;--cable:#0d1b34;color-scheme:light dark}
@media(prefers-color-scheme:dark){:root{--ink:#eef4ff;--soft:#a7b6d0;--paper:#0a1222;--wash:#101d36;--line:#22355a;--blue:#4d9bff;--deep:#8fc0ff;--cable:#dbe8ff}}
*{box-sizing:border-box}html{scroll-behavior:smooth;-webkit-text-size-adjust:100%}
body{margin:0;background:var(--paper);color:var(--ink);font:18px/1.6 -apple-system,BlinkMacSystemFont,"SF Pro Text","Segoe UI",Roboto,sans-serif}
.w{width:min(1120px,100% - 48px);margin-inline:auto}a{color:var(--blue)}img{display:block;max-width:100%;height:auto}
:focus-visible{outline:3px solid var(--blue);outline-offset:3px;border-radius:6px}
h1,h2,h3{line-height:1.12;letter-spacing:-.022em;text-wrap:balance;margin:0}p{margin:0;text-wrap:pretty}
h2{font-size:clamp(1.8rem,3.6vw,2.6rem);font-weight:750}
nav{display:flex;align-items:center;gap:24px;padding:18px 0;font-size:16px}nav a{color:inherit;text-decoration:none}nav a:hover{text-decoration:underline}
nav .n{display:flex;align-items:center;gap:8px;font-weight:700;margin-right:auto}
.top{background:var(--wash);overflow:hidden}
.hero{padding:clamp(28px,5vw,64px) 0 clamp(36px,5vw,64px)}
h1{font-size:clamp(2.7rem,8.6vw,6.4rem);font-weight:800;letter-spacing:-.036em;line-height:1}
.lead{font-size:clamp(1.12rem,2vw,1.4rem);line-height:1.45;color:var(--soft);max-width:34em;margin:24px 0 30px}
.b{display:inline-block;padding:13px 24px;border-radius:12px;font-weight:650;text-decoration:none;border:2px solid var(--blue);white-space:nowrap}
.b.f{background:#1268e8;border-color:#1268e8;color:#fff}.b.f:hover{background:#0b52c0;border-color:#0b52c0}.b.o:hover{background:var(--paper)}
.acts{display:flex;flex-wrap:wrap;gap:12px}.fine{font-size:15px;color:var(--soft);margin-top:16px}
.scene{display:grid;grid-template-columns:minmax(110px,170px) minmax(40px,130px) 1fr;align-items:end}
.phone{aspect-ratio:9/18.6;border-radius:26px;background:linear-gradient(150deg,#52b0ff,#0d45bf);border:7px solid #10131a;position:relative;margin-bottom:96px}
.phone:before{content:"";position:absolute;top:9px;left:50%;width:10px;height:10px;margin-left:-5px;border-radius:50%;background:#10131a}
.phone svg{position:absolute;inset:0;margin:auto;width:46%}
.wire{position:relative;align-self:stretch}.wire svg{position:absolute;bottom:0;left:-85px;width:calc(100% + 87px);height:98px;overflow:visible}
.wire path{fill:none;stroke:var(--cable);stroke-width:7;stroke-linecap:round;vector-effect:non-scaling-stroke}
.shot{border-radius:12px 12px 0 0;box-shadow:0 0 0 1px rgba(13,27,52,.12),0 -6px 60px rgba(11,63,174,.18)}
@media(prefers-reduced-motion:no-preference){.wire svg{animation:plug 1.1s cubic-bezier(.6,0,.2,1) both}.phone svg{animation:on .35s 1s both}@keyframes plug{from{clip-path:inset(-20px 100% -20px -20px)}to{clip-path:inset(-20px)}}@keyframes on{from{opacity:0;transform:scale(.6)}}}
section{padding:clamp(56px,9vw,112px) 0}
.why h2{font-size:clamp(2rem,5vw,3.5rem);max-width:17em}.why p{color:var(--soft);font-size:1.15rem;max-width:38em;margin-top:24px}
.row{display:grid;grid-template-columns:5fr 7fr;gap:clamp(28px,5vw,72px);align-items:center;padding:clamp(28px,4vw,52px) 0}
.row p{color:var(--soft);margin-top:16px}.row img{border-radius:12px;box-shadow:0 0 0 1px var(--line),0 18px 50px rgba(11,63,174,.14)}
.row.r{grid-template-columns:7fr 5fr}.row.r>div:first-child{order:2}.rows{padding-top:0}.rows h2{font-size:clamp(1.6rem,2.8vw,2.15rem)}
.side{background:var(--wash);border-radius:16px;padding:clamp(20px,4vw,40px)}.side ul{list-style:none;margin:0;padding:18px;max-width:330px;margin-inline:auto;background:var(--paper);border-radius:12px;font-size:17px}
.side li{display:flex;align-items:center;gap:12px;padding:8px 10px;border-radius:8px}.side li.h{font-size:14px;font-weight:650;color:var(--soft);padding-bottom:4px}.side li.on{background:#1268e8;color:#fff;font-weight:650}
.side svg{width:22px;height:22px;flex:none;fill:none;stroke:currentColor;stroke-width:1.7;stroke-linejoin:round;stroke-linecap:round}.side .ej{margin-left:auto;width:16px;height:16px}
.blue{background:var(--wash)}ol{list-style:none;counter-reset:s;margin:44px 0 0;padding:0;display:grid;grid-template-columns:repeat(3,1fr);gap:36px}
ol li{counter-increment:s;border-top:4px solid var(--blue);padding-top:18px}ol h3{font-size:1.25rem}ol h3:before{content:counter(s) ". "}ol p{color:var(--soft);margin-top:8px}
.inst{display:grid;grid-template-columns:1fr 1fr;gap:clamp(32px,5vw,72px);margin-top:36px}.inst>div{min-width:0}.inst h3{font-size:1.3rem;margin-bottom:10px}.inst p{color:var(--soft);margin-bottom:20px}
.cmd{display:flex;align-items:stretch;background:#0d1b34;border-radius:12px;overflow:hidden}.cmd code{flex:1;min-width:0;overflow-x:auto;white-space:nowrap;padding:16px;color:#dbe8ff;font:14px/1.6 ui-monospace,"SF Mono",Menlo,monospace}
.cmd button{border:0;background:#1268e8;color:#fff;font:650 15px/1 inherit;font-family:inherit;padding:0 18px;cursor:pointer}.cmd button:hover{background:#0b52c0}
.faq{border-top:1px solid var(--line)}.faq dl{display:grid;grid-template-columns:1fr 1fr;gap:40px clamp(32px,5vw,72px);margin:40px 0 0}.faq dt{font-weight:700;font-size:1.15rem;line-height:1.3}.faq dd{margin:10px 0 0;color:var(--soft)}
.gs ul{list-style:none;margin:36px 0 0;padding:0;display:grid;grid-template-columns:repeat(3,1fr);gap:36px}.gs li a{font-weight:700;font-size:1.2rem;line-height:1.3}.gs li p{color:var(--soft);margin-top:8px}
footer{border-top:1px solid var(--line);padding:32px 0 48px;font-size:15px;color:var(--soft)}footer p:first-child{display:flex;flex-wrap:wrap;gap:8px 24px;margin-bottom:14px}
@media(max-width:760px){.row,.row.r,.inst,.faq dl,.gs ul,ol{grid-template-columns:1fr}.row.r>div:first-child{order:0}
.scene{grid-template-columns:74px 26px 1fr}.phone{border-width:4px;border-radius:14px;margin-bottom:44px}.phone:before{width:6px;height:6px;margin-left:-3px;top:5px}.wire svg{left:-37px;width:calc(100% + 38px);height:46px}.wire path{stroke-width:4}.shot{border-radius:8px 8px 0 0}.crop{overflow:hidden;margin-right:-24px}.crop .shot{width:560px;max-width:none}nav{gap:16px}ol{gap:28px}}
"""

GUIDE_CSS = """
.top{border-bottom:1px solid var(--line)}article,.end{width:min(720px,100% - 48px);margin-inline:auto}article{padding:clamp(32px,6vw,72px) 0}
article h1{font-size:clamp(2.1rem,5.4vw,3.3rem);line-height:1.06}article .lead{margin:22px 0 0}
article h2{font-size:clamp(1.4rem,2.6vw,1.75rem);margin-top:52px}article p,article ul,article ol{margin-top:16px}
article ol,article ul{display:block;list-style:decimal;padding-left:1.4em}article ul{list-style:disc}article ol li{counter-increment:none;border:0;padding:0}article li{margin-top:8px}article li::marker{color:var(--blue);font-weight:700}
article code{font:.88em ui-monospace,"SF Mono",Menlo,monospace;background:var(--wash);padding:2px 6px;border-radius:6px;overflow-wrap:anywhere}
article h3{font-size:1.2rem;margin-top:34px}
article img{margin-top:28px;border-radius:12px;box-shadow:0 0 0 1px var(--line),0 18px 50px rgba(11,63,174,.14)}
.quick{display:flex;align-items:center;gap:16px;margin-top:28px;padding:16px 18px;border-radius:14px;background:var(--wash)}article .quick p{margin:0;flex:1;font-size:16px;line-height:1.45}article .quick img{margin:0;box-shadow:none;border-radius:10px;flex:none}.quick .b{padding:10px 18px;font-size:16px}@media(max-width:560px){.quick{flex-wrap:wrap}.quick .b{width:100%;text-align:center}}
.get{background:var(--wash);border-radius:16px;padding:clamp(24px,4vw,36px)}.get h2{font-size:1.5rem}.get p{color:var(--soft);margin:10px 0 20px}.get .fine{margin:14px 0 0}
.more{padding:44px 0 72px}.more h2{font-size:1.3rem}.more ul{padding-left:1.2em}.more li{margin-top:8px}
"""

def ld(t):
    url = SITE
    data = {"@context": "https://schema.org", "@graph": [
        {"@type": "SoftwareApplication", "name": "CableToMac", "alternateName": "ConnectAndroidMac", "description": t["desc"], "url": url,
         "applicationCategory": "UtilitiesApplication", "operatingSystem": "macOS 14 or later", "softwareVersion": VERSION,
         "downloadUrl": DMG, "license": "https://opensource.org/license/mit", "inLanguage": ["en", "es"],
         "image": SITE + "social-preview.png", "screenshot": f"{SITE}img/{t['hero'][0]}.webp",
         "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"}, "sameAs": REPO},
        {"@type": "FAQPage", "mainEntity": [
            {"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}} for q, a in t["faq"]]}]}
    return json.dumps(data, ensure_ascii=False).replace("</", "<\\/")

def head(title, desc, url, kind, data, css):
    e = html.escape
    return f'''<!doctype html>
<!-- Written by scripts/make-site.py: change it there. -->
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{e(title)}</title>
<meta name="description" content="{e(desc)}">
<link rel="canonical" href="{url}">
<link rel="icon" type="image/png" href="icon.png">
<link rel="apple-touch-icon" href="icon.png">
<meta name="google-site-verification" content="EPVV0cG1KQ3rdEsSHiOQ6k_yOZffcEI9FlU0cRyhNdQ">
<meta name="theme-color" content="#eaf3ff" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#101d36" media="(prefers-color-scheme: dark)">
<meta property="og:type" content="{kind}">
<meta property="og:site_name" content="CableToMac">
<meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(desc)}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE}social-preview.png">
<meta property="og:image:width" content="1280">
<meta property="og:image:height" content="640">
<meta name="twitter:card" content="summary_large_image">
<script type="application/ld+json">{data}</script>
<style>{css}</style>
</head>
'''

def page(t):
    e, url = html.escape, SITE
    img = lambda i, c="", lazy=True: f'<img{c} src="img/{i[0]}.webp" width="1600" height="1077" alt="{e(i[1])}"' + (' loading="lazy">' if lazy else ' fetchpriority="high">')
    rows = [f'<div class="row{" r" if n % 2 else ""}"><div><h2>{e(h)}</h2><p>{e(p)}</p></div><div>{img(i)}</div></div>' for n, (h, p, i) in enumerate(t["rows"])]
    fh, fp, loc, mac, trash = t["finder"]
    disk = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M3 14 6 6h12l3 8v4H3zM3 14h18M17 16.2h.6"/></svg>'
    finder = f'''<div class="row r"><div><h2>{e(fh)}</h2><p>{e(fp)}</p></div><div class="side"><ul>
<li class="h">{loc}</li><li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 5h14v11H5zM2 19h20"/></svg>{mac}</li>
<li class="on">{disk}Pixel 9<svg class="ej" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 5 4 14h16zM4 19h16"/></svg></li>
<li><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 7h14M9 7V4h6v3M7 7l1 13h8l1-13"/></svg>{trash}</li></ul></div></div>'''
    rows.insert(1, finder)
    # Text on the left, right, left, right.
    rows = [r.replace('class="row r"', 'class="row"') if n % 2 == 0 else r.replace('class="row"', 'class="row r"') for n, r in enumerate(rows)]
    nl = "\n"
    return head(t["title"], t["desc"], url, "website", ld(t), CSS) + f'''<body>
<div class="top"><div class="w">
<nav><a class="n" href="./"><img src="icon.png" width="34" height="34" alt="">CableToMac</a><a href="{REPO}">GitHub</a><a href="#install">Install</a></nav>
<header class="hero"><h1>{e(t["h1"])}</h1><p class="lead">{e(t["lead"])}</p>
<div class="acts"><a class="b f" href="{DMG}">{e(t["download"])}</a><a class="b o" href="{REPO}">{e(t["source"])}</a></div><p class="fine">{e(t["fine"])}</p></header>
<div class="scene"><div class="phone" aria-hidden="true"><svg viewBox="0 0 100 100"><circle cx="50" cy="50" r="50" fill="#fff"/><path d="M28 52 44 67 73 35" fill="none" stroke="#1268e8" stroke-width="11" stroke-linecap="round" stroke-linejoin="round"/></svg></div>
<div class="wire" aria-hidden="true"><svg viewBox="0 0 200 100" preserveAspectRatio="none"><path d="M0 0C0 90 90 95 120 60S160 30 200 30"/></svg></div>
<div class="crop">{img(t["hero"], ' class="shot"', False)}</div></div>
</div></div>
<main>
<section class="why"><div class="w"><h2>{e(t["why"])}</h2><p>{e(t["why2"])}</p></div></section>
<section class="rows"><div class="w">
{nl.join(rows)}
</div></section>
<section class="blue"><div class="w"><h2>{e(t["how"])}</h2><ol>{"".join(f"<li><h3>{e(h)}</h3><p>{e(p)}</p></li>" for h, p in t["steps"])}</ol></div></section>
<section class="gs"><div class="w"><h2>Guides</h2><ul>{"".join(f'<li><a href="{g["slug"]}.html">{e(g["link"])}</a><p>{e(g["about"])}</p></li>' for g in GUIDES)}</ul></div></section>
<section id="install" class="blue"><div class="w"><h2>{t["install"]}</h2><div class="inst">
<div><h3>{t["line"]}</h3><p>{e(t["line_p"])}</p><div class="cmd"><code tabindex="0">{LINE}</code><button type="button" data-done="{t["copied"]}">{t["copy"]}</button></div></div>
<div><h3>{t["hand"]}</h3><p>{t["hand_p"]}</p><a class="b f" href="{DMG}">{e(t["download"])}</a></div></div></div></section>
<section class="faq"><div class="w"><h2>{t["faq_h"]}</h2><dl>{"".join(f"<div><dt>{e(q)}</dt><dd>{e(a)}</dd></div>" for q, a in t["faq"])}</dl></div></section>
</main>
<footer><div class="w"><p><a href="{REPO}">GitHub</a><a href="{REPO}/issues">{t["issues"]}</a><a href="{REPO}/blob/main/LICENSE">{t["license"]}</a></p><p>{e(t["foot"])}</p></div></footer>
<script>
document.querySelector(".cmd button").onclick = async e => {{
  const b = e.currentTarget, code = document.querySelector(".cmd code"), was = b.textContent;
  try {{ await navigator.clipboard.writeText(code.textContent); b.textContent = b.dataset.done; setTimeout(() => b.textContent = was, 1600); }}
  catch {{ getSelection().selectAllChildren(code); }}
}};
</script>
</body>
</html>
'''

def guide(g):
    e, url = html.escape, f"{SITE}{g['slug']}.html"
    data = json.dumps({"@context": "https://schema.org", "@graph": [
        {"@type": "TechArticle", "headline": g["h1"], "description": g["desc"], "url": url, "mainEntityOfPage": url, "inLanguage": "en",
         "datePublished": g["date"], "dateModified": g.get("changed", g["date"]), "image": SITE + "social-preview.png",
         "author": {"@type": "Organization", "name": "CableToMac", "url": SITE}, "publisher": {"@type": "Organization", "name": "CableToMac", "url": SITE}},
        {"@type": "BreadcrumbList", "itemListElement": [
            {"@type": "ListItem", "position": 1, "name": "CableToMac", "item": SITE},
            {"@type": "ListItem", "position": 2, "name": g["link"], "item": url}]}]}, ensure_ascii=False).replace("</", "<\\/")
    body = re.sub(r"\{shot:([^|]+)\|([^}]+)\}", lambda m: f'<img src="img/{m[1]}.webp" width="1600" height="1077" alt="{e(m[2])}" loading="lazy">', g["body"].strip())
    # The box under the introduction: what the app does, and where to get it.
    box = f'<div class="quick"><img src="icon.png" width="48" height="48" alt=""><p><b>CableToMac</b> shows your Android phone\'s photos and files on your Mac, with just the cable. Free and open source.</p><a class="b f" href="{DMG}">{T["download"]}</a></div>'
    body = body.replace("</p>", "</p>\n" + box, 1)
    others = "".join(f'<li><a href="{o["slug"]}.html">{e(o["link"])}</a></li>' for o in GUIDES if o is not g)
    return head(g["title"], g["desc"], url, "article", data, CSS + GUIDE_CSS) + f'''<body>
<div class="top"><div class="w"><nav><a class="n" href="./"><img src="icon.png" width="34" height="34" alt="">CableToMac</a><a href="{REPO}">GitHub</a><a href="./#install">Install</a></nav></div></div>
<main><article><h1>{e(g["h1"])}</h1>
{body}
</article>
<div class="end"><aside class="get"><h2>Connect your Android phone to your Mac</h2><p>CableToMac shows your photos and files as soon as you plug in the phone.</p>
<div class="acts"><a class="b f" href="{DMG}">{T["download"]}</a><a class="b o" href="./">See how it works</a></div><p class="fine">{e(T["fine"])}</p></aside>
<div class="more"><h2>More guides</h2><ul>{others}</ul></div></div></main>
<footer><div class="w"><p><a href="{REPO}">GitHub</a><a href="{REPO}/issues">{T["issues"]}</a><a href="{REPO}/blob/main/LICENSE">{T["license"]}</a></p><p>{e(T["foot"])}</p></div></footer>
</body>
</html>
'''

docs = ROOT / "docs"
(docs / "index.html").write_text(page(T))
for g in GUIDES:
    (docs / f"{g['slug']}.html").write_text(guide(g))
urls = "".join(f"<url><loc>{SITE}{p}</loc></url>" for p in [""] + [g["slug"] + ".html" for g in GUIDES])
(docs / "sitemap.xml").write_text(f'<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">{urls}</urlset>\n')
