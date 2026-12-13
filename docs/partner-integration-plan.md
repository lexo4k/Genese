# TelaViva — registro de parceiros e fluxo de integração

Este registro organiza fornecedores e canais comerciais para aquisição de conteúdo. **Nenhuma fonte começa habilitada por aparecer nesta lista.** A política é deny-by-default.

## Parceiros e canais identificados

| Parceiro | Papel | Caminho técnico | Estado |
|---|---|---|---|
| SoFast | Agregador VOD | Feed/API/arquivos após acordo | Aguardando contrato, credenciais e especificação |
| Encripta | Licenciamento, processamento e distribuição | Feed/API/arquivos após acordo | Conector preparado; aguardando contrato, credenciais e especificação |
| SOFA DGTL | Distribuição de conteúdo | Feed/API/arquivos após acordo | Conector preparado; aguardando contrato, credenciais e especificação |
| Box Brazil / Media Mundus | Distribuição de conteúdo | Feed/API/arquivos após acordo | Conector preparado; aguardando contrato, credenciais e especificação |
| Sato Company | Distribuição de conteúdo | Feed/API/arquivos após acordo | Conector preparado; aguardando contrato, credenciais e especificação |
| Synapse Distribution | Distribuição de conteúdo | Feed/API/arquivos após acordo | Conector preparado; aguardando contrato, credenciais e especificação |
| Filmhub | Marketplace de licenciamento | Negociar direitos; depois integrar entrega | Canal de aquisição, não conectado |
| Vuulr | Marketplace de direitos | Negociar direitos; depois integrar entrega | Canal de aquisição, não conectado |

Fontes públicas consultadas: [SoFast VOD](https://www.sofast.tv/pt/vod/index.html), [Encripta](https://encripta.com.br/), [Filmhub Buyers](https://filmhub.com/buyers), [Vuulr Buy](https://vuulr.com/buy/).

## Contrato técnico comum

Cada fornecedor com entrega técnica deverá fornecer:
- endpoint/feed ou pacote de arquivos e documentação de esquema;
- credencial de integração (armazenada somente como secret no servidor);
- allowlist de domínios/CDNs e política de assinatura de URLs;
- IDs estáveis do fornecedor e mapeamento TMDB/IMDb quando existente;
- manifestos HLS/DASH ou arquivos master e especificações de codec;
- metadados de áudio, idioma, legendas, classificação indicativa e artes;
- processo de atualização, remoção, expiração e aviso de retirada de títulos.

## Validação obrigatória por título

Um título só poderá aparecer no player público depois de validar:
1. titularidade ou cadeia de sublicenciamento do parceiro;
2. Brasil como território explicitamente autorizado;
3. modalidade SVOD/AVOD/TVOD contratada para o TelaViva;
4. janela inicial/final e exclusividade, se aplicável;
5. direitos de streaming, dispositivos e distribuição;
6. idiomas de áudio/legenda autorizados;
7. integridade do arquivo/manifesto, CORS, codecs e DRM suportado;
8. origem/CDN dentro da allowlist e autorização de reprodução de curta duração.

O player público deve receber apenas um identificador opaco de fonte e uma autorização curta emitida pelo servidor. Nunca deve receber tokens permanentes ou segredos de parceiros.

## Estados

- `discovered`: fornecedor identificado publicamente.
- `connector_prepared`: código de integração existente, sem afirmar contrato ou credenciais.
- `awaiting_contract_credentials_and_delivery_spec`: bloqueado até o fornecedor entregar documentos e acesso.
- `ingesting`: feed autorizado sendo validado em ambiente de homologação.
- `active`: direitos, entrega, testes e janela aprovados.
- `suspended`: janela expirada, falha técnica, disputa ou retirada.

Não ativar nenhum fornecedor por padrão. Não usar catálogos de plataformas concorrentes, scraping, embeds não autorizados ou links de origem desconhecida como substituto de licenciamento.
