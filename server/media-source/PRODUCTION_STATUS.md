# TelaViva Sources — produção

## Endpoints publicados

- Serviço: `https://telaviva-media-source.onrender.com`
- Saúde: `GET /health`
- Catálogo de reprodução: `GET /v1/catalog`
- Administração de fontes: `GET /admin`
- Ingestão de mídia própria: `GET /admin/media`
- Análise de direitos: `GET /admin/rights`

## Estado verificado em 2026-12-12

- O endpoint `/health` respondeu `ok: true`.
- O endpoint `/v1/catalog` respondeu `items: []`: ainda não há títulos próprios ou de parceiros cadastrados para reprodução.
- O serviço Render está no plano Free e não apresenta disco persistente configurado.
- O servidor gera HLS de demonstração no container, mas esse vídeo de teste não é conteúdo do catálogo nem um filme licenciado.

## Bloqueio antes de ingerir filmes reais

O serviço grava originais, manifests, segmentos HLS, direitos e feeds em `DATA_DIR`. Sem armazenamento persistente, esses arquivos podem desaparecer em reinicializações ou novos deploys. Não carregar uma biblioteca real até configurar e validar um volume persistente ou armazenamento de objetos durável.

## Fluxo de publicação de um título

1. Receber autorização/licença válida para Brasil e o modelo de distribuição escolhido.
2. Registrar a evidência e aprovar a submissão em `/admin/rights`.
3. Cadastrar o filme ou episódio usando o ID TMDB correto.
4. Enviar o arquivo mestre autorizado por `/admin/media`.
5. Aguardar FFprobe, FFmpeg e validação HLS concluírem sem erro.
6. Confirmar o título em `/v1/catalog` e testar a URL HLS em Android, Android TV e navegador.
7. Só então permitir que o TelaViva selecione a fonte própria como principal.

## Regras operacionais

- TMDB fornece metadados e identificadores, não os arquivos de filmes.
- Não converter URLs de páginas de terceiros em supostas fontes próprias.
- Não publicar links de trailers, previews, amostras ou arquivos sem direitos confirmados.
- Credenciais de parceiros, tokens administrativos e segredos de assinatura permanecem apenas no servidor.
- O player pode recorrer a outras fontes autorizadas quando a fonte TelaViva não existir ou falhar.
