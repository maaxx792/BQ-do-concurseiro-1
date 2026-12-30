# Atualização: áreas com capa, Anki e novo menu

## Aplicar
1. Extraia o zip.
2. No GitHub: Add file > Upload files, arraste `index.html` e as pastas `data`, `tools` e `docs`, e faça o commit. Nada é apagado; o `index.html` é substituído.
3. Espere o Pages publicar e recarregue com Ctrl+F5.

Não precisa mexer no Supabase.

## Capas
Envie as imagens para `data/capas/` (veja o LEIA-ME.txt). Nova área: adicione uma linha em `data/areas.json`. Concurso novo precisa estar no `concursos.json` e em uma área.

## Anki
Cada baralho é um arquivo em `data/anki/`, listado em `data/anki.json`:
`{"id":"nome","nome":"Título","arquivo":"anki/nome.json"}`

Cartão: `{"id":"1","frente":"Pergunta","verso":"Resposta"}`. Não mude os ids depois de publicar.
Para converter do programa Anki (só texto, sem imagens ou áudio):
`python tools/anki_para_json.py exportado.txt data/anki/nome.json`
