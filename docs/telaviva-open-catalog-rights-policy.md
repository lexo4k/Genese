# TelaViva — política de fontes abertas e elegibilidade de reprodução

## Objetivo

Permitir que o catálogo apresente obras com proveniência e direitos verificáveis, sem confundir acesso gratuito, streaming público ou metadados com licença para retransmissão pelo TelaViva.

## Regra obrigatória por título

Um item só pode receber estado `approved_for_telaviva` quando houver registro persistido de:

- título, criador/estúdio e ano;
- titular ou fonte que concede os direitos;
- URL permanente da página do item e URL de origem do arquivo;
- licença ou declaração de domínio público exata, incluindo versão e texto/URL;
- território coberto (incluindo Brasil), prazo e usos permitidos;
- autorização para reprodução/transmissão dentro do app e, quando aplicável, uso comercial;
- requisitos de atribuição, avisos, restrições de edição e outras condições;
- data da verificação, responsável e evidência arquivada.

Estados permitidos: `discovered`, `rights_review`, `approved_for_telaviva`, `rejected`, `expired`. O padrão é `rights_review`; nunca aprovar automaticamente.

## Fontes candidatas

### Library of Congress — National Screening Room

Usar os metadados e arquivos como descoberta. A Library of Congress diz que a maioria dos filmes da coleção não possui restrições conhecidas nos EUA, mas também alerta para exceções, direitos de privacidade/publicidade, marcas, direitos de doadores e possível proteção em outros países. A própria instituição atribui ao reutilizador a avaliação dos direitos. Portanto, só aprovar após examinar a declaração Rights and Access/Rights Advisory do item e a situação aplicável ao Brasil.

Página da coleção: https://www.loc.gov/collections/national-screening-room/

Política de direitos: https://www.loc.gov/collections/national-screening-room/about-this-collection/rights-and-access/

### Wikimedia Commons

Usar apenas arquivos com página individual e licença identificada. Verificar autor, fonte, licença, versão, atribuição e eventuais restrições adicionais. Não tratar o fato de estar hospedado no Commons como prova suficiente; a própria licença e a cadeia de direitos devem ser registradas.

API: https://commons.wikimedia.org/w/api.php

### Internet Archive

Usar apenas itens cujo registro individual forneça direitos e origem suficientemente claros. Não importar o catálogo inteiro nem confiar apenas em tags como “public domain”. Itens enviados por usuários podem conter declarações erradas ou incompletas; manter em revisão até confirmar a cadeia de direitos e o escopo de redistribuição.

Catálogo: https://archive.org/details/movies

## Fontes que não são autorização automática

- TMDB: metadados e imagens não concedem direitos de exibição audiovisual.
- YouTube/Vimeo: a disponibilidade de reprodução no site não concede ao TelaViva direito de retransmitir ou extrair o vídeo.
- Página de streaming gratuita: não significa licença para incorporar, copiar ou redistribuir.
- Link direto HLS/DASH: compatibilidade técnica não prova autorização jurídica.
- “Sem direitos conhecidos” em uma jurisdição: não equivale automaticamente a domínio público no Brasil.

## Implementação técnica exigida

O catálogo deve separar descoberta e disponibilidade de reprodução. Cada título deve guardar `rights_status`, `rights_evidence_url`, `license_name`, `license_version`, `territories`, `commercial_use_allowed`, `in_app_streaming_allowed`, `attribution_text`, `verified_at` e `expires_at`.

A interface só mostra botão Assistir quando:
1. o item está `approved_for_telaviva`;
2. o arquivo é acessível por um método permitido pela fonte;
3. os termos permitem o uso pretendido;
4. a URL de reprodução não exige contornar DRM, autenticação, paywall ou controles de acesso.

Para licenças Creative Commons, validar os termos específicos: CC BY e CC BY-SA exigem atribuição (e ShareAlike para adaptações); CC BY-NC restringe uso comercial; CC BY-ND restringe distribuição de adaptações. Não tratar todas as licenças CC como equivalentes.

## Observação de escopo

Esta política habilita um catálogo inicial pequeno e comprovável. Não transforma fontes abertas em catálogo de lançamentos comerciais, séries atuais ou qualquer filme solicitado. Para esses títulos, é necessária licença direta do titular/distribuidor.
