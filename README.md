# TelaViva

TelaViva é uma aplicação Flutter multiplataforma para descoberta de filmes e séries, com catálogo de metadados do TMDB e um serviço próprio de mídia.

## Ambientes publicados

- Web: https://telaviva-web.onrender.com
- Serviço de mídia: https://telaviva-media-source.onrender.com
- Branch Web: `telaviva-native-tv`
- Branch do serviço de mídia: `telaviva-core-integration`

A branch padrão do repositório não é a branch de publicação do TelaViva. Não altere a branch padrão para publicar este projeto.

## Catálogo e direitos

O TMDB fornece metadados, imagens, identificadores, sinopses e informações de títulos. O TMDB não fornece os filmes, episódios nem direitos de exibição.

O catálogo público do serviço de mídia contém apenas:
- arquivos próprios cujo processo de comprovação de direitos foi aprovado e cuja janela territorial/modelo de negócio permite exibição gratuita pública; e
- títulos de parceiros importados com direitos para o Brasil, janela válida e modelo AVOD/FVOD.

Títulos SVOD/TVOD podem aparecer nos dados administrativos do parceiro, mas não são liberados pelo player público. A liberação de SVOD exige contrato por título/território/janela, validação de assinatura no servidor e emissão de autorização de reprodução de curta duração. Não habilite SVOD alterando apenas um filtro.

## Player

- Android e outras plataformas nativas: MediaKit/libmpv/FFmpeg, sujeito aos codecs, protocolos, cabeçalhos e DRM suportados.
- Web: reprodução baseada no navegador, com HLS.js/DASH.js no player web quando aplicável. A compatibilidade depende do navegador, codec, CORS e formato.
- O player web oferece controles de reprodução, qualidade, áudio, legendas, proporção e tela cheia.
- O app prioriza faixas identificadas como português brasileiro quando a fonte fornece metadados de idioma confiáveis.
- Nenhum player pode garantir compatibilidade com qualquer origem. Não há bypass de DRM, paywall ou restrições de provedores.

## Integrações de parceiros

O serviço contém conectores preparados para SOFA DGTL, Encripta, Box Brazil/Media Mundus, Sato Company e Synapse Distribution. A presença de um parceiro na lista significa apenas que o conector está preparado; não significa que exista contrato, feed, credencial, catálogo importado ou autorização ativa.

A sincronização depende de URL de feed, token e allowlists de hosts fornecidos pelo parceiro. Nunca invente credenciais nem use URLs de streams sem autorização.

Páginas de embed de terceiros, incluindo MyEmbed, não são fontes padrão do player. Elas podem incluir anúncios, rastreamento, redirecionamentos e regras externas; não podem ser apresentadas como reprodução própria, livre de anúncios ou licenciada pelo TelaViva.

## Serviço de mídia

O serviço Node.js usa FFmpeg/FFprobe para analisar arquivos e empacotar HLS, incluindo múltiplas faixas de áudio quando presentes. A ingestão de mídia e o recebimento de obras de criadores permanecem bloqueados enquanto não houver armazenamento persistente durável confirmado.

Endpoints de diagnóstico:
- `GET /` — identificação do serviço
- `GET /health` — saúde do processo
- `GET /v1/catalog` — catálogo público autorizado
- `GET /v1/partners/status` — estado dos conectores
- `GET /v1/viewer/me` — sessão e entitlement do usuário autenticado

Endpoints administrativos exigem `ADMIN_TOKEN`. Nunca exponha tokens, chaves, credenciais ou segredos no cliente.

## Verificação e builds

O workflow de CI executa:
- `flutter analyze`
- `flutter test`
- verificações e testes unitários do serviço de mídia
- build do container com FFmpeg
- validação de empacotamento HLS multiáudio
- build Web

Os builds Android são workflows separados. Um build concluído comprova compilação e testes automatizados, não instalação em aparelho real nem reprodução de um catálogo comercial.

## Configuração

Use Flutter 3.44.8 e Node.js 22 ou superior. Configure TMDB e Supabase pelos mecanismos de ambiente já existentes. Segredos de parceiros, tokens administrativos e segredos de assinatura devem permanecer no servidor.

Antes de habilitar ingestão, configure armazenamento persistente durável e valide backup, restauração, limites de upload e política de retenção. Não defina `PERSISTENT_STORAGE_CONFIRMED=true` sem essa validação.

## Publicação comercial

Antes de vender assinaturas, confirme com assessoria contábil/jurídica a estrutura empresarial e as obrigações regulatórias aplicáveis no Brasil. O projeto aprovado no Senado em dezembro de 2026 ainda precisa ser acompanhado quanto à sanção, regulamentação e entrada em vigor. A publicação de um app ou a existência de um catálogo TMDB não substitui contratos de licenciamento.
