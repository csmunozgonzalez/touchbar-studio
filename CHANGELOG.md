# Changelog

Todos los cambios relevantes de **TouchBar Studio** se documentan en este archivo siguiendo [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/) y [Versionado Semántico](https://semver.org/).

## [1.0.0] - 2026-12-11

### Añadido
- **Motor nativo de Touch Bar (`LiveTouchBarEngine`):** barra modal de ancho completo (`1004 px`) o con Control Strip (`685 px`), botones con ancho exacto en píxeles (`34–180 px`), íconos reales de apps macOS e imágenes personalizadas.
- **Diseño esculpido y UI de estudio:** teclas con micro-degradado vertical y brillo especular superior, ventana transparente de cristal, navegación flotante tipo píldora y vista previa en chasis de aluminio maquinado.
- **Perfiles personalizables:** crear, duplicar, reordenar y editar nombre, ícono, color y ancho del selector de perfil en 1 toque.
- **Barra derecha personalizable:** reordenar, ocultar, cambiar ancho, color e ícono de controles fijos y acciones permanentes en todos los perfiles.
- **Brillo triple al tocar el sol:** regulador en vivo para **Pantalla** (`DisplayServices`), **Barra OLED** (atenuación real `15%–100%`) y **Teclado** (`KeyboardBrightnessClient`).
- **6 Mini-Apps integradas:** Pomodoro Pro, Cafeína ☕, Cronómetro, Clima en vivo, Mini Tareas táctiles e Historial de Portapapeles con selector táctil en la Touch Bar.
- **Animación de reposo:** 5 estilos animados (*Aurora Fluida*, *Olas de Neón*, *Partículas*, *Ecualizador*, *Reloj Zen*), 5 paletas, velocidad ajustable y despertar instantáneo.
- **Productividad nativa:** gestión de ventanas con `AXUIElement` (*Izq*, *Der*, *Max*, *Centro*, *Pantalla completa*), corrector ortográfico universal (`NSSpellChecker`), 6 formatos de hora y nombre de canción con desplazamiento suave (*Marquee*).
- **Respaldo y sistema:** inicio automático en segundo plano (`LaunchAgent` portable) y exportación/importación JSON.
