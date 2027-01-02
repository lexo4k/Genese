# E-mails de autenticação do TelaViva

Templates HTML prontos para colar no Supabase Auth.

## Templates

- Confirmação de cadastro: `supabase/templates/confirmation.html`
  - Assunto: **Confirme seu e-mail para entrar no TelaViva**
- Recuperação de senha: `supabase/templates/recovery.html`
  - Assunto: **Vamos recuperar seu acesso ao TelaViva**

Os dois templates usam `{{ .ConfirmationURL }}`, variável oficial do Supabase Auth. O link respeita o `redirect_to` enviado pelo aplicativo.

## Configuração de URLs no Supabase

Projeto: `yyktbudzdjkjgcrtbeid`

1. Em Authentication → URL Configuration, definir Site URL como `https://telaviva.dev.br`.
2. Adicionar `https://telaviva.dev.br/account` à lista de Redirect URLs permitidas.
3. Em Authentication → Email Templates, substituir os modelos **Confirm signup** e **Reset Password** pelos HTMLs deste diretório.

## Domínio de envio no Resend

Domínio: `telaviva.dev.br`  
Região: `sa-east-1`

Cadastre no provedor DNS exatamente os registros exibidos no painel do Resend. Para a configuração atualmente indicada pelo painel:

| Tipo DNS | Nome/Host | Destino/Valor |
| --- | --- | --- |
| CNAME | `rsend` | `rsend-sae1.forge.rmta.net` |
| CNAME | `send` | `send.forge.rmta.net` |
| TXT | `resend._domainkey` | A chave pública DKIM completa fornecida pelo Resend, iniciada por `p=MIGf...` |

No campo TXT, cole o valor DKIM completo do painel, sem aspas e sem substituir por uma chave de exemplo. Não publique a chave de API do Resend. Aguarde o painel do Resend indicar que o domínio está verificado antes de testar a entrega.

O registro MX de recebimento em `@` não é necessário para enviar e-mails pelo SMTP. Não o adicione para esta finalidade; ele pode alterar o recebimento de e-mails do domínio.

## SMTP do Supabase usando Resend

Depois que o domínio estiver verificado no Resend:

- Remetente: `TelaViva <nao-responda@telaviva.dev.br>`
- Host SMTP: `smtp.resend.com`
- Porta: `465` com SSL ou `587` com STARTTLS
- Usuário SMTP: `resend`
- Senha SMTP: uma API key criada no painel do Resend

A API key é um segredo: insira-a diretamente no campo de senha SMTP do Supabase. Não a coloque no aplicativo, no GitHub, em arquivos do repositório ou nesta documentação. Não use `telaviva.dev.br` como host SMTP e não reutilize a senha do Gmail.

Painéis:
- Supabase SMTP: https://supabase.com/dashboard/project/yyktbudzdjkjgcrtbeid/auth/smtp
- Resend Domains: https://resend.com/domains
- Resend API Keys: https://resend.com/api-keys

## Observação sobre o fluxo

O aplicativo envia cadastro para `https://telaviva.dev.br/account`. O template de confirmação deve ser atualizado no painel Supabase para usar o link com `TokenHash` acima. Assim, a confirmação não depende de abrir o mesmo navegador que iniciou o cadastro. Se a confirmação retornar sem sessão, o app limpa o estado pendente e orienta o usuário a entrar com a senha existente. A entrega real depende de o domínio estar verificado no Resend, do SMTP estar salvo no Supabase, dos templates estarem salvos e das Redirect URLs estarem autorizadas. Esta documentação não significa que essas configurações externas já foram aplicadas ou testadas.
