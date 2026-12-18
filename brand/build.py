"""Builds everything that comes from brand/brand.json. Run it after any change there:

    python3 brand/build.py

It checks the contrast ratios, then writes brand/tokens.css, the logo SVGs, the app screens in brand/samples/
(drawn by the landing page's own phone.js, so they match the live site) and brand/spectrum-brand-guidelines.pdf.
Needs Google Chrome and nothing else: the fonts come from apps/mobile/assets/fonts.
Set CHROME if Chrome isn't in the usual macOS place.
"""
import html, json, math, os, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
LANDING = os.path.join(ROOT, "workers/api/landing/spectrum")
FONTS = os.path.join(ROOT, "apps/mobile/assets/fonts")
CHROME = os.environ.get("CHROME", "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
b = json.load(open(os.path.join(HERE, "brand.json")))
PAL = b["colour"]["palette"]
HEX = {c["name"]: c["hex"] for c in PAL}
K, S, R, W, M, BL, BR, RED = (HEX[n] for n in ("Black", "Surface", "Raised", "Bone", "Muted", "Blue", "Brass", "Red"))
RULE = "rgba(143,176,214,.30)"
MONO = "'IBM Plex Mono'"
q = lambda f: f"'{f}'"
e = html.escape


# --- contrast -------------------------------------------------------------
def luminance(h):
    v = [int(h[i : i + 2], 16) / 255 for i in (1, 3, 5)]
    v = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in v]
    return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]


def ratio(x, y):
    hi, lo = sorted((luminance(x), luminance(y)), reverse=True)
    return math.floor((hi + 0.05) / (lo + 0.05) * 10) / 10


for p in b["colour"]["contrast"]:
    real = ratio(HEX[p["text"]], HEX[p["on"]])
    if real != p["ratio"]:
        sys.exit(f"brand.json says {p['text']} on {p['on']} is {p['ratio']}, but it's {real}")
if sum(b["colour"]["proportions"][g] for g in ("base", "anchor", "accent")) != 100:
    sys.exit("The colour proportions don't add up to 100")


# --- tokens.css -----------------------------------------------------------
def tokens():
    o = ["/* Made by brand/build.py from brand/brand.json. Change that, not this. */", ":root {"]
    o += [f"  --{c['token']}: {c['hex'].lower()};" for c in PAL]
    o += [f"  --{c['token']}: {c['value']};" for c in b["colour"]["lines"]]
    o += ["", '  --font-headline: "Newsreader", Georgia, serif;', '  --font-mono: "IBM Plex Mono", ui-monospace, Menlo, monospace;', ""]
    for s in b["typography"]["scale"]:
        fam = "headline" if s["family"] == "Newsreader" else "mono"
        n = s["name"].lower()
        o += [f"  --text-{n}: {s['weight']} {s['size'] / 16:g}rem/{s['lineHeight']} var(--font-{fam});", f"  --tracking-{n}: {s['tracking']};"]
    o += [""] + [f"  --space-{i}: {v}px;" for i, v in enumerate(b["layout"]["spacing"], 1)]
    o += [""] + [f"  --radius-{k}: {v};" for k, v in b["layout"]["radii"].items()] + ["}", ""]
    open(os.path.join(HERE, "tokens.css"), "w").write("\n".join(o))


# --- logo -----------------------------------------------------------------
def mark(size=32):
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32" width="{size}" height="{size}">'
            f'<circle cx="16" cy="16" r="12" fill="none" stroke="{W}" stroke-opacity=".25" stroke-width="4"/>'
            f'<path d="M16 4a12 12 0 0 1 12 12" fill="none" stroke="{BR}" stroke-width="4" stroke-linecap="round"/></svg>')


def wordmark():
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 236 40" width="236" height="40">'
            f'<rect width="236" height="40" fill="{K}"/><g transform="translate(8 8) scale(.75)">'
            f'<circle cx="16" cy="16" r="12" fill="none" stroke="{W}" stroke-opacity=".25" stroke-width="4"/>'
            f'<path d="M16 4a12 12 0 0 1 12 12" fill="none" stroke="{BR}" stroke-width="4" stroke-linecap="round"/></g>'
            f'<text x="44" y="26.5" fill="{BR}" font-family="IBM Plex Mono, ui-monospace, Menlo, monospace" font-weight="500" '
            f'font-size="16" letter-spacing="2.24">SPECTRUM</text></svg>')


def logos():
    os.makedirs(os.path.join(HERE, "logo"), exist_ok=True)
    open(os.path.join(HERE, "logo/spectrum-mark.svg"), "w").write(mark() + "\n")
    open(os.path.join(HERE, "logo/spectrum-wordmark.svg"), "w").write(wordmark() + "\n")


# --- shared page bits -------------------------------------------------------
FACES = f"""@font-face{{font-family:"Newsreader";font-weight:500;src:url("file://{FONTS}/Newsreader-Medium.ttf")}}
@font-face{{font-family:"IBM Plex Mono";font-weight:500;src:url("file://{FONTS}/IBMPlexMono-Medium.ttf")}}"""


def chrome(markup, *args, head=""):
    doc = f'<!doctype html><meta charset="utf-8"><base href="file://{HERE}/"><title>Spectrum brand guidelines</title><style>{FACES}</style>{head}{markup}'
    with tempfile.NamedTemporaryFile("w", suffix=".html", delete=False) as f:
        f.write(doc)
    try:
        subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--allow-file-access-from-files",
                        "--virtual-time-budget=9000", *args, "file://" + f.name], check=True, capture_output=True)
    finally:
        os.unlink(f.name)


# --- sample screens, drawn by the landing page's phone.js ---------------------
PHONE_HEAD = f'<link rel="stylesheet" href="file://{LANDING}/phone.css"><script src="file://{LANDING}/phone.js"></script>'
SCREENS = ["brief", "file", "mission", "nudge", "call", "live", "report"]


def phone(i, zoom=1):
    return (f'<div class="phone" data-i="{i}" style="zoom:{zoom}"></div>')


DRAW = '<script>document.querySelectorAll(".phone[data-i]").forEach(p=>{Spectrum.render(p,+p.dataset.i);p.querySelectorAll(".body").forEach(b=>b.style.animation="none")})</script>'


def samples():
    os.makedirs(os.path.join(HERE, "samples"), exist_ok=True)
    for i, name in enumerate(SCREENS):
        chrome(f'<body style="margin:0;background:{K}"><div style="zoom:3;padding:10px">{phone(i)}</div>{DRAW}</body>',
               "--window-size=960,1920", f"--screenshot={HERE}/samples/{i + 1}-{name}.png", head=PHONE_HEAD)


# --- the bezel, drawn like lib/ui/bezel.dart ----------------------------------
def bezel(size=300, fraction=0.62, closed=False, child=""):
    c, outer = size / 2, size / 2
    ring, stroke = outer * 0.79, max(2.5, size / 90)
    o = ""
    for i in range(60):
        a, big = math.radians(i * 6 - 90), i % 5 == 0
        f, t = outer * (0.88 if big else 0.92), outer * 0.97
        o += f'<line x1="{c + math.cos(a) * f:.1f}" y1="{c + math.sin(a) * f:.1f}" x2="{c + math.cos(a) * t:.1f}" y2="{c + math.sin(a) * t:.1f}" stroke="{BL}" stroke-opacity="{0.7 if big else 0.35}" stroke-width="{1.6 if big else 1}"/>'
    m = outer * 0.06
    o += f'<path d="M{c - m:.1f} {c - outer - m * .6:.1f}L{c + m:.1f} {c - outer - m * .6:.1f}L{c:.1f} {c - outer + m:.1f}z" fill="{BR}"/>'
    o += f'<circle cx="{c}" cy="{c}" r="{ring:.1f}" fill="none" stroke="{BL}" stroke-opacity=".18" stroke-width="{stroke:.1f}"/>'
    if closed:
        o += f'<circle cx="{c}" cy="{c}" r="{ring:.1f}" fill="none" stroke="{BR}" stroke-width="{stroke:.1f}"/>'
    else:
        a = math.radians(-90 - fraction * 360)
        large = 1 if fraction > 0.5 else 0
        o += f'<path d="M{c + ring * math.cos(a):.1f} {c + ring * math.sin(a):.1f}A{ring:.1f} {ring:.1f} 0 {large} 1 {c:.1f} {c - ring:.1f}" fill="none" stroke="{BR}" stroke-width="{stroke:.1f}" stroke-linecap="round"/>'
    return f'<div style="position:relative;width:{size}px;height:{size}px;flex:none"><svg width="{size}" height="{size}" style="overflow:visible">{o}</svg><div style="position:absolute;inset:0;display:grid;place-items:center;text-align:center">{child}</div></div>'


# --- the PDF ----------------------------------------------------------------
PAGE = f"""*{{box-sizing:border-box;margin:0}}html{{-webkit-print-color-adjust:exact}}
body{{font:500 19px/1.5 "IBM Plex Mono",monospace;color:{W};background:{K}}}
@page{{size:1600px 900px;margin:0}}.page{{width:1600px;height:900px;position:relative;overflow:hidden;break-after:page;padding:72px 80px;background:{K}}}.page:last-child{{break-after:auto}}
.kicker{{font:500 13px/1 "IBM Plex Mono";letter-spacing:.14em;text-transform:uppercase;color:{BL};padding-bottom:14px;border-bottom:1px solid {RULE};margin-bottom:28px;display:flex;justify-content:space-between}}
h1{{font:500 72px/1.02 Newsreader;letter-spacing:-.02em;margin-bottom:34px}}h2{{font:500 13px/1.3 "IBM Plex Mono";letter-spacing:.12em;text-transform:uppercase;color:{BL};margin-bottom:12px}}
p.lead{{font-size:23px;line-height:1.5}}ul,ol{{padding-left:24px}}li{{margin-bottom:10px}}.row{{display:flex;gap:56px}}.col{{flex:1;min-width:0}}
.sm{{font-size:15.5px;line-height:1.5}}.sm li{{margin-bottom:8px}}.muted{{color:{M}}}.brass{{color:{BR}}}code{{font:500 14px "IBM Plex Mono";color:{BL}}}
.btn{{display:inline-flex;align-items:center;justify-content:center;height:50px;padding:0 26px;border-radius:999px;font:500 14px/1 "IBM Plex Mono";letter-spacing:.08em;text-transform:uppercase;white-space:nowrap}}"""
N = [0]


def ul(items, tag="ul", cls=""):
    return f'<{tag} class="{cls}">' + "".join(f"<li>{e(i)}</li>" for i in items) + f"</{tag}>"


def page(kicker, title, body):
    N[0] += 1
    return f'<section class="page"><div class="kicker"><span>{e(kicker)}</span><span>Spectrum · {N[0]:02d}</span></div><h1>{title}</h1>{body}</section>'


def grid_bg():
    g, g2 = "rgba(132,170,214,.06)", "rgba(132,170,214,.14)"
    return f"background-image:linear-gradient({g} 1px,transparent 1px),linear-gradient(90deg,{g} 1px,transparent 1px),linear-gradient({g2} 1px,transparent 1px),linear-gradient(90deg,{g2} 1px,transparent 1px);background-size:24px 24px,24px 24px,120px 120px,120px 120px"


def pages():
    I, C, V, T = b["idea"], b["colour"], b["voice"], b["typography"]
    N[0] = 1
    out = [f"""<section class="page" style="{grid_bg()}"><div style="display:flex;align-items:center;gap:14px;font:500 18px/1 'IBM Plex Mono';letter-spacing:.14em;color:{BR}">{mark(26)}SPECTRUM</div>
<div style="position:absolute;left:80px;top:250px;width:860px"><div style="font:500 92px/1.02 Newsreader;letter-spacing:-.02em">That thing you keep forgetting to do?<br><span class="brass">It's your mission now.</span></div>
<p class="lead muted" style="margin-top:34px">{e(I['subline'])}</p></div>
<div style="position:absolute;right:120px;top:110px">{phone(2, 1.1)}</div>
<p class="sm muted" style="position:absolute;left:80px;bottom:72px">Brand guidelines {b['version']}, direction: {e(b['name']['direction'])}<br>Day 21 of 40 for 40 · build40for40.com/spectrum</p></section>"""]
    out.append(page("Case file 001", "The idea", f"""<div class="row"><div class="col" style="flex:1.1"><h2>{e(I['metaphor'])}</h2><p class="lead">{e(I['summary'])}</p>
<h2 style="margin-top:34px">How it should feel</h2><p>{e(b['frame']['feeling'])}</p><h2 style="margin-top:34px">Who it's for</h2><p class="sm">{e(b['frame']['who'])}</p></div>
<div class="col"><h2>What we stick to</h2><div class="sm">{ul(b['principles']['items'], 'ol')}</div><h2 style="margin-top:28px">What it never is</h2><div class="sm">{ul(I['never'])}</div></div></div>"""))
    out.append(page("Case file 002", "The logo", f"""<p class="lead" style="width:1150px;margin:-10px 0 34px">{e(b['logo']['summary'])}</p><div class="row">
<div style="flex:1.3;display:grid;grid-template-columns:1fr 1fr;gap:20px"><div style="background:{K};border:1px solid {RULE};height:300px;display:grid;place-items:center">
<div style="display:flex;align-items:center;gap:22px;font:500 44px/1 'IBM Plex Mono';letter-spacing:.14em;color:{BR}">{mark(56)}SPECTRUM</div></div>
<div style="background:{S};height:300px;display:grid;place-items:center">{mark(150)}</div>
<code>logo/spectrum-wordmark.svg</code><code>logo/spectrum-mark.svg</code></div>
<div class="col sm"><h2>The rules</h2>{ul(b['logo']['rules'])}</div></div>"""))
    sw = ""
    for c in PAL:
        fg = K if c["name"] in ("Bone", "Muted", "Blue", "Brass") else W
        sw += f'<div style="background:{c["hex"]};color:{fg};padding:18px;height:290px;display:flex;flex-direction:column;border:{"1px solid " + RULE if c["name"] in ("Black", "Surface") else "0"}"><div style="font:500 30px/1.05 Newsreader">{c["name"]}</div><div style="font:500 15px {MONO};margin-top:8px">{c["hex"]}</div><div style="font:500 13.5px/1.4 {MONO};margin-top:auto">{e(c["use"])}</div></div>'
    P = C["proportions"]
    bar = f'<div style="display:flex;height:56px;margin:26px 0 12px;font:500 14px/56px {MONO};letter-spacing:.08em;text-transform:uppercase;border:1px solid {RULE}">' + "".join(f'<div style="width:{w}%;background:{bg};color:{fg};padding-left:16px;white-space:nowrap;overflow:hidden">{s}</div>' for w, bg, fg, s in ((P["base"] * .7, K, W, f"Black and surface {P['base']}%"), (P["base"] * .3, S, W, ""), (P["anchor"] / 2, W, K, f"{P['anchor']}%"), (P["anchor"] / 2, BL, K, ""), (P["accent"], BR, K, f"{P['accent']}%"))) + "</div>"
    out.append(page("Case file 003", "Colour", f"""<div style="display:grid;grid-template-columns:repeat(8,1fr);gap:10px">{sw}</div>{bar}<p class="sm muted">{e(P['note'])}</p>
<div class="row" style="margin-top:22px"><div class="col sm"><h2>Do</h2>{ul(C['rules'])}</div><div class="col sm"><h2>Never</h2><ul style="columns:2">{"".join(f"<li>{e(n)}</li>" for n in C['never'])}</ul></div></div>"""))

    def pair(p):
        on = HEX[p["on"]]
        return f'<div style="background:{on};color:{HEX[p["text"]]};padding:20px;height:190px;border:{"1px solid " + RULE if p["on"] in ("Black", "Surface") else "0"}"><div style="font:500 46px/1 Newsreader">{p["ratio"]}</div><div style="font:500 16px/1.3 {MONO};margin-top:14px">{p["text"]} on {p["on"]}</div><div style="font:500 14px/1.35 {MONO};margin-top:4px;opacity:.85">{e(p["use"])}</div></div>'
    lines = "".join(f'<div style="display:flex;gap:20px;align-items:center;margin-bottom:14px"><div style="width:120px;height:2px;background:{l["value"].replace("0.06", "0.5").replace("0.14", "0.8")}"></div><div class="sm"><b>{l["name"]}</b> <code>{l["value"]}</code><br><span class="muted">{e(l["use"])}</span></div></div>' for l in C["lines"])
    out.append(page("Case file 004", "Which colours go together", f"""<div style="display:grid;grid-template-columns:repeat(5,1fr);gap:12px">{"".join(pair(p) for p in C["contrast"])}
<div style="padding:4px 0 0 8px"><h2>Lines</h2>{lines}</div></div><p class="sm muted" style="margin-top:22px">4.5 or more is good for any text. Red on black is 3.6, so it's only ever the big stamp.</p>"""))
    rows = "".join(f'<div style="display:flex;align-items:baseline;gap:24px;border-top:1px solid {RULE};padding:12px 0"><div class="sm muted" style="width:230px;flex:none"><span style="color:{W}">{s["name"]}</span><br>{s["size"]}px, {s["family"]} {s["weight"]}</div><div style="font:{s["weight"]} {s["size"]}px/{s["lineHeight"]} {q(s["family"])};letter-spacing:{s["tracking"]};white-space:nowrap;color:{BL if s["name"] == "Label" else W}">{e(s["sample"])}</div></div>' for s in T["scale"])
    faces = "".join(f'<div style="margin-bottom:24px"><div style="font:500 60px/1.1 {q(f["family"])}">{f["family"]}</div><p class="sm muted">{e(f["use"])}</p></div>' for f in T["faces"])
    out.append(page("Case file 005", "Type", f"""<div class="row"><div class="col" style="flex:.85">{faces}<div class="sm">{ul(T['rules'])}</div></div><div class="col" style="flex:1.15">{rows}</div></div>"""))
    names = [s for s in SCREENS]
    show = "".join(f'<div style="display:grid;gap:12px;justify-items:center">{phone(i, .62)}<code>samples/{i + 1}-{n}.png</code></div>' for i, n in enumerate(names))
    out.append(page("Case file 006", "The app", f"""<p class="sm muted" style="margin:-16px 0 26px;width:1200px">{e(b['imagery']['summary'])} These are drawn by the landing page's own phone.js, so they always match the live site.</p><div style="display:flex;justify-content:space-between">{show}</div>
<div class="row sm" style="margin-top:26px"><div class="col">{ul(b['imagery']['rules'][:2])}</div><div class="col">{ul(b['imagery']['rules'][2:])}</div></div>"""))
    comp = {i["name"]: i["spec"] for i in b["components"]["items"]}
    clock = f'<div><div style="font:500 13px {MONO};letter-spacing:.12em;color:{BR}">SILENT KIBBLE</div><div style="font:500 40px/1.1 {MONO};letter-spacing:-1px;margin-top:6px">7h 26m</div><div style="font:500 13px {MONO};color:{BL};margin-top:4px">START BY 21:00</div></div>'
    btns = f'<div style="display:flex;flex-wrap:wrap;gap:14px;margin:26px 0 24px"><span class="btn" style="background:{W};color:{K}">Start mission</span><span class="btn" style="border:1px solid rgba(241,238,231,.16)">Stand down</span><span class="btn" style="color:{BR};padding:0 8px">Try the demo</span><span style="display:inline-block;transform:rotate(-8deg);border:2px solid rgba(180,72,60,.55);color:rgba(180,72,60,.85);font:500 13px {MONO};letter-spacing:.3em;padding:6px 12px;border-radius:3px;align-self:center">MISSION COMPLETED</span></div>'
    parts = "".join(f'<p class="sm" style="margin-bottom:10px"><span class="brass">{e(n)}.</span> {e(comp[n])}</p>' for n in comp)
    out.append(page("Case file 007", "The parts", f"""<div class="row"><div style="display:flex;flex-direction:column;align-items:center;gap:24px">{bezel(300, 0.62, child=clock)}
<div style="display:flex;gap:24px;align-items:center">{bezel(120, closed=True, child=f'<div style="font:500 44px Newsreader;color:{W}">M</div>')}<p class="sm muted" style="width:160px">Closed in brass: a call, or a finished mission.</p></div></div>
<div class="col">{btns}{parts}</div></div>"""))
    swap = "".join(f'<tr><td style="padding:10px 28px 10px 0;text-decoration:line-through;color:{M}">{e(x)}</td><td style="padding:10px 0">{e(y)}</td></tr>' for x, y in V["insteadOf"])
    out.append(page("Case file 008", "How Mum talks", f"""<div class="row"><div class="col sm">{ul(V['rules'])}<h2 style="margin-top:26px">Say this instead</h2><table style="border-collapse:collapse;font-size:17px">{swap}</table></div>
<div class="col">{"".join(f'<p style="font:500 22px/1.45 {MONO};margin-bottom:26px;padding-left:20px;border-left:2px solid {BR if i == 0 else RULE}">{e(s)}</p>' for i, s in enumerate(V['samples']))}
<h2 style="margin-top:10px">Buttons</h2><p class="sm">{" · ".join(e(x) for x in V['buttons'])}</p></div></div>"""))
    L = b["layout"]
    files = "".join(f"<li><span class='brass'>{f}</span>: {w}</li>" for f, w in (("brand.json", "every rule here, for people and coding agents. Change this one"), ("tokens.css", "colours, type, spacing and radii for the web"), ("logo/", "the ring mark and the wordmark, as SVG"), ("samples/", "the seven app screens at full size"), ("build.py", "rebuilds this PDF, the tokens, the logo and the samples")))
    out.append(page("Case file 009", "Layout, movement and files", f"""<div class="row"><div class="col sm"><h2>Layout</h2>{ul(L['rules'])}<p class="muted">Spacing {", ".join(map(str, L['spacing']))}px. Radii: {", ".join(f"{k} {v}" for k, v in L['radii'].items())}.</p>
<h2 style="margin-top:24px">How it moves</h2>{ul(b['motion']['rules'])}</div><div class="col sm"><h2>What's in the brand folder</h2><ul>{files}</ul><h2 style="margin-top:24px">Still to decide</h2>{ul(b['openQuestions']['items'])}</div></div>"""))
    return "".join(out)


if __name__ == "__main__":
    tokens()
    logos()
    samples()
    chrome(f"<style>{PAGE}</style>{pages()}{DRAW}", "--no-pdf-header-footer", f"--print-to-pdf={HERE}/spectrum-brand-guidelines.pdf", head=PHONE_HEAD)
    print("Built tokens.css, logo/, samples/ and spectrum-brand-guidelines.pdf")
