# TelaViva — arquitetura de escala e prontidão para audiência

Status: plano técnico versionado; não representa infraestrutura contratada ou já implantada.

## 1. Estado real verificado em 2026-12-13

- Frontend: Render Static Site `telaviva-web`, branch `telaviva-native-tv`, publicado em `https://telaviva-web.onrender.com`.
- Serviço de mídia: Render Web Service `telaviva-media-source`, branch `telaviva-core-integration`, plano Free, uma instância, região Virginia.
- O serviço de mídia é um contêiner Docker com FFmpeg/FFprobe e endpoints de catálogo, parceiros, viewer e saúde.
- O repositório já define política de direitos `deny-by-default`, validação por título/território/janela/modelo de negócio e conectores de parceiros desativados até contrato, credenciais e especificação de entrega.
- TMDB é fonte de metadados, não de arquivos de vídeo ou direitos.
- O README exige armazenamento persistente validado antes de habilitar ingestão. Não marcar `PERSISTENT_STORAGE_CONFIRMED=true` sem backup, restauração, limites e retenção testados.
- Não foi executado teste de carga nesta revisão. Não há evidência de que o plano atual suporte grande audiência.

## 2. Arquitetura-alvo

### Camada de experiência
- Aplicação Web/PWA e clientes Android/Android TV.
- Assets estáticos distribuídos por CDN, cache versionado e compressão.
- Catálogo de descoberta separado do serviço de reprodução.

### Camada de API
- API stateless atrás de load balancer/API gateway.
- Escala horizontal automática por CPU, memória, concorrência e latência.
- Autenticação, autorização, rate limiting, proteção contra abuso e quotas.
- APIs de catálogo, busca, perfil, progresso, lista, cobrança e playback authorization separadas por domínio.

### Dados
- PostgreSQL gerenciado com backups automáticos, recuperação point-in-time, alta disponibilidade e réplicas de leitura quando a carga justificar.
- Redis gerenciado para cache de catálogo/sessão, rate limiting e dados efêmeros; nunca como fonte definitiva de direitos ou pagamentos.
- Fila durável para ingestão, transcodificação, sincronização de parceiros, notificações e tarefas demoradas.
- Migrações versionadas, índices medidos por query plans e políticas de retenção.

### Vídeo
- Object storage durável para masters, mezzanine, legendas, artes e segmentos HLS/DASH.
- CDN global para entregar segmentos diretamente ao espectador; a API nunca deve fazer proxy de todo o tráfego de vídeo.
- Origem privada, acesso por identidade de serviço e URLs/cookies assinados de curta duração.
- HLS/DASH adaptativo com ladder de bitrate por dispositivo/rede; segmentos cacheáveis e manifests com TTL apropriado.
- Processamento FFmpeg/FFprobe em workers isolados e escaláveis por fila. Separar transcodificação do servidor de API.
- DRM (Widevine/FairPlay/PlayReady) somente quando exigido e autorizado pelos contratos dos titulares.

### Segurança e direitos
- Segredos somente no gestor de segredos do servidor.
- Autorização de reprodução validada no servidor para cada título, usuário, território, dispositivo, modalidade e janela.
- Tokens curtos e revogáveis; não expor credenciais de fornecedores no aplicativo.
- Catálogo público permanece deny-by-default. Título sem cadeia de direitos e janela válidas não recebe URL de reprodução.
- Logs sem tokens, dados de cartão ou segredos; trilha de auditoria para direitos, assinaturas e ações administrativas.

### Operação
- Métricas: requisições, p50/p95/p99, erros 4xx/5xx, CPU, memória, conexões DB, cache hit ratio, fila, ingestão, CDN bytes/hit ratio, início de reprodução e rebuffering.
- Logs estruturados, tracing distribuído, alertas de disponibilidade/capacidade/custo e painéis operacionais.
- Backups com teste periódico de restauração; runbooks de incidente e rollback.
- Multi-AZ para componentes críticos; recuperação regional só quando audiência/risco justificarem o custo.

## 3. Stack de referência para produção

A escolha final deve ser validada por orçamento e disponibilidade no Brasil:
- AWS: ECS/Fargate ou serviço equivalente para APIs e workers; Application Load Balancer; RDS PostgreSQL Multi-AZ; ElastiCache Redis; S3 para mídia; CloudFront CDN; SQS para filas; Secrets Manager/CloudWatch.
- Alternativa de menor operação: Cloudflare R2 + CDN/Workers para entrega e APIs leves, com PostgreSQL gerenciado em provedor independente. Validar limites, latência, egress, região, suporte a vídeo e recuperação antes da decisão.
- Não construir CDN própria nem comprar servidores físicos no início. A CDN comercial e o object storage escalam melhor e evitam operação de POPs.

A stack acima é uma arquitetura-alvo, não recursos existentes na conta.

## 4. Plano por fases

### Fase A — corrigir a base antes de audiência pública
1. Confirmar qual branch e build correspondem à versão web realmente publicada.
2. Verificar autenticação, RLS, políticas de acesso e backup/restauração do banco.
3. Provisionar object storage persistente privado; testar upload, checksum, leitura, lifecycle e restauração.
4. Separar API de catálogo, playback authorization e workers de mídia.
5. Implementar cache de catálogo e assets; não cachear respostas de entitlement entre usuários.
6. Adicionar métricas, logs, tracing, alertas e endpoint de readiness.
7. Manter todos os parceiros e títulos sem direitos em estado desativado.

### Fase B — beta controlado
1. Executar testes de carga progressivos (10, 25, 50, 100, 250 e 500 sessões concorrentes), com vídeos de teste próprios/licenciados.
2. Testar login, catálogo, detalhes, busca, autorização, início de reprodução, mudança de qualidade, retomada e expiração de token.
3. Simular falhas de API, DB, cache, fila e origem; validar recuperação e mensagens ao usuário.
4. Ajustar limites de conexão, pools, cache, autoscaling e queries a partir de medições.
5. Liberar apenas a audiência que os testes sustentarem.

### Fase C — escala comercial
1. Migrar API e workers para infraestrutura com autoscaling e alta disponibilidade.
2. Distribuir vídeo por CDN com origem privada e storage redundante.
3. Configurar banco Multi-AZ, backups PITR, réplicas e cache gerenciado.
4. Fazer teste de carga e teste de pico antes de cada grande campanha.
5. Expandir capacidade automaticamente com limites de custo e alertas de orçamento.

## 5. Critérios de aceite (metas a medir, não resultados atuais)

- API de catálogo e perfil: p95 abaixo de 300 ms em carga nominal, excluindo operações externas lentas.
- Erros 5xx abaixo de 0,5% durante teste sustentado.
- Início de reprodução p95 abaixo de 3 s em rede/dispositivo de referência.
- Rebuffering abaixo de 1% do tempo assistido em teste controlado.
- Nenhum segmento de vídeo servido pelo processo da API; entrega pelo CDN.
- Teste de pico a 2x da audiência prevista sem perda de dados ou falha em cascata.
- Restauração de backup demonstrada dentro do RTO/RPO aprovados.
- Alertas de custo e limites de escala testados antes da produção.

Os valores acima são objetivos iniciais de engenharia e devem ser revistos com medições reais e perfil da audiência.

## 6. Gatilhos de migração

Não escalar com base apenas em número de usuários cadastrados. Usar sessões simultâneas, bitrate médio, taxa de cache, bytes entregues, p95, erros e custo por hora assistida.

- Migrar do serviço Free antes de abrir beta público com reprodução contínua: ele está configurado com uma instância e não é uma base de produção para grande audiência.
- Adicionar réplicas de API quando CPU/memória/latência ou concorrência ultrapassarem limites sustentados nos testes.
- Adicionar workers quando o backlog e o tempo de fila excederem o SLA de ingestão.
- Adicionar réplicas de leitura/cache quando o banco mostrar contenção comprovada.
- Aumentar capacidade de CDN/origem conforme bytes/s, cache hit e picos reais; não dimensionar vídeo pela capacidade da API.

## 7. Fórmula de capacidade de vídeo

Largura de banda de saída aproximada:

`Mbps de saída = sessões simultâneas × bitrate médio em Mbps`

Exemplo meramente ilustrativo: 1.000 espectadores a 3 Mbps exigem aproximadamente 3.000 Mbps (3 Gbps) de entrega contínua. Em uma hora, isso representa cerca de 1,35 TB de tráfego de vídeo, antes de overhead e variação de bitrate. Por isso o vídeo precisa sair de object storage/CDN, não de uma única instância de aplicação.

## 8. Restrições de custo e autorização

- Não criar recursos pagos, aumentar planos, comprar domínios ou contratar fornecedores sem orçamento e aprovação explícitos.
- Não ativar ingestão ou reprodução comercial sem storage durável, testes e direitos comprovados.
- Não prometer ausência de anúncios ou disponibilidade de títulos sem controlar a fonte e os respectivos direitos.
- Começar com beta pequeno, medir custo por hora assistida e definir limite de gasto antes de ampliar.

## 9. Próximas verificações técnicas

- Fazer smoke tests reais dos endpoints de saúde, catálogo, status de parceiros e viewer.
- Rodar CI e testes de mídia no commit de produção.
- Verificar status, métricas e logs do Render; coletar baseline.
- Confirmar políticas e backups do Supabase sem expor service-role keys.
- Executar teste de carga em ambiente isolado com conteúdo de teste autorizado.
- Produzir estimativa mensal por 100, 1.000 e 10.000 espectadores simultâneos usando bitrate, horas assistidas, cache hit e preços vigentes.
