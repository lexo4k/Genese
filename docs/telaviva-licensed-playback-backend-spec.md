# TelaViva — backend de ingestão e playback licenciado

Este documento define o contrato mínimo para transformar arquivos entregues por licenciadores em reprodução interna no TelaViva. É uma especificação de implementação, não uma declaração de que já exista storage, CDN, DRM ou contrato ativo.

## Regra de segurança
O aplicativo Flutter nunca recebe credenciais de fornecedor, chaves S3, URLs permanentes de origem ou segredos de CDN. O cliente chama a API autenticada; a API verifica usuário, título, território, janela, modelo comercial e entitlement e só então emite URL assinada de curta duração.

## Componentes
1. Catalog API: metadados, disponibilidade, idiomas, classificação e páginas de título.
2. Rights registry: titular/licenciador, contrato, território ISO-3166-1, modelo (AVOD/FAST/SVOD/TVOD), início/fim UTC, exclusividade, dispositivos, idioma e permissões técnicas.
3. Ingest worker: recebe notificação de entrega, baixa do S3/SFTP privado, verifica checksum, tamanho, codec, duração, trilhas de áudio/legenda e integridade.
4. Media pipeline: transcodifica somente quando a licença permitir; gera HLS/DASH, thumbnails e manifestos; aplica DRM quando exigido.
5. Private object storage + CDN: origens privadas; acesso público somente via token/URL assinada.
6. Playback/entitlement API: valida sessão, região/território, direito vigente, modelo e compra/assinatura; emite token curto.
7. Audit & takedown: trilha imutável de licenças, entregas, reproduções autorizadas, expiração e remoção.

## Modelo de dados mínimo
### titles
- id (UUID), provider_title_id, title_type (movie|series|season|episode|documentary)
- title, synopsis, release_year, runtime_seconds, rating, artwork, metadata_json
- ingest_status (pending|received|qc_failed|processing|ready|blocked)

### assets
- id, title_id, asset_type (master_video|audio|subtitle|poster|trailer|manifest)
- language_bcp47, codec, resolution, checksum_sha256, storage_key, qc_status
- storage_key nunca deve ser exposto diretamente ao cliente.

### licenses
- id, title_id, licensor, contract_reference, territory_codes[]
- business_models[] (AVOD|FAST|SVOD|TVOD), starts_at, ends_at
- exclusive, allowed_devices[], allowed_audio_languages[], allowed_subtitle_languages[]
- allow_transcode, allow_hls, allow_dash, allow_drm, allow_cdn
- status (draft|approved|active|expired|suspended|terminated)
- documento contratual privado e prova de aprovação vinculados ao registro.

### entitlements
- id, user_id, title_id, entitlement_type (subscription|rental|purchase|ad_supported)
- starts_at, ends_at, status, payment_reference

### playback_sessions
- id, user_id, title_id, license_id, created_at, expires_at, decision, denial_reason
- nunca armazenar token bearer em texto puro.

## Contratos de API
### GET /v1/catalog
Retorna somente títulos publicáveis e com direito vigente no território/modelo solicitado. Campos de idioma devem refletir ativos efetivamente entregues e aprovados no QC.

### GET /v1/titles/{titleId}
Retorna metadados e opções de áudio/legenda autorizadas. Não retorna storage_key nem URL de origem.

### POST /v1/playback/sessions
Entrada: { "titleId": "uuid", "audioLanguage": "pt-BR", "subtitleLanguage": "pt-BR|null", "device": "android|web" }
Valida autenticação, direito territorial e janela, entitlement ou política AVOD, idioma disponível, dispositivo e estado QC. Resposta: { "manifestUrl": "https://...signed...", "expiresAt": "ISO-8601", "drm": { "type": "...", "licenseUrl": "..." } }. Omitir drm se não aplicável. URLs e tokens expiram rapidamente.

### POST /v1/provider-deliveries/webhook
Webhook autenticado por assinatura HMAC e proteção contra replay. Apenas cria job de ingestão; não confia em metadados não validados do fornecedor.

### POST /v1/admin/licenses
Somente administrador autorizado. Registra licença com contrato, território, modelos, janela e permissões. Exigir referência documental e auditoria.

## Verificações de publicação
- Direito válido para Brasil na data atual.
- Modelo comercial do app coberto pelo contrato.
- Direitos de áudio e legenda PT-BR conferidos separadamente.
- Arquivos recebidos e checksum verificado.
- QC aprovado para vídeo, áudio, legendas, duração e proporção.
- Manifesto HLS/DASH e DRM testados conforme licença.
- Playback testado em Android e web.
- Expiração automática e takedown testados.
- Relatórios de consumo e royalties configurados conforme contrato.

## Critérios de aceite
Um título só aparece como reproduzível quando license.status=active, território inclui BR, janela cobre o instante da solicitação, modelo comercial é permitido, assets passaram QC e entitlement/política de anúncios autoriza a sessão. Caso contrário, API retorna erro tipado (RIGHTS_NOT_AVAILABLE, LICENSE_EXPIRED, TERRITORY_NOT_ALLOWED, ENTITLEMENT_REQUIRED, ASSET_NOT_READY, LANGUAGE_NOT_AVAILABLE).

## Não fazer
- Não extrair streams de serviços de terceiros nem contornar DRM, paywall ou autenticação.
- Não marcar como licenciado um título sem contrato/avails verificáveis.
- Não reutilizar URL de playback de longa duração.
- Não embutir credenciais privadas no APK, no repositório ou em variáveis compiladas no cliente.