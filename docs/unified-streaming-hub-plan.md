# TelaViva — arquitetura do hub de streaming (marca própria)

## Objetivo do produto

TelaViva será uma camada independente de descoberta e organização de entretenimento. A pessoa pesquisa um filme ou série uma vez, vê em quais serviços está disponível no Brasil, salva em uma lista única e abre o serviço oficial que possui a oferta. Conteúdo com direitos de exibição próprios/licenciados pelo TelaViva pode ser reproduzido no player TelaViva.

**Hub não significa agregar os fluxos de vídeo privados de Netflix, Prime Video, Disney+, Max ou outros dentro do player TelaViva.** Esses serviços controlam autenticação, DRM, assinatura e reprodução. Sem uma integração formal oferecida pelo serviço, o caminho correto é descoberta + deep link para o app/site oficial. Não coletar senhas desses serviços nem tentar extrair/manipular sessões.

## Estado encontrado no código existente

- `TmdbRepository` já é o catálogo canônico de metadados e mantém cache de detalhes e provedores.
- O projeto já possui `WatchProviderRef` (ID, nome, logo e prioridade) e consulta de provedores por região; o país de referência do produto é BR.
- `ExternalCatalogRepository` cruza IDs externos (IMDb/TVMaze/OMDb/TVDB) com TMDB. Isso amplia descoberta, não direitos nem disponibilidade de vídeo.
- `AppConfig.mediaSourceBaseUrl` aponta para o serviço de mídia TelaViva.
- `TmdbRepository.hasPlayableFirstPartyAsset` consulta `/v1/catalog` e verifica elegibilidade do item no player próprio.
- `config/partner-integrations.json` já possui política `deny-by-default` e cadastro de SoFast, Encripta, SOFA DGTL, Box Brazil/Media Mundus, Sato Company, Synapse, Filmhub e Vuulr. Todos estão desabilitados/aguardando contrato, credenciais, especificação e direitos.
- `StreamSources` ainda contém MyEmbed, BingeAPI e StreamBetter como templates de embed. Eles não são integrações comerciais verificadas e não devem ser apresentados como serviços oficiais do hub ou como catálogo licenciado. Manter a reprodução deles separada do diretório de parceiros até validação jurídica e técnica.

## Arquitetura funcional proposta

### 1. Catálogo unificado

Manter TMDB como identificador e metadados principais. Normalizar filme/série/temporada/episódio em um modelo comum. Deduplicar por TMDB ID e, quando necessário, IMDb ID. Não misturar resultados de busca com autorização de reprodução.

### 2. Camada de ofertas e provedores

Criar um domínio interno `AvailabilityOffer` com:
- TMDB ID e tipo do título;
- provedor, país/território e logo;
- modalidade: assinatura, aluguel, compra, gratuito com anúncios ou gratuito;
- qualidade quando fornecida;
- URL oficial do título/provedor;
- origem dos dados, data de atualização e expiração;
- estado de verificação.

Fonte inicial: dados de provedores/availability retornados pelo TMDB para BR, respeitando termos, atribuição e limites da API. A resposta do TMDB é informação de disponibilidade, não um arquivo de vídeo nem concessão de direitos.

Possível melhoria comercial: JustWatch Content Partner API/data feed. A documentação exige contrato e token de parceiro; fornece ofertas, modalidades, provedores e links diretos. Incorporar somente após acordo, incluindo as regras de atribuição/links da JustWatch. Não depender de scraping de sites de streaming.

### 3. Página única do título

A tela de detalhes deve apresentar:
- sinopse, elenco, temporadas e trailer;
- seção “Onde assistir” com provedores e modalidade;
- botão “Assistir no TelaViva” somente quando o backend confirmar ativo, território BR, janela vigente, modelo de negócio e entitlement;
- botão “Abrir [serviço]” para ofertas externas, usando link oficial/deep link autorizado;
- lista única “Minha lista” e lembrete de disponibilidade, se os dados/licenças permitirem.

Deixar claro se é reprodução TelaViva ou abertura de serviço externo. Não simular um player integrado quando o serviço externo não oferece SDK/API autorizada.

### 4. Contas e assinaturas

- Conta TelaViva independente, perfis, favoritos, histórico e continuar assistindo apenas para conteúdo reproduzido no TelaViva.
- Não solicitar nem armazenar credenciais Netflix/Prime/Disney+/Max.
- Account linking só quando um parceiro oferecer fluxo oficial OAuth/entitlement API e autorizar esse uso.
- Assinatura TelaViva só desbloqueia títulos cobertos por direitos TelaViva; não concede acesso a assinaturas de terceiros.

### 5. Player e entrega própria

Preservar o serviço de mídia atual como caminho de reprodução first-party: feed/ingestão autorizada, transcodificação HLS/DASH, CDN, áudio PT-BR, legendas, DRM quando exigido, URLs assinadas e telemetria. A autorização de reprodução deve ser emitida no servidor após validar direitos por título, território, janela, dispositivo e plano.

### 6. Aplicativos e superfícies

Prioridade de execução:
1. Web atual (fonte de verdade e testes ponta a ponta).
2. Android celular.
3. Android TV, com navegação por controle remoto, busca, foco e reprodução.
4. Fire TV e Smart TVs apenas depois de avaliar SDKs, certificação e custo.

No Android TV, avaliar integração de busca/descoberta do sistema e Watch Next conforme as APIs oficiais. Isso melhora descoberta no sistema, mas não concede acesso aos catálogos privados de outros serviços.

## Plano de execução em fases

### Fase A — separar descoberta de reprodução
- Criar contratos/modelos distintos para `CatalogTitle`, `AvailabilityOffer`, `PlaybackAsset` e `ExternalProvider`.
- Classificar toda fonte atual como first-party, parceiro licenciado, externo/deep-link, trailer ou não verificada.
- Impedir que um provedor externo/deep-link seja encaminhado ao player interno.
- Manter o deny-by-default no registro de parceiros.

### Fase B — hub BR funcional
- Implementar busca universal por título.
- Implementar página “Onde assistir” com ofertas TMDB BR e links oficiais retornados.
- Implementar Minha Lista sincronizada na conta TelaViva.
- Mostrar data/origem da disponibilidade e tratar indisponibilidade/links expirados.
- Aplicar atribuição TMDB e demais atribuições obrigatórias.

### Fase C — integração comercial de disponibilidade
- Solicitar condições da JustWatch Partner API e comparar custo/termos com TMDB.
- Integrar JustWatch apenas após contrato/token e implementar atribuição obrigatória.
- Não prometer cobertura completa; validar catálogo brasileiro por provedor.

### Fase D — conteúdo próprio/licenciado
- Priorizar conversas com agregadores/distribuidores já registrados (SoFast e Encripta primeiro como leads técnicos/comerciais; SOFA DGTL, Box Brazil/Media Mundus, Sato e Synapse como alternativas).
- Para cada proposta exigir território BR, SVOD/AVOD/TVOD, títulos/pacotes, janela, idiomas, dispositivos, DRM, feed, custos mínimos/royalties e prova de cadeia de direitos.
- Fazer ingestão em homologação; validar manifestos, áudio PT-BR, legendas, DRM, CDN e remoção/expiração.
- Ativar título apenas depois de aprovação de direitos e testes.

### Fase E — experiência multiplataforma
- Web ponta a ponta primeiro; depois Android e Android TV.
- Testar busca, ofertas externas, deep links, login, lista, entitlement e reprodução própria.
- Medir início real de playback, falhas, buffering e conclusão somente quando o player/SDK fornecer eventos confiáveis. Selecionar iframe não equivale a iniciar reprodução.

## Critérios de aceite

- Uma pesquisa encontra o título e mostra ofertas brasileiras sem duplicatas.
- Cada oferta mostra corretamente assinatura/aluguel/compra/gratuito e abre o destino oficial.
- O TelaViva nunca afirma que uma assinatura de terceiro está incluída no plano TelaViva.
- O botão de reprodução própria só aparece para assets autorizados e disponíveis.
- Direitos expirados, território incorreto ou entitlement ausente bloqueiam reprodução própria.
- Nenhuma senha de serviço externo é solicitada/armazenada.
- Minha Lista sincroniza entre Web e Android.
- Fluxo de TV pode ser operado integralmente com controle remoto.
- CI, testes automatizados e testes reais em dispositivos passam antes de declarar lançamento.

## Fora do escopo / bloqueios

- Não existe uma API pública genérica que permita reproduzir dentro do TelaViva os vídeos de todos os serviços concorrentes.
- TMDB/JustWatch fornecem metadados e disponibilidade, não os arquivos nem direitos.
- Deep links abrem o aplicativo/site do provedor; a assinatura desse provedor continua sendo necessária.
- Nenhuma credencial/contrato de conteúdo foi confirmado no momento desta arquitetura.
- Não contratar serviço, assumir custo ou enviar proposta comercial sem autorização explícita do proprietário.

## Referências técnicas

- JustWatch Content Partner API: https://apis.justwatch.com/docs/content_partner/
- JustWatch API e regras de links/atribuição: https://apis.justwatch.com/docs/api/
- Google TV/Android TV, conteúdo de parceiros e account linking: https://support.google.com/androidtv/answer/10267283
- Android TV Search: https://developer.android.com/training/tv/discovery/searchable
- Android TV Media/Watch Next: https://developer.android.com/media/implement/surfaces/android-tv
