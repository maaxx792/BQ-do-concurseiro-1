# Gabarito: banco de questões para concursos

## Publicar
1. Rode `supabase.sql` no SQL Editor do Supabase.
2. No `index.html`, preencha `SUPABASE_URL` e `SUPABASE_ANON_KEY`. Deixe `BASE = "./data/"`.
3. No GitHub: Settings > Pages > Deploy from a branch > `main` / `(root)`.
4. No Supabase: Authentication > URL Configuration > Site URL = endereço do GitHub Pages.

A chave anon pode ficar no repositório (a tabela é protegida por RLS). A `service_role` nunca.

## Novo concurso
Crie `data/questoes/nome.json` e adicione em `data/concursos.json`:

    {"id":"nome","nome":"Nome do concurso","banca":"Banca","arquivo":"questoes/nome.json"}

## Formato da questão
O arquivo é uma lista `[ {...}, {...} ]`:

    {
      "id": "q1",
      "materia": "Português",
      "enunciado": "Texto da pergunta",
      "alternativas": ["A", "B", "C", "D"],
      "correta": 0,
      "explicacao": "Por que essa é a resposta",
      "imagem": "imagens/figura.png"
    }

- `correta` começa em 0 (0 = A, 1 = B...). São aceitas até 5 alternativas.
- `imagem` é opcional; o caminho parte da pasta `data/`.
- Não repita nem mude o `id`: o progresso dos usuários depende dele.
