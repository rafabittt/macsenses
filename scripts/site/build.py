#!/usr/bin/env python3
"""Builds the MacSenses website into docs/ (served by GitHub Pages from main /docs).

    python3 scripts/site/build.py

Writes docs/index.html (English), docs/pt/index.html (Brazilian Portuguese),
docs/assets/site.css, sitemap.xml and robots.txt. docs/assets/site.js reads the
latest release from the GitHub API. The version comes from version.env; the DMG
size from dist/<version>/MacSenses.dmg when it exists. No dependencies.
"""
import hashlib
import html
import json
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "docs")
SITE = "https://rafabittt.github.io/macsenses/"
REPO = "https://github.com/rafabittt/macsenses"
DEV = "https://github.com/rafabittt"
DOWNLOAD = REPO + "/releases/latest/download/MacSenses.dmg"
ALL_APPS = "https://rafabittt.github.io/"
LASTMOD = "2026-12-22"  # update when the page text changes
ALTS = (f'<xhtml:link rel="alternate" hreflang="en" href="{SITE}"/>'
        f'<xhtml:link rel="alternate" hreflang="pt-BR" href="{SITE}pt/"/>'
        f'<xhtml:link rel="alternate" hreflang="x-default" href="{SITE}"/>')

VERSION = re.search(r'^VERSION=(\S+)', open(os.path.join(ROOT, "version.env")).read(), re.M).group(1)
_dmg = os.path.join(ROOT, "dist", VERSION, "MacSenses.dmg")
SIZE_MB = os.path.getsize(_dmg) / 1e6 if os.path.exists(_dmg) else 2.2  # fallback: MacSenses.dmg of the latest release


def size_text(lang):
    if SIZE_MB is None:
        return ""
    n = f"{SIZE_MB:.1f}"
    return (n.replace(".", ",") if lang == "pt-BR" else n) + " MB"


EN = dict(
    lang="en", path="", other="pt/", other_label="Português", other_hreflang="pt-BR", og_locale="en_US", og_image="og.jpg",
    title="MacSenses: tap your MacBook to run shortcuts, free Mac app",
    desc="Free, open-source menu bar app for Apple Silicon MacBooks: tap the body or the screen, or slide along a trackpad edge, to run shortcuts.",
    shot_alt="MacSenses window: taps to the left and right of the trackpad, each mapped to a shortcut, with a live vibration trace",
    eyebrow="Free and open source · Apple Silicon MacBooks · macOS 14 or later",
    h1="Your MacBook can <em>feel</em> your taps.",
    lead="MacSenses reads the motion sensor, lid angle and trackpad already inside your MacBook. A light tap on the body, a touch on the screen or a slide along a trackpad edge runs the shortcut you chose.",
    cta="Download for Mac", cta2="View on GitHub",
    meta="Version <span data-version>{v}</span>{size} · Apple Silicon only · Signed and notarized",
    lang_note="The app's interface is in Brazilian Portuguese for now.",
    what_h="What it does",
    what=[("Taps on the body", "Tap lightly to the left or right of the trackpad: tap, tap tap or tap tap tap. That's six shortcuts without touching the keyboard."),
          ("Taps on the screen", "Split the screen into 4, 6 or 9 zones and give each one an action. MacSenses warns you if the lid angle changed since calibration."),
          ("Trackpad edges", "Slide one finger along an edge for brightness, volume, keyboard light, music tracks, Spaces, zoom or tabs."),
          ("Your shortcuts", "Each gesture can press a keyboard shortcut, a media key or open an app."),
          ("Learns your taps", "A short calibration teaches it how your taps feel, on a desk and on your lap. Taps that are too light or unclear are ignored."),
          ("See the sensors", "The Sensors tab shows each sensor the app reads and its live reading.")],
    gallery=[("shot-edges", "Trackpad edges tab: brightness on the left edge, volume on the right, music tracks on the bottom"),
             ("shot-sensors", "Sensors tab: a MacBook seen from above with the motion sensor, lid hinge and trackpad marked, plus live readings")],
    perm_h="Permissions, and why",
    perm=[("Accessibility (required)", "To send the shortcut you picked and to hold the cursor still while you slide along a trackpad edge."),
          ("Input Monitoring (optional)", "Only to know when you type or click, so those aren't read as taps. MacSenses never records which key you pressed.")],
    perm_note="The motion sensor and the trackpad don't need a permission. You can change both permissions later in System Settings › Privacy & Security.",
    install_h="Install",
    install=["Download MacSenses.dmg and open it.", "Drag MacSenses to the Applications folder.", "Open MacSenses from the menu bar, allow Accessibility and calibrate your taps."],
    install_note="MacSenses is signed with a Developer ID and notarized, so macOS opens it normally.",
    faq_h="Questions",
    faq=[("Which Macs does it work on?", "MacBooks with Apple Silicon (M1 or newer) on macOS 14 Sonoma or later. Intel Macs and desktop Macs don't have the motion sensor, so taps won't work there."),
         ("Is it really free?", "Yes. No trial, no subscription, no account. The code is on GitHub under the MIT License."),
         ("Does it send anything anywhere?", "No. Everything is read and stays on your Mac, with no analytics. The only connection is the update check, which reads the list of versions from GitHub."),
         ("Why isn't it on the Mac App Store?", "macOS has no public API for the motion sensor, the lid angle or raw trackpad fingers, so MacSenses reads them through internal macOS frameworks. That isn't allowed on the App Store, and a macOS update could change them. If a sensor stops answering, the app keeps working and shows that it has no reading."),
         ("How accurate are the taps?", "Taps on a desk were tested on one MacBook. Taps on the lap, taps on the screen and edge slides haven't been measured with real fingers yet. After calibration the app shows its own estimate for your taps."),
         ("How do updates work?", "MacSenses checks for updates by itself and you can also choose Procurar atualizações… (Check for Updates) in its menu. Updates are the same signed and notarized releases published on GitHub."),
         ("How do I run shortcuts by tapping my MacBook?", "Install MacSenses, allow Accessibility and do the short calibration. Then pick a shortcut, media key or app for each tap: tap, tap tap or tap tap tap, to the left or right of the trackpad."),
         ("Is the app in English?", "Not yet. The interface is in Brazilian Portuguese for now. This site and the README are in English."),
         ("How do I remove it?", "Quit MacSenses from its menu bar icon, then move it from Applications to the Trash.")],
    open_h="Free and open source (MIT)",
    open_p="Read the code, report a problem or suggest an idea on GitHub. If MacSenses is useful to you, a star on GitHub helps more people find it.",
    open_cta="Star on GitHub",
    made='Made by <a href="' + DEV + '">Rafael Bittencourt</a>',
    links=[("More free apps", ALL_APPS), ("GitHub", REPO), ("Releases", REPO + "/releases"), ("Issues", REPO + "/issues"), ("License", REPO + "/blob/main/LICENSE")],
    skip="Skip to content",
)

PT = dict(
    lang="pt-BR", path="pt/", other="", other_label="English", other_hreflang="en", og_locale="pt_BR", og_image="og-pt.jpg",
    title="MacSenses: atalhos com batidinhas no MacBook, app grátis",
    desc="App grátis e open source para MacBooks com Apple Silicon: bata no corpo, toque na tela ou deslize na borda do trackpad para disparar atalhos.",
    shot_alt="Janela do MacSenses: batidas à esquerda e à direita do trackpad, cada uma ligada a um atalho, com o traço de vibração ao vivo",
    eyebrow="Grátis e open source · MacBooks com Apple Silicon · macOS 14 ou superior",
    h1="Seu MacBook <em>sente</em> suas batidinhas.",
    lead="O MacSenses lê o sensor de movimento, o ângulo da tampa e o trackpad que já existem no seu MacBook. Uma batidinha no corpo, um toque na tela ou um deslize na borda do trackpad dispara o atalho que você escolheu.",
    cta="Baixar para Mac", cta2="Ver no GitHub",
    meta="Versão <span data-version>{v}</span>{size} · Só Apple Silicon · Assinado e notarizado",
    lang_note="",
    what_h="O que ele faz",
    what=[("Batidas no corpo", "Bata de leve à esquerda ou à direita do trackpad: tap, tap tap ou tap tap tap. São seis atalhos sem encostar no teclado."),
          ("Toques na tela", "Divida a tela em 4, 6 ou 9 zonas e dê uma ação para cada uma. O MacSenses avisa se a tampa mudou de ângulo desde a calibragem."),
          ("Bordas do trackpad", "Deslize um dedo rente a uma borda para brilho, volume, luz do teclado, faixas da música, mesas (Spaces), zoom ou abas."),
          ("Seus atalhos", "Cada gesto pode apertar um atalho de teclado, uma tecla de mídia ou abrir um app."),
          ("Aprende suas batidas", "Uma calibragem rápida ensina como são as suas batidas, na mesa e no colo. Batidas leves demais ou confusas são ignoradas."),
          ("Veja os sensores", "A aba Sensores mostra cada sensor que o app lê e a leitura ao vivo.")],
    gallery=[("shot-edges", "Aba Bordas do trackpad: brilho na borda esquerda, volume na direita, faixas da música embaixo"),
             ("shot-sensors", "Aba Sensores: um MacBook visto de cima com o sensor de movimento, a dobradiça e o trackpad marcados, e as leituras ao vivo")],
    perm_h="Permissões, e por quê",
    perm=[("Acessibilidade (obrigatória)", "Para disparar o atalho que você escolheu e segurar o cursor parado enquanto você desliza na borda do trackpad."),
          ("Monitoramento de Entrada (opcional)", "Só para saber quando você digita ou clica, para não confundir com batida. O MacSenses nunca guarda qual tecla você apertou.")],
    perm_note="O sensor de movimento e o trackpad não pedem permissão. Você pode mudar as duas permissões depois em Ajustes do Sistema › Privacidade e Segurança.",
    install_h="Instalar",
    install=["Baixe o MacSenses.dmg e abra.", "Arraste o MacSenses para a pasta Aplicativos.", "Abra o MacSenses pela barra de menus, dê a permissão de Acessibilidade e calibre suas batidas."],
    install_note="O MacSenses é assinado com Developer ID e notarizado, então o macOS abre normalmente.",
    faq_h="Perguntas",
    faq=[("Em quais Macs funciona?", "MacBooks com Apple Silicon (M1 ou mais novo) no macOS 14 Sonoma ou superior. Macs Intel e Macs de mesa não têm o sensor de movimento, então as batidas não funcionam neles."),
         ("É grátis mesmo?", "Sim. Sem período de teste, sem assinatura, sem conta. O código está no GitHub com licença MIT."),
         ("Ele envia alguma coisa para algum lugar?", "Não. Tudo é lido e fica no seu Mac, sem análise de uso. A única conexão é a procura de atualizações, que lê a lista de versões no GitHub."),
         ("Por que não está na Mac App Store?", "O macOS não tem API pública para o sensor de movimento, o ângulo da tampa ou os dedos do trackpad, então o MacSenses lê esses dados por partes internas do macOS. Isso não é permitido na App Store, e uma atualização do macOS pode mudar essas partes. Se um sensor parar de responder, o app continua funcionando e mostra que está sem leitura."),
         ("As batidas acertam sempre?", "As batidas na mesa foram testadas em um MacBook. Batidas no colo, toques na tela e deslizes nas bordas ainda não foram medidos com o dedo de verdade. Depois da calibragem, o app mostra a estimativa de acerto para as suas batidas."),
         ("Como funcionam as atualizações?", "O MacSenses procura atualizações sozinho, e você também pode escolher Procurar atualizações… no menu dele. As atualizações são as mesmas versões assinadas e notarizadas publicadas no GitHub."),
         ("Como disparar atalhos com batidinhas no MacBook?", "Instale o MacSenses, dê a permissão de Acessibilidade e faça a calibragem rápida. Depois escolha um atalho, tecla de mídia ou app para cada batida: tap, tap tap ou tap tap tap, à esquerda ou à direita do trackpad."),
         ("Como eu removo?", "Encerre o MacSenses pelo ícone da barra de menus e mova o app de Aplicativos para o Lixo.")],
    open_h="Grátis e open source (MIT)",
    open_p="Leia o código, relate um problema ou sugira uma ideia no GitHub. Se o MacSenses for útil para você, uma estrela no GitHub ajuda mais gente a encontrar o app.",
    open_cta="Dar estrela no GitHub",
    made='Feito por <a href="' + DEV + '">Rafael Bittencourt</a>',
    links=[("Mais apps grátis", ALL_APPS), ("GitHub", REPO), ("Versões", REPO + "/releases"), ("Issues", REPO + "/issues"), ("Licença", REPO + "/blob/main/LICENSE")],
    skip="Pular para o conteúdo",
)

e = html.escape


def asset_v(name):
    with open(os.path.join(OUT, "assets", name), "rb") as f:
        return hashlib.sha256(f.read()).hexdigest()[:10]



def _trace():
    """The app's signature: a vibration trace with the dashed limit line. Only the
    part of the one tap that crosses the limit is yellow. Decorative, static."""
    import math
    pts = []
    for i in range(0, 761, 4):
        x = i
        d = x - 392
        if d < 0:
            y = 40 + 1.6 * math.sin(i * 0.9) + 1.1 * math.sin(i * 2.3)
        else:
            y = 40 - 36 * math.exp(-d / 26) * math.cos(d / 5.2) + (1.6 * math.sin(i * 0.9) if d > 120 else 0)
        pts.append(f"{x},{y:.1f}")
    d = "M" + " L".join(pts)
    return (
        '    <svg class="trace" viewBox="0 0 760 80" width="760" height="80" aria-hidden="true" focusable="false">\n'
        '      <defs><clipPath id="over"><rect x="0" y="0" width="760" height="27"/></clipPath></defs>\n'
        '      <line class="limit" x1="0" y1="27" x2="760" y2="27"/>\n'
        f'      <path class="base" d="{d}"/>\n'
        f'      <path class="hot" d="{d}" clip-path="url(#over)"/>\n'
        '    </svg>')


TRACE = _trace()

def page(t):
    R = "../" if t["path"] else ""
    canonical = SITE + t["path"]
    size = size_text(t["lang"])
    meta = t["meta"].format(v=e(VERSION), size=f' · <span data-size>{size}</span>' if size else ' <span data-size hidden></span>')
    app = {
        "@type": "SoftwareApplication", "name": "MacSenses",
        "softwareVersion": VERSION, "operatingSystem": "macOS 14 or later", "applicationCategory": "UtilitiesApplication",
        "processorRequirements": "Apple Silicon",
        "isAccessibleForFree": True, "license": "https://opensource.org/licenses/MIT",
        "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"},
        "description": t["desc"], "url": canonical, "downloadUrl": DOWNLOAD, "inLanguage": t["lang"],
        "image": SITE + "assets/icon-512.png", "screenshot": SITE + "assets/shot-light.webp", "codeRepository": REPO,
        "author": {"@type": "Person", "name": "Rafael Bittencourt", "alternateName": "rafabittt", "url": DEV},
        "featureList": [h for h, _ in t["what"]], "sameAs": [REPO],
    }
    faq_ld = {"@type": "FAQPage", "inLanguage": t["lang"], "mainEntity": [
        {"@type": "Question", "name": q, "acceptedAnswer": {"@type": "Answer", "text": a}} for q, a in t["faq"]]}
    ld = json.dumps({"@context": "https://schema.org", "@graph": [app, faq_ld]}, ensure_ascii=False)
    what = "\n".join(f'      <li><h3>{e(h)}</h3><p>{e(p)}</p></li>' for h, p in t["what"])
    gallery = "\n".join(f'      <figure><picture><source media="(prefers-color-scheme: dark)" srcset="{R}assets/{n}-dark.webp" width="1520" height="1474"><img src="{R}assets/{n}.webp" alt="{e(a)}" width="1520" height="1474" loading="lazy" decoding="async"></picture></figure>' for n, a in t["gallery"])
    perm = "\n".join(f'      <div class="perm"><h3>{e(h)}</h3><p>{e(p)}</p></div>' for h, p in t["perm"])
    install = "\n".join(f"      <li>{e(s)}</li>" for s in t["install"])
    faq = "\n".join(f'      <details><summary>{e(q)}</summary><p>{e(a)}</p></details>' for q, a in t["faq"])
    links = " · ".join(f'<a href="{u}">{e(n)}</a>' for n, u in t["links"])
    lang_note = f'\n    <p class="meta">{e(t["lang_note"])}</p>' if t["lang_note"] else ""
    return f"""<!doctype html>
<html lang="{t['lang']}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="color-scheme" content="light dark">
<meta name="theme-color" content="#eeeeec" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#131314" media="(prefers-color-scheme: dark)">
<title>{e(t['title'])}</title>
<meta name="description" content="{e(t['desc'])}">
<link rel="canonical" href="{canonical}">
<link rel="alternate" hreflang="en" href="{SITE}">
<link rel="alternate" hreflang="pt-BR" href="{SITE}pt/">
<link rel="alternate" hreflang="x-default" href="{SITE}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="MacSenses">
<meta property="og:title" content="{e(t['title'])}">
<meta property="og:description" content="{e(t['desc'])}">
<meta property="og:url" content="{canonical}">
<meta property="og:image" content="{SITE}assets/{t['og_image']}">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="{e(t['shot_alt'])}">
<meta property="og:locale" content="{t['og_locale']}">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{e(t['title'])}">
<meta name="twitter:description" content="{e(t['desc'])}">
<meta name="twitter:image" content="{SITE}assets/{t['og_image']}">
<meta name="twitter:image:alt" content="{e(t['shot_alt'])}">
<link rel="icon" type="image/png" href="{R}assets/favicon.png">
<link rel="apple-touch-icon" href="{R}assets/icon-180.png">
<link rel="stylesheet" href="{R}assets/site.css?v={asset_v('site.css')}">
<script type="application/ld+json">{ld}</script>
</head>
<body>
<a class="skip" href="#main">{e(t['skip'])}</a>
<header class="top">
  <a class="brand" href="{R or './'}"><img src="{R}assets/icon-180.png" alt="" width="28" height="28"> MacSenses</a>
  <nav><a href="{R}{t['other']}" hreflang="{t['other_hreflang']}" lang="{t['other_hreflang']}">{e(t['other_label'])}</a> <a href="{REPO}">GitHub</a></nav>
</header>
<main id="main">
  <section class="hero">
    <img class="icon" src="{R}assets/icon-512.png" alt="" width="112" height="112">
    <p class="eyebrow">{e(t['eyebrow'])}</p>
    <h1>{t['h1']}</h1>
    <p class="lead">{e(t['lead'])}</p>
    <p class="ctas"><a class="btn primary" href="{DOWNLOAD}" data-dl>{e(t['cta'])}</a> <a class="btn" href="{REPO}">{e(t['cta2'])}</a></p>
    <p class="meta">{meta}</p>{lang_note}
{TRACE}
    <figure class="shot"><picture>
      <source media="(max-width: 600px) and (prefers-color-scheme: dark)" srcset="{R}assets/shot-narrow-dark.webp" width="990" height="480">
      <source media="(max-width: 600px)" srcset="{R}assets/shot-narrow-light.webp" width="990" height="480">
      <source media="(prefers-color-scheme: dark)" srcset="{R}assets/shot-dark.webp" width="1520" height="1474">
      <img src="{R}assets/shot-light.webp" alt="{e(t['shot_alt'])}" width="1520" height="1474" fetchpriority="high">
    </picture></figure>
  </section>

  <section id="what">
    <h2>{e(t['what_h'])}</h2>
    <ul class="grid features">
{what}
    </ul>
    <div class="gallery">
{gallery}
    </div>
  </section>

  <section id="permissions">
    <h2>{e(t['perm_h'])}</h2>
    <div class="perms">
{perm}
    </div>
    <p class="note">{e(t['perm_note'])}</p>
  </section>

  <section id="install">
    <h2>{e(t['install_h'])}</h2>
    <ol class="steps">
{install}
    </ol>
    <p class="note">{e(t['install_note'])}</p>
    <p class="ctas"><a class="btn primary" href="{DOWNLOAD}" data-dl>{e(t['cta'])}</a></p>
  </section>

  <section id="faq">
    <h2>{e(t['faq_h'])}</h2>
    <div class="faq">
{faq}
    </div>
  </section>

  <section id="open-source" class="open">
    <h2>{e(t['open_h'])}</h2>
    <p>{e(t['open_p'])}</p>
    <p class="ctas"><a class="btn" href="{REPO}">★ {e(t['open_cta'])}</a></p>
  </section>
</main>
<footer>
  <p>{t['made']} · MacSenses · by <a href="{DEV}">rafabittt</a></p>
  <p>{links}</p>
</footer>
<script src="{R}assets/site.js?v={asset_v('site.js')}" defer></script>
</body>
</html>
"""


# Colors from the app's Theme.swift: graphite neutrals and one instrument yellow.
CSS = """:root{--bg:#eeeeec;--fg:#1b1b1d;--muted:#5c5c61;--card:#fff;--raised:#f7f7f6;--line:#dcdcd9;--accent:#ffc414;--accent-ink:#7f5c00;--on-accent:#1e1700;--ring:#7f5c00}
@media (prefers-color-scheme:dark){:root{--bg:#131314;--fg:#f1f1f2;--muted:#a2a2a7;--card:#1c1c1e;--raised:#242426;--line:#2e2e31;--accent:#ffcb2e;--accent-ink:#ffd54f;--on-accent:#1e1700;--ring:#ffd54f}}
*{box-sizing:border-box}
html{-webkit-text-size-adjust:100%;scroll-behavior:smooth}
@media (prefers-reduced-motion:reduce){html{scroll-behavior:auto}}
body{margin:0;background:var(--bg);color:var(--fg);font:17px/1.55 -apple-system,BlinkMacSystemFont,"SF Pro Text","Helvetica Neue",Arial,sans-serif;-webkit-font-smoothing:antialiased}
a{color:var(--accent-ink);text-underline-offset:2px}
:focus-visible{outline:3px solid var(--ring);outline-offset:3px;border-radius:6px}
.skip{position:absolute;left:-999px}.skip:focus{left:12px;top:12px;background:var(--card);padding:8px 12px;border-radius:8px;z-index:9}
.top{display:flex;justify-content:space-between;align-items:center;max-width:1080px;margin:0 auto;padding:14px 24px}
.brand{display:flex;gap:10px;align-items:center;font-weight:600;color:var(--fg);text-decoration:none;min-height:44px}
.brand img{border-radius:7px}
.top nav{display:flex;gap:4px}
.top nav a{display:inline-flex;align-items:center;min-height:44px;padding:0 12px;border-radius:999px;color:var(--muted);text-decoration:none;font-size:15px}
.top nav a:hover{color:var(--fg);background:var(--card)}
main{max-width:1080px;margin:0 auto;padding:0 24px}
section{padding:72px 0;border-top:1px solid var(--line)}
section.hero{border-top:0;text-align:center;padding:36px 0 64px}
.icon{display:block;margin:0 auto 18px;filter:drop-shadow(0 12px 24px rgba(0,0,0,.22))}
.eyebrow{display:inline-block;color:var(--muted);font-size:14px;font-weight:500;margin:0 0 14px;padding:5px 12px;border:1px solid var(--line);border-radius:999px;background:var(--card)}
h1{font-size:clamp(36px,6.2vw,62px);line-height:1.05;letter-spacing:-.03em;font-weight:600;margin:0 auto 18px;max-width:800px;text-wrap:balance}
h1 em{font-style:normal;background:linear-gradient(transparent 80%,var(--accent) 80%,var(--accent) 95%,transparent 95%);padding:0 .06em}
.lead{font-size:clamp(18px,2.2vw,21px);color:var(--muted);max-width:660px;margin:0 auto 28px;text-wrap:pretty}
h2{font-size:clamp(26px,3.4vw,34px);line-height:1.15;letter-spacing:-.02em;font-weight:600;margin:0 0 28px}
h3{font-size:17px;font-weight:600;margin:0 0 6px}
.ctas{display:flex;flex-wrap:wrap;justify-content:center;gap:10px;margin:0 0 14px}
#install .ctas{justify-content:flex-start}
.btn{display:inline-flex;align-items:center;justify-content:center;min-height:48px;padding:0 24px;border-radius:999px;border:1px solid var(--line);background:var(--card);color:var(--fg);text-decoration:none;font-weight:600;transition:transform .15s}
.btn.primary{background:var(--accent);border-color:var(--accent);color:var(--on-accent)}
.btn:hover{transform:translateY(-1px)}
@media (prefers-reduced-motion:reduce){.btn{transition:none}.btn:hover{transform:none}}
.meta{color:var(--muted);font-size:14px;margin:0 0 4px}
.trace{display:block;width:100%;max-width:760px;height:auto;margin:30px auto 0;overflow:visible}
.trace path{fill:none;stroke-width:2;stroke-linejoin:round;stroke-linecap:round}
.trace .base{stroke:var(--muted);opacity:.55}
.trace .hot{stroke:var(--accent);stroke-width:2.5;opacity:1}
.trace .limit{stroke:var(--muted);stroke-width:1;stroke-dasharray:4 5;opacity:.6}
.shot{margin:18px auto 0;max-width:760px}
.shot img,.gallery img{display:block;width:100%;height:auto;border-radius:20px;box-shadow:0 0 0 1px var(--line),0 30px 70px -24px rgba(0,0,0,.35)}
.grid{list-style:none;padding:0;margin:0;display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:16px}
.grid li,.perm{background:var(--card);border:1px solid var(--line);border-radius:18px;padding:22px}
.features{counter-reset:f}
.features li{position:relative;padding-top:58px}
.features li::before{counter-increment:f;content:counter(f,decimal-leading-zero);position:absolute;top:20px;left:22px;font-size:13px;line-height:26px;font-weight:600;font-variant-numeric:tabular-nums;color:var(--on-accent);background:var(--accent);border-radius:8px;padding:0 8px}
.grid p,.perm p{margin:0;color:var(--muted)}
.gallery{display:grid;grid-template-columns:repeat(auto-fit,minmax(300px,1fr));gap:24px;margin-top:40px}
.gallery figure{margin:0}
.perms{display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:16px}
.note{color:var(--muted);font-size:15px;margin:16px 0 0}
.steps{list-style:none;padding:0;margin:0 0 8px;counter-reset:s;display:grid;gap:12px;max-width:640px}
.steps li{counter-increment:s;display:flex;gap:14px;align-items:center}
.steps li::before{content:counter(s);flex:none;width:34px;height:34px;border-radius:50%;display:grid;place-items:center;font-weight:600;font-size:15px;color:var(--on-accent);background:var(--accent)}
#install .note{margin-bottom:22px}
.faq{max-width:820px}
.faq details{border-bottom:1px solid var(--line)}
.faq summary{cursor:pointer;font-weight:600;list-style:none;display:flex;justify-content:space-between;align-items:center;gap:16px;padding:18px 2px;min-height:44px}
.faq summary::-webkit-details-marker{display:none}
.faq summary::after{content:"+";flex:none;font-size:22px;font-weight:400;line-height:1;color:var(--muted);transition:transform .2s}
.faq details[open] summary::after{transform:rotate(45deg)}
@media (prefers-reduced-motion:reduce){.faq summary::after{transition:none}}
.faq p{color:var(--muted);margin:0 0 18px;padding-right:32px}
.open{text-align:center}
.open h2{margin-bottom:12px}
.open p{color:var(--muted);max-width:620px;margin:0 auto 20px}
footer{max-width:1080px;margin:0 auto;padding:32px 24px 48px;border-top:1px solid var(--line);color:var(--muted);font-size:14px;text-align:center}
footer p{margin:6px 0}
footer a{display:inline-block;padding:4px 0;color:inherit}
@media (max-width:600px){
  body{font-size:16px}
  section{padding:56px 0}
  .top{padding:10px 16px}.top nav a{padding:0 10px}
  main{padding:0 18px}
  .icon{width:88px;height:88px}
  .eyebrow{border-radius:14px;font-size:13px}
  .trace{margin-top:22px}
  .ctas .btn{flex:1 1 100%}
  #install .ctas .btn{flex:0 1 auto}
  .shot img,.gallery img{border-radius:16px}
  .features li{padding:52px 18px 18px}.features li::before{top:16px;left:18px}
}
"""


def main():
    os.makedirs(os.path.join(OUT, "assets"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "pt"), exist_ok=True)
    open(os.path.join(OUT, "assets", "site.css"), "w").write(CSS)
    open(os.path.join(OUT, "index.html"), "w").write(page(EN))
    open(os.path.join(OUT, "pt", "index.html"), "w").write(page(PT))
    open(os.path.join(OUT, "robots.txt"), "w").write(f"User-agent: *\nAllow: /\nSitemap: {SITE}sitemap.xml\n")
    open(os.path.join(OUT, "sitemap.xml"), "w").write(
        '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">\n'
        + "".join(f'  <url><loc>{SITE}{p}</loc><lastmod>{LASTMOD}</lastmod>{ALTS}</url>\n' for p in ("", "pt/"))
        + "</urlset>\n")
    print(f"✓ docs/ built for MacSenses {VERSION}" + (f" ({SIZE_MB:.1f} MB)" if SIZE_MB else " (no DMG size yet)"))


if __name__ == "__main__":
    main()
