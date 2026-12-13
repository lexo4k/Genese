# TelaViva — matriz de APIs e feeds de conteúdo

Atualizado em 2026-12-12. Este documento separa capacidades públicas verificáveis de integrações efetivamente ativadas. Não representa contrato, autorização de catálogo ou credenciais recebidas.

## Estado confirmado no repositório

- O serviço de mídia tem conectores genéricos para `sofa_dgtl`, `encripta`, `box_brazil`, `sato_company` e `synapse_distribution`.
- O conector atual aceita um feed HTTPS JSON com Bearer token, allowlist de host do feed e allowlist de hosts de reprodução.
- A sincronização importa somente itens com confirmação explícita de direitos, referência documental, território BR, janela válida e formato HLS, DASH, MP4 ou WebM.
- O endpoint de status indica se feed e reprodução estão configurados. A existência do conector não significa que exista conta, API, token, feed, contrato ou título importado.
- Nenhuma credencial ou feed comercial foi configurado no ambiente no momento desta auditoria. O catálogo de parceiros permanece sem títulos comerciais confirmados.

## Matriz de fornecedores

| Fornecedor | Capacidade pública identificada | Interface técnica pública | Situação TelaViva |
|---|---|---|---|
| SoFast (sofast.tv) | Fornece bibliotecas VOD AVOD/SVOD/TVOD, com direitos, metadados e artes; informa entrega por arquivos, feeds ou API. Também anuncia HLS/DASH/SRT, API e revenue share. | Confirma publicamente que possui APIs, mas não publica schema VOD, autenticação, endpoints, sandbox nem especificação de avails. | **Prioridade comercial/técnica para consulta.** Ainda não conectada: falta proposta, documentação, credenciais, confirmação de direitos Brasil e amostra autorizada. Não confundir com SOFA DGTL. |
| Box Brazil / Media Mundus | Licenciamento, agregação, distribuição digital, encoding, metadados XML, ingestão para plataformas VOD/OTT | Não foi localizada documentação pública de API de comprador. A entrega e o formato devem ser definidos com a equipe comercial/técnica. | Contato comercial já iniciado; aguardar catálogo, proposta técnica e credenciais. |
| Encripta | Agregação/licenciamento SVOD/TVOD/AVOD, encoding, múltiplos áudios/legendas, XML/DDEX/CableLabs, FTP/Aspera, DRM | A página pública descreve formatos e capacidades, mas não publica especificação de API de parceiro. | Contato comercial já iniciado; pedir documentação de feed/API, amostra e condições SVOD Brasil. |
| SOFA DGTL | Distribuição SVOD/TVOD/AVOD/FAST em Brasil, América Latina e mercado hispânico | Não foi localizada documentação pública de API/SDK para compradores. | Contato comercial já iniciado; aguardar confirmação de entrega e direitos por título. |
| Sato Company | Distribuição de conteúdo; foco de negociação deve ser catálogo e direitos de anime/tokusatsu | Nenhuma API pública de comprador confirmada nesta auditoria. | Consulta comercial enviada; aguardar resposta técnica. |
| Synapse Distribution | Distribuição de filmes | Nenhuma API pública de comprador confirmada nesta auditoria. | Consulta comercial já iniciada; aguardar resposta técnica. |
| Vuulr | Marketplace para descoberta e negociação de direitos; entrega ocorre conforme acordo entre comprador e vendedor | Não é, por si só, uma API de reprodução nem host de streaming. | Canal de aquisição/licenciamento, não fonte automática de streams. |
| Filmhub | Catálogo para canais compradores; disponibilidade e tipo de licença variam por título/território; entrega por S3/SFTP após onboarding | Fluxo de entrega de ativos, não uma API pública universal de reprodução. | Canal de aquisição/licenciamento e ingestão de arquivos autorizados. |

## Fontes públicas consultadas

- SoFast VOD: https://www.sofast.tv/pt/vod/index.html
- SoFast tecnologia/API: https://www.sofast.tv/pt/technology/index.html
- SoFast para plataformas/distribuidores: https://www.sofast.tv/pt/for-distributors/index.html
- Box Brazil: https://boxbrazil.tv.br/
- Media Mundus: https://www.mediamundus.com/home
- Encripta: https://encripta.com.br/
- Encripta Plataforma: https://www.encripta.com.br/plataforma
- SOFA DGTL: https://www.sofadigital.com/
- Vuulr: https://vuulr.com/
- Filmhub Buyers: https://filmhub.com/buyers

## Próximo passo técnico obrigatório

Não implementar um adaptador específico baseado em suposição. Para cada parceiro, obter:
1. Especificação de autenticação e endpoint de catálogo (REST/JSON, XML, DDEX, SFTP/S3 ou outro).
2. Schema de catálogo/avails, IDs estáveis e regras de atualização/takedown.
3. Método autorizado de entrega de master/stream e requisitos de DRM/CDN.
4. Território Brasil, modelo SVOD, janela, dispositivos e direitos de áudio/legenda por título.
5. Ambiente sandbox e um título de teste com autorização escrita.

Depois da confirmação, implementar o adaptador real (incluindo XML/DDEX ou ingestão S3/SFTP se exigido), mapear idiomas, validar assinatura/direitos no servidor, testar reprodução web/Android e somente então ativar títulos em produção.

## Regra de publicação

Nunca transformar metadados TMDB, screener, URL de consumidor, embed público ou simples resposta de catálogo em autorização de reprodução. Nunca afirmar que o TelaViva está sem anúncios ou pronto para SVOD enquanto o fluxo licenciado não tiver passado pelo teste de ponta a ponta.
