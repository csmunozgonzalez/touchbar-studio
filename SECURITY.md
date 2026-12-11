# Política de Seguridad

## Transparencia de permisos en macOS

**TouchBar Studio** funciona 100% en local y no envía telemetría ni datos personales a servidores externos (la única petición de red opcional es el widget de **Clima en vivo**, que consulta `wttr.in`).

- **Accesibilidad (`AXIsProcessTrusted`):** opcional; solo se utiliza para mover/redimensionar ventanas (`AXUIElement`), enviar atajos de teclado (`CGEvent`), corregir ortografía en el campo activo y pegar desde el historial del portapapeles.
- **Almacenamiento local:** la configuración se guarda únicamente en `~/Library/Application Support/TouchBarStudio/config.json`.

## Reportar una vulnerabilidad

Si encuentras un problema de seguridad en **TouchBar Studio**, por favor **no abras un issue público**. Repórtalo de forma privada a través de la pestaña **Security → Advisories** del repositorio en GitHub o escribiendo directamente al mantenedor (`@csmunozgonzalez`).
