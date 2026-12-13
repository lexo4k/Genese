# TelaViva — rotina operacional e resposta a incidentes

Status: rotina versionada; o monitor automático verifica somente disponibilidade HTTP dos endpoints públicos. Ele não mede qualidade de reprodução, sessões simultâneas, direitos, faturamento ou capacidade de pico.

## Rotina diária
- O GitHub Actions executa um smoke check diário às 12:00 UTC (09:00 no horário de Brasília), além de permitir execução manual.
- Verifica HTTP 2xx na página web, no catálogo público e no status dos parceiros.
- Em falha, consultar primeiro o deploy mais recente e os logs do Render. Não fazer rollback automático sem identificar a versão estável.
- Antes de qualquer release, confirmar CI verde, origem do commit e ausência de mudanças não relacionadas.

## Rotina semanal
- Revisar erros 4xx/5xx, latência p50/p95/p99, falhas de login e erros de inicialização/rebuffering do player.
- Comparar falhas por dispositivo, navegador, fonte e versão; corrigir a causa mais frequente antes de adicionar funcionalidades.
- Verificar custo, tráfego, estado dos serviços, dependências e alertas.
- Executar regressão de catálogo, detalhes, busca, player, áudio PT-BR, legendas, fullscreen e retomada em navegador desktop e Android.

## Rotina mensal
- Fazer teste documentado de restauração de backup; backup sem restauração comprovada não é considerado validado.
- Revisar permissões, segredos, dependências vulneráveis, CORS, rate limits e logs sem dados sensíveis.
- Rodar teste de carga somente em staging/ambiente isolado, com mídia própria ou licenciada e limite de custo.
- Atualizar estimativa de custo por hora assistida e definir teto de orçamento antes de qualquer expansão.

## Rotina trimestral
- Reavaliar arquitetura, provedores, latência no Brasil, disponibilidade, custos e plano de recuperação.
- Revisar contratos, territórios, janelas, modelos de negócio e trilhas de áudio/legenda de cada parceiro.
- Planejar capacidade a partir de sessões simultâneas, bitrate, bytes/s, cache hit, p95 e custo real — não de usuários cadastrados.

## Regras de release
1. Alteração pequena e isolada; nunca misturar correção crítica com redesign grande.
2. CI e testes automatizados precisam passar.
3. Validar em staging e em pelo menos um dispositivo real.
4. Publicar gradualmente quando a plataforma permitir.
5. Confirmar smoke checks depois do deploy.
6. Se houver regressão, interromper novas releases e reverter para o último commit estável conhecido.

## Resposta a incidente
- **Site indisponível:** verificar status/deploy do Render, DNS e logs; comparar com o último deploy saudável.
- **Catálogo indisponível:** verificar logs da API, banco/origem e dependências externas; não alterar dados de direitos como tentativa de correção.
- **Player falhando:** reproduzir com um título de teste autorizado; coletar navegador/dispositivo, fonte, status HTTP e horário; não assumir que catálogo TMDB significa vídeo disponível.
- **Áudio/legenda incorretos:** inspecionar metadados reais via FFprobe e manifest HLS; não rotular faixa como PT-BR sem evidência.
- **Segurança/segredo exposto:** revogar e rotacionar o segredo no provedor, remover exposição, revisar logs e registrar incidente. Nunca colar tokens em issues ou logs.
- **Falha após release:** congelar releases, preservar logs e fazer rollback para versão comprovadamente saudável.

## Limites atuais e honestidade operacional
- O monitor diário é um teste de disponibilidade HTTP; não é observabilidade completa nem plantão humano 24/7.
- O serviço de mídia estava configurado no plano Free, com uma instância, na última verificação de 2026-12-13. Isso não demonstra capacidade para audiência grande.
- O monitor não realiza teste de carga nem reproduz vídeo, para não gerar tráfego/custo ou interferir no serviço público.
- Não habilitar ingestão, SVOD comercial ou fontes de terceiros sem armazenamento persistente testado, autorização de direitos e entitlement real.
- Não aumentar planos, criar recursos pagos ou contratar serviços sem aprovação explícita.
- A rotina agendada do GitHub Actions roda a partir do branch padrão do repositório. O branch padrão atual é `Lexo/NutriFit`; o workflow foi mantido isolado e não aciona deploy do Render.
