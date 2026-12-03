# TelaViva para Android

O aplicativo Android usa Capacitor para empacotar a aplicação web existente em um APK nativo instalável.

## Gerar APK no GitHub

O workflow `.github/workflows/android-apk.yml` compila automaticamente quando os arquivos principais do TelaViva mudam na branch `telaviva-core-integration`, ou quando iniciado manualmente em Actions.

Quando a execução terminar com sucesso, baixe o artefato **telaviva-android-debug** na página da execução. O APK de depuração fica em `android/app/build/outputs/apk/debug/app-debug.apk`.

## Abrir no Android Studio localmente

1. Instale Node.js 22, JDK 21 e Android Studio.
2. Execute `npm install`.
3. Execute `npx cap add android` (somente na primeira configuração).
4. Execute `npx cap sync android`.
5. Abra a pasta `android` no Android Studio.

O projeto Android gerado é mantido pelo Capacitor durante a compilação. A interface, o player, os canais e o catálogo continuam vindo dos arquivos web do TelaViva.
