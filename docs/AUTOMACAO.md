# Automação de acesso ao Drive

1. **Banco:** rode o `supabase.sql` (ou só o bloco "Acesso aos materiais").
2. **Login Google:** no Google Cloud, crie um projeto e um cliente OAuth do tipo Web, com o redirect mostrado em Supabase > Authentication > Providers > Google. Cole Client ID e Secret lá e desative o provedor Email. Em URL Configuration, coloque o endereço do site.
3. **Conta de serviço:** no mesmo projeto, ative a Google Drive API, crie uma conta de serviço e baixe a chave JSON. Não envie essa chave ao GitHub nem a nenhum chat.
4. **Pastas:** compartilhe cada pasta de concurso com o e-mail da conta de serviço como **Editor**. Acesso geral: **Restrito**.
5. **Função:** em Edge Functions, crie `drive-acesso` com o código de `supabase/functions/drive-acesso/index.ts` e **desligue** a verificação de JWT. Em Secrets, crie `GOOGLE_SERVICE_ACCOUNT` (conteúdo do JSON) e `WEBHOOK_SECRET` (uma senha longa e aleatória).
6. **Webhook:** em Database > Webhooks, tabela `acessos`, eventos Insert, Update e Delete, tipo HTTP POST para a URL da função, com o header `x-segredo` igual ao `WEBHOOK_SECRET`.
7. **Pastas no banco:** em Table Editor > `pastas`, cadastre `concurso` (o mesmo id do `concursos.json`) e `folder_id`.

## Uso
O aluno clica em "Pedir acesso". Você marca `aprovado` na tabela `acessos`. Para tirar o acesso, desmarque e espere `permission_id` ficar vazio antes de apagar a linha. Se falhar, veja a coluna `erro`; para tentar de novo, limpe essa coluna.

## Teste
Use um segundo e-mail Google seu: peça acesso, aprove, abra um material, desmarque e confirme que o acesso caiu.
