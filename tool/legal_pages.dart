import 'dart:convert';
import 'dart:io';

import 'package:peakit/legal.dart';

// Run from the project root. Publish just these three files.
void main() {
  final dir = Directory('build/peakit-legal')..createSync(recursive: true);
  File('design/assets/logo.svg').copySync('${dir.path}/logo.svg');
  for (final doc in [privacyPolicy, termsOfUse]) {
    File('${dir.path}/${doc.fileName}').writeAsStringSync(renderDocument(doc));
  }
}

String renderDocument(LegalDocument document) {
  final esc = const HtmlEscape().convert;
  final nav = StringBuffer(), sections = StringBuffer();
  for (final (i, section) in document.sections.indexed) {
    final (heading, text) = section;
    nav.writeln('<li><a href="#section-$i">${esc(heading)}</a></li>');
    sections.writeln('<section id="section-$i"><h2>${esc(heading)}</h2>');
    for (final p in text.split('\n\n')) {
      sections.writeln('<p>${esc(p)}</p>');
    }
    sections.writeln('</section>');
  }
  final other = document == privacyPolicy ? termsOfUse : privacyPolicy;
  return '''<!doctype html>
<html lang="ru">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="referrer" content="no-referrer">
<title>${esc(document.title)} · PEAK-IT</title>
<style>
*{box-sizing:border-box}
html{color-scheme:dark;scroll-padding-top:2rem}
body{margin:auto;max-width:72rem;padding:0 5%;font:1.0625rem/1.65 system-ui,sans-serif;background:#0b0c10;color:#d0d0d6}
header,footer{display:flex;align-items:center;justify-content:space-between;gap:1.2rem;flex-wrap:wrap;padding:1.6rem 0}
header{border-bottom:1px solid #303036}
a{color:#ffa36a;text-underline-offset:.25em}
a:hover,a:focus-visible{color:white}
header a,footer a,nav a{font-size:.9375rem}
main{padding:clamp(2rem,6vw,4.25rem) 0}
h1,h2{color:#fafafa;line-height:1.16;text-wrap:balance}
h1{font-size:clamp(1.7rem,4.6vw,3.3rem);letter-spacing:-.04em;margin:.75rem 0 1.15rem;overflow-wrap:anywhere;hyphens:auto}
h2{font-size:1.45rem;margin:0 0 .85rem}
p{margin:.8rem 0 0}
small{font-size:.9375rem;color:#afaeb7}
.lead{max-width:47rem;font-size:1.2rem}
.layout{display:grid;grid-template-columns:25% 1fr;gap:7%;margin-top:3rem}
nav{align-self:start;position:sticky;top:2rem;max-height:calc(100vh - 4rem);overflow:auto}
ul{list-style:none;padding:0;margin:0}
nav a{display:block;color:#b8b8c2;text-decoration:none;padding:.48rem 0;line-height:1.45}
section{padding:2rem 0;border-bottom:1px solid #303036}
section:first-child{padding-top:0}
section:target h2{color:#ffa36a}
footer{padding-top:2rem;overflow-wrap:anywhere}
@media(max-width:50rem){
.layout{display:block;margin-top:2rem}
nav{position:static;max-height:none;border-block:1px solid #303036;padding:1rem 0;margin-bottom:2rem}
nav a{padding:.65rem 0}
h1{font-size:clamp(1.375rem,6.45vw,2.4rem)}
}
@media print{
html{color-scheme:light}
body,h1,h2,a{color:black;background:white}
header,nav,footer a:last-child{display:none}
.layout{display:block}
h2{break-after:avoid}
}
</style>
</head>
<body id="top">
<header><img width="122" height="18" src="logo.svg" alt="PEAK-IT">
<a href="${other.fileName}">${esc(other.title)}</a></header>
<main>
<small>PEAK-IT · $revision</small>
<h1>${esc(document.title)}</h1>
<p class="lead">${esc(document.summary)}</p>
<div class="layout">
<nav aria-label="Содержание"><ul>$nav</ul></nav>
<article>$sections
<footer><a href="mailto:$supportEmail" rel="noreferrer">$supportEmail</a><a href="#top">Наверх</a></footer>
</article>
</div>
</main>
</body>
</html>
''';
}
