# Contribuir a TouchBar Studio

¡Gracias por tu interés en mejorar **TouchBar Studio**!

## Cómo proponer cambios

1. Haz un **Fork** del repositorio y crea una rama descriptiva (`feat/mi-mejora` o `fix/mi-correccion`).
2. Mantén el código 100% nativo (SwiftUI + AppKit, sin dependencias externas pesadas) y verifica que compile sin advertencias ejecutando:
   ```bash
   ./scripts/build.sh
   ```
3. Prueba tus cambios directamente sobre un MacBook Pro con Touch Bar antes de abrir un Pull Request.
4. Abre un **Pull Request** describiendo claramente qué resuelve, cómo probarlo y capturas si cambia la interfaz.

## Notas técnicas importantes

- El proyecto se compila directamente con `swiftc` (sin requerir un proyecto Xcode) para facilitar compilaciones rápidas.
- Evita usar el macro `@State` en vistas SwiftUI si impide compilar con Command Line Tools puros; gestiona el estado reactivo mediante `@Published` en `TouchBarStore`.
- Nunca incluyas rutas locales de usuario ni credenciales en el código fuente.

## Licencia y derechos

Al enviar una contribución a este repositorio, aceptas que tus cambios queden licenciados bajo la **GNU General Public License v3.0 (GPL-3.0)**, tal como se detalla en el archivo [LICENSE](LICENSE). El mantenedor del proyecto (`csmunozgonzalez`) conserva el control editorial sobre las versiones oficiales publicadas en este repositorio.
