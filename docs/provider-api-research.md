# Pesquisa de APIs e fornecedores de conteúdo — TelaViva

Atualizado em 2026-12-13. Esta pesquisa separa APIs de metadados, APIs de disponibilidade e entrega de mídia licenciada.

## Netflix

- A Netflix não publica uma API geral para terceiros consultarem e reproduzirem seu catálogo de filmes/séries dentro de outro aplicativo.
- Netflix Open Connect não é uma API de filmes nem um CDN que o TelaViva possa usar para entregar títulos. É o programa de distribuição da Netflix para provedores de internet qualificados, com appliances/peering e acesso ao portal apenas para parceiros autorizados.
- Portanto, não integrar endpoints privados, APIs internas descobertas por engenharia reversa, cookies de assinante, endpoints de aplicativos ou URLs de reprodução da Netflix. Isso não constitui integração autorizada e não concede direitos de distribuição.
- Referências oficiais: https://openconnect.netflix.com/pt_br/ e https://openconnect.zendesk.com/hc/en-us/articles/360001055252-About-the-Open-Connect-Partner-Portal

## APIs e fornecedores úteis

### SoFast — prioridade para proposta de catálogo e entrega VOD
Site: https://www.sofast.tv/pt/vod/index.html

A SoFast informa que fornece pacotes VOD para AVOD, SVOD e TVOD, com direitos por território/modelo, metadados, artes e entrega por arquivos, feeds ou API. Afirma suportar ingestão/entrega técnica e organizar os direitos em contrato. Próximo passo: solicitar catálogo Brasil, preços, amostra de feed/API, idiomas (especialmente pt-BR), DRM, formatos e minuta de licença SVOD para TelaViva. Nenhuma integração ou direito está ativo até contrato, credenciais e amostra técnica serem entregues e validados.

### Encripta — prioridade para conversa técnica/comercial
Site: https://encripta.com.br/

A Encripta informa atuar com licenciamento/agregação, processamento, dublagem/legendas, metadados XML/DDEX/CableLabs, plataforma de streaming e DRM Widevine/FairPlay/PlayReady. A empresa também se apresenta como Preferred Fulfillment Partner da Netflix — uma relação de preparação e entrega técnica de conteúdo, não uma API pública da Netflix nem uma licença automática para o TelaViva. Próximo passo: pedir catálogo licenciável no Brasil, modelo SVOD, preços mínimos, especificação do feed/API, amostras HLS/DASH, faixas de áudio/legendas e condições de white-label/integração. Nenhum acesso foi fornecido ao TelaViva.

### JustWatch — descoberta de disponibilidade, não reprodução
Documentação B2B: https://apis.justwatch.com/docs/content_partner/

A integração para parceiros fornece dados de disponibilidade/ofertas em serviços VOD legais, atualizados diariamente segundo a documentação. Serve para informar onde um título está disponível e para pesquisa/editorial; não fornece os arquivos nem autoriza retransmitir Netflix ou outros serviços. Requer relação comercial/credenciais de parceiro.

### TMDB — metadados
Documentação: https://developer.themoviedb.org/

O código do TelaViva já consulta `/{tipo}/{id}/watch/providers` e `/watch/providers/{tipo}?watch_region=BR`. Esses dados de disponibilidade do TMDB são fornecidos pela JustWatch e ajudam a descobrir onde assistir legalmente; não retornam o vídeo nem concedem direito de retransmissão. Continuar usando TMDB para metadados, imagens, busca e detalhes, conforme os termos e atribuição.

## Estado de integração

- Nenhuma API Netflix de catálogo/reprodução está disponível publicamente para o TelaViva.
- SoFast e Encripta são os candidatos mais diretos para catálogo VOD licenciado e entrega técnica.
- JustWatch é complemento para disponibilidade legal por serviço.
- Não ativar feed nem publicar título até validar credenciais, contrato, território BR, janela, modelo de negócio, idiomas, DRM e formato de entrega.
- Não prometer catálogo SVOD sem publicidade antes de contrato e testes reais de reprodução.
