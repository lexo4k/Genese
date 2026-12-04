# Avisos de terceiros e política de direitos autorais

TelaViva incorpora e adapta o projeto Freeplix, de Nabraj Khadka.
- Código-fonte: https://github.com/iamnabink/Freeplix
- Licença: MIT. O aviso original de copyright é preservado em `LICENSE`.

## Catálogo e reprodução

- **TMDB** fornece metadados, imagens e informações de catálogo. Não fornece os filmes ou episódios completos. TelaViva não é endossado nem certificado pelo TMDB.
- **Internet Archive**: a integração aceita somente registros cuja metadata declare Public Domain ou CC0 e procura arquivo de vídeo reproduzível. O Internet Archive informa que as declarações de direitos podem ser fornecidas pelo próprio remetente e não são garantidas pelo arquivo. Cada item exige avaliação independente antes de qualquer distribuição comercial.
- **Wikimedia Commons**: a integração atual aceita somente arquivos de vídeo com metadados de Public Domain ou CC0. Arquivos CC BY/CC BY-SA ainda não são aceitos porque o fluxo de atribuição por obra não está completo.
- **Library of Congress — National Screening Room**: a integração consulta a API pública e só considera itens cujo registro indique expressamente “no known restrictions”, sem restrição de acesso, e que exponham um arquivo de vídeo. A própria Biblioteca informa que existem exceções protegidas e que a avaliação dos direitos deve ser feita por item. Crédito institucional: Library of Congress, Motion Picture, Broadcasting, and Recorded Sound Division.

## Limites importantes

Essas integrações não representam uma licença geral concedida ao TelaViva, nem autorizam automaticamente todo o catálogo de qualquer instituição. A classificação de direitos pode variar por país, obra, versão, trilha sonora, restauração e material de terceiros. Antes de monetizar, redistribuir ou promover um título, é necessário validar a situação jurídica específica e guardar a evidência da licença ou autorização do titular.

Filmes comerciais, séries recentes, canais pagos e eventos esportivos não são liberados por APIs de metadados. Para esses catálogos, TelaViva precisa de contratos ou autorização direta dos titulares/distribuidores e de uma integração de reprodução permitida.

## Mecanismo de reprodução

- **MediaKit** (`media_kit`, `media_kit_video`): integração Flutter sob licença MIT. Projeto: https://github.com/media-kit/media-kit
- **Bibliotecas nativas de vídeo** (`media_kit_libs_video`): incluem componentes nativos de reprodução, incluindo FFmpeg/libmpv. As bibliotecas nativas têm avisos e obrigações de licença próprios, distintos da licença MIT do wrapper Flutter. A distribuição deve preservar os avisos de copyright e os arquivos de licença fornecidos pelos pacotes e respeitar os termos LGPL/GPL aplicáveis às bibliotecas e builds incluídos.
- O build de vídeo do MediaKit declara recursos GPL desabilitados, mas isso não elimina a necessidade de verificar os avisos de cada biblioteca nativa incluída no APK ou em outras distribuições.