# E-mails de autenticação do TelaViva

Templates HTML prontos para colar no Supabase Auth.

## Templates

- Confirmação de cadastro: `supabase/templates/confirmation.html`
  - Assunto: **Confirme seu e-mail para entrar no TelaViva**
- Recuperação de senha: `supabase/templates/recovery.html`
  - Assunto: **Vamos recuperar seu acesso ao TelaViva**

Os dois templates usam `{{ .ConfirmationURL }}`, variável oficial do Supabase Auth. O link respeita o `redirect_to` enviado pelo aplicativo.

## Configuração obrigatória no Supabase

Projeto: `yyktbudzdjkjgcrtbeid`

1. Em Authentication → URL Configuration, definir Site URL como `https://telaviva.dev.br`.
2. Adicionar `https://telaviva.dev.br/account` à lista de Redirect URLs permitidas.
3. Em Authentication → Email Templates, substituir os modelos **Confirm signup** e **Reset Password** pelos HTMLs deste diretório.
4. Em Authentication → SMTP Settings, configurar SMTP próprio com remetente `TelaViva <telaviva09@gmail.com>`.

## Entrega no Gmail

O SMTP padrão do Supabase é limitado e não é indicado para envios de produção. Para usar a conta Gmail como remetente, habilite a verificação em duas etapas na conta Google e gere uma **Senha de app**. Use `smtp.gmail.com`, porta `587`, usuário `telaviva09@gmail.com` e a Senha de app no campo de senha SMTP. Nunca coloque essa senha no aplicativo, no GitHub ou neste repositório.

O Gmail pessoal tem limites de envio. Para maior volume e melhor entregabilidade, prefira um serviço transacional com domínio próprio e SPF/DKIM/DMARC configurados.

## Observação sobre o fluxo

O aplicativo agora envia cadastro e recuperação para `https://telaviva.dev.br/account`, exibe o estado de confirmação pendente e permite reenviar o e-mail. A entrega real depende de SMTP ativo, templates salvos e Redirect URLs autorizadas no projeto Supabase.
