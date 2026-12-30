# BQ do Concurseiro

Siga `docs/AUTOMACAO.md` (banco, login e Drive) e `docs/MUSE.md` (materiais). No `index.html`, preencha `SUPABASE_URL` e `SUPABASE_ANON_KEY` (chave publishable). Publique em GitHub > Settings > Pages.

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

Cadastre também a pasta na tabela `pastas`.
