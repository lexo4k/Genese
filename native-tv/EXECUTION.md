Native TV validation is run by `.github/workflows/telaviva-native-tv.yml` from a pinned MIT upstream commit. The workflow must pass unit tests, APK checks, and Android 11 TV emulator installation before it publishes a direct APK.


Emulator validation passes the APK path explicitly through `TELAVIVA_APK`; the workflow checks that file exists before invoking ADB.

The emulator test now allocates 4 GiB RAM, waits for the package manager service, and retries installation after transient ADB service failures.
