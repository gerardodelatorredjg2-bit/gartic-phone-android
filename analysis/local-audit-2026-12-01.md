# Auditoría inicial — Gartic Phone APK

Fecha de inspección local: 2026-12-01.

## Archivo de entrada

- Archivo: `Gartic Phone.apks.zip`
- Tamaño: 20,341,820 bytes
- Integridad ZIP: correcta (CRC verificado).
- APKs incluidos: 4.

## Inventario comprobado

| APK | Tamaño | Bibliotecas nativas |
|---|---:|---|
| `base.apk` | 14,348,141 bytes | Ninguna |
| `split_config.arm64_v8a.apk` | 24,957,833 bytes | 7 AArch64 / ARM64 |
| `split_config.es.apk` | 29,081 bytes | Ninguna |
| `split_config.xxhdpi.apk` | 148,142 bytes | Ninguna |

Las 7 bibliotecas nativas del split ARM64 son:

- `libapp.so`
- `libbarhopper_v3.so`
- `libdartjni.so`
- `libdatastore_shared_counter.so`
- `libflutter.so`
- `libimage_processing_util_jni.so`
- `libsurface_util_jni.so`

Cada biblioteca fue reconocida como ELF de 64 bits, máquina AArch64 (183). No se encontró ninguna biblioteca ELF ARM de 32 bits (ARM machine 40) ni un split `armeabi-v7a`.

El APK base contiene `classes.dex`, recursos Android y activos Flutter. Esto es consistente con una aplicación Flutter, pero no basta para reconstruir el proyecto fuente.

## Estado de la instalación de herramientas

Se intentó instalar el SDK en el contenedor de trabajo mediante Debian `apt`. La actualización de índices agotó el tiempo de espera y la resolución DNS de `deb.debian.org` y `dl.google.com` no respondió. Por tanto, en esta sesión no se pudo instalar ni ejecutar `aapt`, `apkanalyzer`, `apksigner` o `zipalign`.

Se añadió el workflow `.github/workflows/android-apk-audit.yml` para instalar esas herramientas en un runner de GitHub Actions y producir el informe completo del Manifest, package ID, min/target SDK, firma y alineación. El workflow se ejecutará al añadir el archivo original a `input/Gartic Phone.apks.zip` o manualmente desde Actions.

## Conclusión técnica inicial

El conjunto recibido incluye ARM64 y no incluye ARMv7. No es posible hacer ARMv7 real renombrando el directorio `arm64-v8a` ni cambiando el nombre de las bibliotecas: el código máquina AArch64 es distinto del código ARM de 32 bits. Para crear una compilación ARMv7 legítima hace falta el proyecto fuente Flutter y sus dependencias compatibles con 32 bits, o conseguir un paquete oficial que incluya un split `armeabi-v7a`.

Esta auditoría inicial no afirma que exista ya una APK ARMv7 construida ni probada en dispositivo.
