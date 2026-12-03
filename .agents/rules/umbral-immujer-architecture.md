# UMBRAL IMMUJER - Reglas de Arquitectura y Estándares de Proyecto

## 1. Clean Architecture + Feature-First
Cada módulo o característica del proyecto debe estructurarse obligatoriamente bajo el patrón Feature-First respetando las tres capas principales de Clean Architecture:

- **`data/`**: Modelos de datos (DTOs), mappers, fuentes de datos (Supabase Client, API local) e implementaciones de repositorios.
- **`domain/`**: Entidades puras de Dart/TypeScript, interfaces abstractas de repositorios y casos de uso (*UseCases*).
- **`presentation/`**: Gestores de estado (BLoCs/Cubit/Providers/Controllers), páginas/pantallas (`pages/`) y componentes visuales atómicos (`widgets/`).

---

## 2. Nomenclatura e Idioma
- Todo el código fuente (clases, funciones, variables, carpetas y archivos) debe escribirse estrictamente en **inglés**.
- Los nombres de las carpetas bajo `lib/features/` deben usar nomenclatura modular en inglés: `student`, `teacher`, `coordinator`, `auth`, `landing`.

---

## 3. Modulares Independientes y Acoplamiento
- Prohibido el acoplamiento cruzado directo entre módulos de la carpeta `features/`.
- La comunicación entre diferentes módulos debe realizarse a través de contratos en la capa `domain/` compartida o servicios centrales alojados en `lib/core/`.

---

## 4. UI/UX System (Glassmorphism & Dark Mode)
- **Fondo Principal:** `#0D0714` (Dark Violet/Black).
- **Contenedores Glassmorphic:** Superficies translúcidas con desenfoque (`BackdropFilter` con `ImageFilter.blur(sigmaX: 10, sigmaY: 10)`).
- **Acentos principales:** Violeta (`#8B5CF6`) para bordes y botones de accion principal.
- **Navbar:** Navegador flotante inferior en forma de cápsula con efecto de cristal y sombras neón.

---

## 5. Control de Calidad y Refactorización
- Archivos que superen las 250 líneas de código deben ser modularizados y divididos en sub-widgets o utilidades.
- Todo `TextEditingController` o controlador de estado debe incluir su método `dispose()` explícito para evitar fugas de memoria.
- No se permiten advertencias en `flutter analyze` ni bloques de manejo de errores vacíos.

---

## 6. REGLA DE DESPLIEGUE WEB Y PUBLICACIÓN (Cloudflare Pages + GitHub Releases)

1. **Despliegue Web en Cloudflare Pages:**
   La versión web del proyecto `umbral_immujer` se despliega automáticamente en Cloudflare Pages al hacer `git push` en la rama `main`. Está estrictamente prohibido crear, compilar o restaurar la carpeta `/docs/` en el repositorio.

2. **Compilación y Publicación de APK:**
   Cuando se solicite *"publicar una nueva versión"*, seguir el **Flujo Maestro de Publicación** definido en `AI_PROTOCOL.md`:
   - Incrementar `versionName` y `buildNumber` en `pubspec.yaml`.
   - Compilar con `flutter build apk --release --dart-define-from-file=.env` (salida estándar en `build/app/outputs/apk/release/app-release.apk`).
   - Publicar el binario en GitHub Releases con `gh release create v[NUEVA_VERSION] build/app/outputs/apk/release/app-release.apk --title "Versión [NUEVA_VERSION]" --notes "Actualización de la aplicación"`.
   - Generar el SQL `UPDATE` correspondiente para `configuracion_general` en Supabase sin exponer llaves privadas.
