# TelaViva para televisores

## Plataformas e estado real

- **Android TV / Google TV:** APK Android com metadados Leanback. É o único pacote nativo já compilado e disponível. A navegação por controle remoto e a reprodução ainda precisam de teste em aparelho físico.
- **Amazon Fire TV:** o APK Android é candidato a instalação lateral; validar versão do Fire OS, controle remoto e reprodução no modelo.
- **Samsung Tizen:** manifesto inicial em `tv/tizen/config.xml`. Para criar WGT instalável é necessário Tizen Studio/CLI e perfil de certificado compatível com a TV. O APK Android não funciona em Tizen.
- **LG webOS:** manifesto inicial em `tv/webos/appinfo.json`. O pacote IPK requer webOS CLI e instalação via Developer Mode ou publicação na LG Content Store. O APK Android não funciona em webOS.
- **Outras Smart TVs:** navegador/PWA somente se o navegador suportar Flutter Web, codecs e os embeds usados pelas fontes.

## Builds já disponíveis

- `telaviva-android-release`: APK Android compilado no CI; pode ser testado em Android TV/Google TV e Fire TV compatível.
- `telaviva-web-pwa`: build web para navegadores compatíveis.
- `telaviva-android-tv-apk` e `telaviva-tv-web`: artefatos previstos pelo workflow TV; só considerar disponíveis quando uma execução concluir e publicar os artefatos.

Os artefatos de CI são temporários e não equivalem a publicação em loja.

## Critérios antes de declarar suporte

1. Instalar em cada modelo físico e navegar apenas com D-pad, Select e Back.
2. Abrir títulos, iniciar/pausar/retomar, buscar, sair do player e testar áudio e legendas.
3. Confirmar a ordem MyEmbed → BingeAPI → StreamBetter e o comportamento real de cada embed no navegador/WebView da TV.
4. Validar login, sessão, catálogo, rede instável e retomada.
5. Registrar fabricante, modelo, versão do sistema e versão do navegador/WebView.

## Requisitos de publicação

Samsung exige pacote WGT assinado por certificado/perfil aceito pela TV ou loja e submissão no Seller Office para distribuição pública. LG exige IPK e fluxo de Developer Mode/assinatura e, para loja, cadastro e certificação LG. Os manifestos deste repositório são apenas a base de empacotamento, não instaladores. Não existe um único pacote universal para todas as TVs.
