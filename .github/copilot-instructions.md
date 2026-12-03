# Instrucciones del proyecto

- La versión web se despliega automáticamente en Cloudflare Pages al hacer `git push` a `main`. Está estrictamente prohibido crear o generar la carpeta `docs/`.
- Para publicar una nueva versión del APK, sigue el **Flujo Maestro de Publicación** definido en `AI_PROTOCOL.md` (incrementar `versionName` y `buildNumber` en `pubspec.yaml`, compilar con `flutter build apk --release --dart-define-from-file=.env`, publicar con `gh release create` y sincronizar avisos / SQL en Supabase).
- Antes de publicar, verifica que no se incluyan cambios locales ajenos a la tarea, ni binarios (`*.apk`, `/build/`) ni llaves de firma (`android/key.properties`, `*.jks`).
