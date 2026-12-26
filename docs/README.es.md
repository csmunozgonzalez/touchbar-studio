<div align="center">
  <img src="assets/social-preview.png" alt="TouchBar Studio — Native macOS Touch Bar Control Center" width="100%" />

  <br/>
  <br/>

  <p>
    <a href="../README.md">🇺🇸 English</a>
    ·
    <strong>🇪🇸 Español</strong>
  </p>

  <p>
    <a href="https://github.com/csmunozgonzalez/touchbar-studio/actions/workflows/build.yml">
      <img src="https://github.com/csmunozgonzalez/touchbar-studio/actions/workflows/build.yml/badge.svg" alt="macOS Build" />
    </a>
    <a href="https://github.com/csmunozgonzalez/touchbar-studio/releases/latest">
      <img src="https://img.shields.io/github/v/release/csmunozgonzalez/touchbar-studio?color=007AFF&label=Release" alt="Latest Release" />
    </a>
    <a href="https://github.com/csmunozgonzalez/touchbar-studio/stargazers">
      <img src="https://img.shields.io/github/stars/csmunozgonzalez/touchbar-studio?style=flat&color=FFB340" alt="GitHub Stars" />
    </a>
    <a href="../LICENSE">
      <img src="https://img.shields.io/badge/License-GPLv3-blue.svg" alt="License: GPL v3" />
    </a>
    <img src="https://img.shields.io/badge/macOS-14.0%2B-black?logo=apple" alt="macOS 14+" />
    <img src="https://img.shields.io/badge/Swift-5.9%2B-FA7343?logo=swift&logoColor=white" alt="Swift" />
  </p>

  <p>
    <a href="https://github.com/csmunozgonzalez/touchbar-studio/releases/latest"><strong>⬇ Descargar última versión publicada</strong></a>
    ·
    <a href="#demo">Demo</a>
    ·
    <a href="#características">Características</a>
    ·
    <a href="#instalación">Instalación</a>
    ·
    <a href="#compilar-desde-el-código-fuente">Compilar</a>
    ·
    <a href="ARCHITECTURE.md">Arquitectura</a>
  </p>
</div>

---

**TouchBar Studio** convierte la Touch Bar de tu MacBook Pro en un centro de control y productividad **100 % nativo**, construido con **SwiftUI + AppKit**, sin Electron, sin dependencias externas y totalmente local.

## Demo

https://github.com/user-attachments/assets/96c29b33-d29a-486b-992f-4ec842cce72e

## Características

| Área | Qué incluye |
|---|---|
| **Teclas esculpidas y Perfiles** | Anchos exactos (`34–180 px`), colores RGB libres, acabado especular superior, modos *Claro / OLED / Cristal*, íconos reales de apps macOS o imágenes propias y cambio de perfil en 1 toque. |
| **Barra derecha personalizable** | Reordena, oculta, redimensiona y personaliza **Micrófono (Verde/Rojo)**, **Volumen**, **Brillo triple**, **Batería**, **Reloj**, **Música**, **CPU %** o fija acciones permanentes (*Corregir, Captura, Bloquear, App fija, Script*). |
| **Brillo triple ☀️** | Al tocar el sol en la Touch Bar eliges **Pantalla** (`DisplayServices`), **Barra OLED** (atenuación física real `15%–100%`) o **Teclado** (`KeyboardBrightnessClient`) con un solo deslizador amplio. |
| **6 Mini-Apps integradas** | **Pomodoro Pro** (sonidos, pausa, auto-descanso y contador diario), **Cafeína ☕** (`caffeinate`), **Cronómetro**, **Clima en vivo**, **Mini Tareas táctiles** e **Historial del Portapapeles** con selector táctil de 4 ranuras. |
| **Animación de reposo** | 5 estilos animados en Core Graphics (*Aurora Fluida*, *Olas de Neón*, *Partículas*, *Ecualizador*, *Reloj Zen*), 5 paletas, velocidad ajustable y despertar instantáneo. |
| **Productividad nativa** | **Gestión de ventanas** (`AXUIElement`: *Izq, Der, Max, Centro, Pantalla completa*), **corrector ortográfico universal** EN/ES, **6 formatos de hora** y **texto deslizante (*Marquee*)** para Spotify y Apple Music. |
| **Bilingüe (EN / ES)** | Detecta automáticamente el idioma de macOS e incluye selector instantáneo **English / Español** en la barra superior sin reiniciar la app. |

---

## Actualizar a la versión 1.2.1

- **Vuelve a permitir Accesibilidad:** la descarga pública ya no se firma con un certificado personal de desarrollo, así que macOS la trata como una app nueva. En *Configuración del Sistema → Privacidad y seguridad → Accesibilidad*, quita **TouchBar Studio** y agrégala de nuevo.
- La app avisa cuando hay una versión nueva. Consulta la página pública de versiones en GitHub como máximo cada 12 horas y nunca instala nada por su cuenta.

Si vienes de la 1.1.1 o anterior:

- En **Sistema → Revisar acciones** puedes autorizar los scripts y atajos de macOS, incluidos los existentes. Editar el contenido, duplicar la acción o importar un JSON exige una nueva revisión. Para ejecutar una acción autorizada, vuelve a pulsarla.
- Activa **Mini-Apps → Portapapeles → Guardar copias** para conservar nuevas copias de texto en memoria. Limpiar el historial conserva el portapapeles del sistema. Algunas aplicaciones no marcan los datos sensibles.
- En **Sistema → Restaurar respaldo** puedes revisar la configuración anterior. Si falla la carga, se pausa el guardado para conservar el original. Revisa las rutas, los scripts y las tareas antes de compartir un JSON.
- El botón del micrófono comprueba la entrada predeterminada después del cambio. El cero rojo indica ganancia cero, el micrófono tachado indica silencio del dispositivo y la interrogación indica estado desconocido. Otras aplicaciones pueden usar otra entrada.

Ejecuta `swift test` antes de empaquetar. Las pruebas usan perfiles temporales, entradas de audio simuladas y texto ficticio.

## Requisitos

- MacBook Pro con **Touch Bar** (Apple Silicon o Intel)
- **macOS 14.0** o superior
- Para compilar: Xcode Command Line Tools (`xcode-select --install`)

---

## Instalación

1. Descarga el `.zip` más reciente en **[Releases](https://github.com/csmunozgonzalez/touchbar-studio/releases/latest)**.
2. Descomprime y mueve **`TouchBar Studio.app`** a `/Applications`.
3. Apple no ha notarizado la app, así que macOS bloquea el primer arranque. En macOS 14, haz clic derecho → **Abrir**. En macOS 15 o posterior, intenta abrirla una vez y luego elige **Abrir igualmente** en *Configuración del Sistema → Privacidad y seguridad*.
4. *(Opcional, recomendado)* Para **Gestión de Ventanas**, **Corregir ortografía**, **Atajos** y pegado rápido del **Portapapeles**, activa **TouchBar Studio** en:
   > *Configuración del Sistema → Privacidad y seguridad → Accesibilidad*

---

## Compilar desde el código fuente

```bash
git clone https://github.com/csmunozgonzalez/touchbar-studio.git
cd touchbar-studio
make build
```

También puedes usar directamente el script o abrir el paquete en Xcode:

```bash
./scripts/build.sh --zip   # Compila, firma y empaqueta el .zip en dist/
make run                   # Compila y abre dist/TouchBar Studio.app
open Package.swift         # Abre el proyecto modular en Xcode
```

---

## Estructura del repositorio

```text
touchbar-studio/
├── .github/                  # GitHub Actions CI (macOS) + plantillas de Issues y PRs
├── Sources/TouchBarStudio/
│   ├── App/                  # AppDelegate y entrada @main
│   ├── Core/                 # Puentes macOS, Modelos, IconHelper, Autocorrect, WindowSnap
│   ├── State/                # TouchBarStore y motor de las 6 Mini-Apps
│   ├── TouchBar/             # Motor NSTouchBar, teclas esculpidas, Marquee y Reposo
│   └── UI/                   # DesignSystem, vista previa en chasis y pestañas de estudio
├── Resources/                # Info.plist y AppIcon.icns
├── docs/                     # Documentación de arquitectura y recursos gráficos
├── scripts/build.sh          # Script de compilación, firma y empaquetado
├── Package.swift             # Manifiesto Swift Package Manager
├── Makefile                  # Atajos make build / run / zip / clean
├── CHANGELOG.md              # Historial de versiones
├── CONTRIBUTING.md           # Guía de contribución
├── SECURITY.md               # Transparencia de permisos y reporte de seguridad
└── LICENSE                   # GNU General Public License v3.0
```

Consulta [docs/ARCHITECTURE.md](ARCHITECTURE.md) para detalles técnicos internos.

---

## Contribuir y Licencia

Las contribuciones son bienvenidas — revisa [CONTRIBUTING.md](../CONTRIBUTING.md) y el [Código de Conducta](../CODE_OF_CONDUCT.md).

Distribuido bajo la licencia **GNU General Public License v3.0 (GPL-3.0)**. Ver [LICENSE](../LICENSE).

Copyright © 2026 Cristian Stiven Muñoz González ([@csmunozgonzalez](https://github.com/csmunozgonzalez)).
