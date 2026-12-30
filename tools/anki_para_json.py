"""Uso: python anki_para_json.py exportado.txt saida.json
No Anki: Exportar > Notas em texto simples."""
import csv, html, json, re, sys

def limpar(t):
    t = re.sub(r"<br\s*/?>|</div>", "\n", t)
    return html.unescape(re.sub(r"<[^>]+>", "", t)).strip()

with open(sys.argv[1], encoding="utf-8-sig", newline="") as f:
    linhas = [l for l in f if not l.startswith("#")]
cartas = [{"id": str(i), "frente": limpar(r[0]), "verso": limpar(r[1])}
          for i, r in enumerate(csv.reader(linhas, delimiter="\t"), 1) if len(r) > 1]
with open(sys.argv[2], "w", encoding="utf-8") as f:
    json.dump(cartas, f, ensure_ascii=False, indent=1)
print(len(cartas), "cartões")
