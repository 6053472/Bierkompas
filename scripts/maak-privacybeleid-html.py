# Maakt APP/BierKompas_Foundation_v0.1/web/privacybeleid.html uit het privacybeleid
# in de app (_privacySections in lib/features/legal/legal_page.dart en
# privacyVersion in lib/features/auth/auth_service.dart).
#
# Na elke wijziging van het privacybeleid in de app opnieuw draaien (vanuit bierkompas_app):
#   python scripts/maak-privacybeleid-html.py
# test/legal_privacy_test.dart faalt zolang de webpagina en de app verschillen.
# Pas daarna ook de datum 'laatst bijgewerkt' hieronder aan.
import re, html, sys, os
app = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'APP', 'BierKompas_Foundation_v0.1')
src = open(f'{app}/lib/features/legal/legal_page.dart', encoding='utf8').read()
email = re.search(r"const legalContactEmail = '([^']+)';", src).group(1)
version = re.search(r"const String privacyVersion = '([^']+)';", open(f'{app}/lib/features/auth/auth_service.dart', encoding='utf8').read()).group(1)
block = src[src.index('const _privacySections = ['):]
block = block[:block.index('\n];') + 3]
lit = r"""'(?:[^'\\]|\\.)*'|"(?:[^"\\]|\\.)*\""""
def unq(s):
    body = s[1:-1]
    body = re.sub(r"\\(.)", r"\1", body)
    return body.replace('$legalContactEmail', email)
sections = []
for m in re.finditer(r"_Section\((" + lit + r"),\s*\[(.*?)\]\),", block, re.S):
    sections.append((unq(m.group(1)), [unq(p) for p in re.findall(lit, m.group(2))]))
assert len(sections) == 9, len(sections)
def para(p):
    t = html.escape(p, quote=False)
    return t.replace(html.escape(email), f'<a href="mailto:{email}">{html.escape(email)}</a>')
style = open(f'{app}/web/account-verwijderen.html', encoding='utf8').read()
style = style[style.index('<style>'):style.index('</style>') + 8]
out = f'''<!doctype html>
<html lang="nl">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Privacybeleid – Bierkompas</title>
  <meta name="description" content="Privacybeleid van Bierkompas: welke gegevens de app verwerkt, waarvoor, hoe lang en wat je rechten zijn.">
  <link rel="icon" type="image/png" href="favicon.png">
  {style}
</head>
<body>
  <main>
    <h1>Privacybeleid</h1>
    <!-- Gegenereerd uit lib/features/legal/legal_page.dart (_privacySections). Niet los aanpassen:
         test/legal_privacy_test.dart controleert dat de tekst gelijk is aan die in de app. -->
    <p class="intro">Bierkompas – app voor bierliefhebbers. <span id="versie">Versie {version}</span>, laatst bijgewerkt op 17 december 2026. Dit is hetzelfde privacybeleid als in de app.</p>
'''
for title, paras in sections:
    out += '\n    <section>\n      <h2>' + html.escape(title, quote=False) + '</h2>\n'
    for p in paras:
        out += '      <p>' + para(p) + '</p>\n'
    out += '    </section>\n'
out += '''
    <footer>
      <p><a href="account-verwijderen.html">Account of gegevens verwijderen</a> · <a href="/">Naar Bierkompas</a></p>
    </footer>
  </main>
</body>
</html>
'''
open(f'{app}/web/privacybeleid.html', 'w', encoding='utf8', newline='\n').write(out)
print(f'{len(sections)} secties, {sum(len(p) for _, p in sections)} alinea\'s, versie {version}')
