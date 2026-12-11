# Contribuir a TouchBar Studio

¡Gracias por tu interés en mejorar **TouchBar Studio**!

## Flujo recomendado

1. Haz un **Fork** del repositorio y crea una rama descriptiva (`feat/mi-mejora` o `fix/mi-correccion`).
2. Respeta la estructura modular en `Sources/TouchBarStudio/`:
   - `Core/` — puentes de sistema, modelos y helpers puros
   - `TouchBar/` — vistas nativas AppKit/CoreGraphics de la Touch Bar y `LiveTouchBarEngine`
   - `State/` — estado reactivo y lógica de Mini-Apps (`TouchBarStore`)
   - `UI/` — vistas SwiftUI y componentes del sistema de diseño
   - `App/` — ciclo de vida de la app y barra de menú
3. Verifica compilación limpia antes de abrir el Pull Request:
   ```bash
   make build
   ```
4. Prueba los cambios directamente sobre un MacBook Pro con Touch Bar y completa la plantilla de Pull Request.

## Notas técnicas

- El proyecto se compila sin dependencias externas mediante `swiftc` (`scripts/build.sh`) y también soporta Swift Package Manager (`Package.swift`).
- Evita usar el macro `@State` en vistas SwiftUI para mantener compatibilidad con compilaciones directas de Command Line Tools sin Xcode completo; gestiona el estado reactivo con `@Published` en `TouchBarStore`.
- Nunca incluyas rutas locales de usuario ni credenciales en el código fuente.

## Licencia

Al enviar una contribución a este repositorio, aceptas que tus cambios queden licenciados bajo la **GNU General Public License v3.0 (GPL-3.0)** ([LICENSE](LICENSE)). El mantenedor (`@csmunozgonzalez`) conserva el control editorial sobre las versiones oficiales publicadas.
