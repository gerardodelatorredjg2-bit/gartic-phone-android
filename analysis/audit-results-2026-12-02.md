# Auditoría verificada del paquete — 2026-12-02

## Entrada analizada

- Archivo: \`input/Gartic Phone.apks.zip\`
- Tamaño del archivo original: 20,341,820 bytes.
- Splits APK encontrados: 4.
- Integridad ZIP del contenedor y de los APK: correcta.

## Metadatos de Android

- Application ID: \`com.gartic.garticphone\`
- Versión: \`1.0.12\` (versionCode \`10012\`)
- minSdkVersion: \`24\` (Android 7.0)
- targetSdkVersion: \`36\`
- compileSdkVersion: \`36\`

## Resultado ABI

El análisis ELF corregido se ejecutó en GitHub Actions y encontró:

- \`base.apk\`: sin bibliotecas nativas.
- \`split_config.arm64_v8a.apk\`: 7 bibliotecas ELF64, máquina AArch64 (183).
- \`split_config.es.apk\`: sin bibliotecas nativas.
- \`split_config.xxhdpi.apk\`: sin bibliotecas nativas.
- \`armeabi-v7a\`: 0 bibliotecas encontradas.
- \`arm64-v8a\`: 7 bibliotecas encontradas.

Bibliotecas ARM64 detectadas:
\`libapp.so\`, \`libbarhopper_v3.so\`, \`libdartjni.so\`, \`libdatastore_shared_counter.so\`, \`libflutter.so\`, \`libimage_processing_util_jni.so\`, \`libsurface_util_jni.so\`.

## Firma e integridad de APK

- Los cuatro APK pasan \`apksigner verify\`.
- Los cuatro APK pasan \`zipalign -c -v 4\`.
- Los cuatro comparten el mismo certificado de firma (SHA-256):
  \`8eed7f8cd9d01039edf6221f8ba7852c88d878942a5f9967b500d21584c393ec\`.

## Workflow verificado

- Workflow: Android APK inspection (ARMv7 + ARM64).
- Run: https://github.com/gerardodelatorredjg2-bit/gartic-phone-android/actions/runs/46775888703
- Resultado: **success**.
- Artefacto del informe: https://github.com/gerardodelatorredjg2-bit/gartic-phone-android/actions/runs/46775888703/artifacts/15554646505

## Conclusión

El paquete original es válido y está firmado/alineado correctamente, pero **solo incluye binarios nativos ARM64**. No es compatible con un sistema Android ARMv7/32-bit tal como está.

La auditoría inicial tenía un error de escape en la detección de la firma ELF; por eso el resumen anterior no reconocía correctamente ARM64. El detector se corrigió y la nueva ejecución confirmó 7 bibliotecas ARM64 y ninguna ARMv7.

No se ha creado ni probado una APK ARMv7. Los binarios Flutter/Dart AOT y las bibliotecas nativas ARM64 no se pueden convertir a ARMv7 cambiando nombres, carpetas o metadatos. Para compilar una variante ARMv7 hacen falta el proyecto fuente Flutter y dependencias compatibles, o un paquete legítimo del desarrollador que incluya el split \`armeabi-v7a\`.

## Pruebas que siguen pendientes

- Obtener el proyecto fuente o una versión oficial ARMv7.
- Construir un paquete con \`armeabi-v7a\` y \`arm64-v8a\`.
- Instalar y arrancar en hardware ARMv7 y ARM64 reales.
