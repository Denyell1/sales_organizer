# Organizador de Vendas

App pra registrar as vendas de uma banca em feiras, com várias pessoas vendendo ao mesmo tempo e tudo aparecendo ao vivo no celular de cada uma. Calcula na hora as taxas de débito, crédito (com parcelas) e Pix e, no fim da feira, faz o acerto: quanto é de cada um e quem passa quanto pra quem.

## Configurar

1. No Supabase, rode `supabase/schema.sql` no SQL Editor.
2. Preencha `config.js` com a URL do projeto e a chave publicável (anon).
3. Publique a função de cadastro, que cria a conta sem depender de e-mail: `supabase functions deploy cadastro --no-verify-jwt`.
4. Em Authentication > URL Configuration, coloque o endereço do GitHub Pages em Site URL. Se o projeto já é usado por outro app, adicione o endereço em Redirect URLs.
5. Ative o GitHub Pages (Settings > Pages > branch `main`, pasta raiz).

Quem cria a banca manda o convite (Ajustes > Convidar pra banca) pras outras pessoas entrarem.

O workflow `keepalive` faz uma consulta a cada 3 dias para o projeto gratuito não ser pausado.
