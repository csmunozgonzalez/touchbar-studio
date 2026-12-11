# TouchBar Studio

Centro de control y personalización nativa de la **Touch Bar** para macOS (SwiftUI + AppKit, sin dependencias externas).

> *Native macOS Touch Bar customization hub with custom pixel widths, Light/OLED themes, switchable profiles, customizable right-side dock, built-in mini-apps, idle animations, and triple brightness control — licensed under GNU GPLv3.*

---

## Características principales

### Personalización total de la Touch Bar
- **Perfiles intercambiables en 1 toque:** crea, duplica, reordena y personaliza el nombre, ícono (SF Symbols, ícono real de cualquier app o imagen propia), color y ancho de cada perfil.
- **Anchos exactos en píxeles (`34–180 px`):** combina botones compactos de solo ícono (como *Claude*, *Antigravity*, *Terminal*) con botones amplios y colores RGB libres.
- **Modo Claro, Negro OLED y Gris Suave:** aplica temas en 1 clic con ajuste de contraste automático.
- **Barra completa (`1004 px`) o modo Control Strip (`685 px`).**

### Barra derecha (elementos fijos personalizables)
- Reordena, oculta, cambia ancho, color e ícono de cada control fijo: **Micrófono en vivo (Verde/Rojo)**, **Volumen táctil**, **Brillo triple**, **Batería dinámica**, **Reloj**, **Música**, **CPU %**, y el botón **✕**.
- Fija acciones permanentes a la derecha (visibles en todos los perfiles): **Corregir ortografía**, **Captura**, **Bloquear pantalla**, **App fija** o **Script zsh**.
- **6 formatos de hora** (`24h`, `24h + seg`, `12h AM/PM`, `12h compacto`, `Día + 24h`, `Día + 12h`).
- **Música con texto deslizante (Marquee):** muestra canción y artista de Spotify / Apple Music desplazándose suavemente cuando el título supera el ancho del botón.

### Brillo triple al tocar el sol ☀️
- Un solo deslizador amplio con selector rápido para regular en vivo:
  - **Pantalla** (`DisplayServices`, 0 ms)
  - **Barra OLED** (atenuación real de píxeles OLED en botones, íconos y animaciones, `15%–100%`)
  - **Teclado físico** (`KeyboardBrightnessClient`, `0%–100%`)

### 6 Mini-Apps integradas (pestaña *Mini-Apps*)
Activa o desactiva en la Touch Bar solo las que necesites:
1. **Pomodoro Pro:** tiempos de enfoque/descanso configurables, pausa/reanudar, sonidos de alarma seleccionables con vista previa, parpadeo visual al finalizar y contador diario.
2. **Cafeína ☕:** mantiene el Mac despierto (`caffeinate` nativo) por tiempo límite o indefinido.
3. **Cronómetro en vivo:** iniciar/pausar en 1 toque y registro de vueltas (*laps*).
4. **Clima en vivo:** temperatura + ícono dinámico por ubicación automática o ciudad manual (°C / °F).
5. **Mini Tareas:** muestra tu tarea principal en la Touch Bar y abre un selector táctil para marcar pendientes como completados en 1 toque.
6. **Historial del Portapapeles:** guarda tus copias recientes y abre un selector táctil en la Touch Bar para pegar cualquiera de las últimas 4 al instante.

### Productividad y reposo
- **Animación de reposo (Protector Touch Bar):** 5 estilos animados (*Aurora Fluida*, *Olas de Neón*, *Partículas*, *Ecualizador*, *Reloj Zen*), 5 paletas, velocidad ajustable, reloj opcional y despertar instantáneo al tocar la barra o mover el cursor.
- **Gestión nativa de ventanas (`AXUIElement`):** *Mitad Izquierda*, *Mitad Derecha*, *Maximizar*, *Centrar* y *Pantalla completa (macOS)* respetando tu Dock y múltiples monitores.
- **Corrector ortográfico universal (`Corregir`):** corrige texto en español respetando palabras técnicas/en inglés en cualquier app (incluidas apps Electron/Chromium) sin perder tu portapapeles.
- **Inicio automático con macOS** (en segundo plano), menú en la barra superior y respaldo/importación en JSON.

---

## Requisitos

- MacBook Pro con **Touch Bar** (Apple Silicon o Intel)
- **macOS 14.0** o superior
- Para compilar desde el código fuente: Xcode Command Line Tools (`xcode-select --install`)

---

## Instalación (usuarios)

1. Descarga el archivo `.zip` más reciente desde la sección **[Releases](https://github.com/csmunozgonzalez/touchbar-studio/releases)**.
2. Descomprime y mueve **`TouchBar Studio.app`** a tu carpeta `/Applications`.
3. La primera vez que la abras (si la descarga no está notarizada por Apple), haz clic derecho → **Abrir** (o autorízala en *Configuración del Sistema → Privacidad y seguridad*).
4. Para usar **Gestión de Ventanas**, **Corregir ortografía**, **Atajos** y pegado directo del **Portapapeles**, activa **TouchBar Studio** en:
   > *Configuración del Sistema → Privacidad y seguridad → Accesibilidad*

---

## Compilar desde el código fuente

```bash
git clone https://github.com/csmunozgonzalez/touchbar-studio.git
cd touchbar-studio
./scripts/build.sh
```

La app compilada se generará en `dist/TouchBar Studio.app`.

Para empaquetar también un `.zip` listo para distribuir:

```bash
./scripts/build.sh --zip
```

> **Tip para desarrolladores:** `scripts/build.sh` detecta automáticamente tu certificado local `Apple Development` (para conservar el permiso de Accesibilidad entre compilaciones) o usa firma ad-hoc (`--adhoc`) si no hay uno configurado.

---

## Estructura del proyecto

```text
touchbar-studio/
├── Sources/TouchBarStudio/main.swift   # Código fuente completo (SwiftUI + AppKit)
├── Resources/
│   ├── Info.plist                      # Metadatos del bundle macOS
│   └── AppIcon.icns                    # Ícono oficial de la app
├── scripts/build.sh                    # Compilación, firma y empaquetado ZIP
├── CONTRIBUTING.md                     # Guía para contribuciones
└── LICENSE                             # GNU General Public License v3.0
```

---

## Licencia

Distribuido bajo la licencia **GNU General Public License v3.0 (GPL-3.0)**. Consulta el archivo [LICENSE](LICENSE) para más información.

Copyright © 2026 Cristian Stiven Muñoz González ([@csmunozgonzalez](https://github.com/csmunozgonzalez)).
