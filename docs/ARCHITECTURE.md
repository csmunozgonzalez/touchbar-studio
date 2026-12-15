# Arquitectura de TouchBar Studio

**TouchBar Studio** está diseñado en Swift puro (SwiftUI + AppKit + Core Graphics), sin dependencias de terceros, dividido en 5 capas claras dentro de `Sources/TouchBarStudio/`.

## Mapa de módulos

```text
Sources/TouchBarStudio/
├── Core/
│   ├── SystemTouchBarBridge.swift   # Puentes C/ObjC hacia DFRFoundation, DisplayServices, CoreAudio, CoreBrightness y login.framework
│   ├── ConfigurationStore.swift     # Validación, migración, respaldo y escritura atómica
│   ├── ActionExecutor.swift         # Permisos locales y ejecución de scripts y atajos
│   ├── ImportReview.swift           # Revisión y selección de acciones
│   ├── ClipboardHistory.swift       # Historial en memoria y exclusiones
│   ├── MicrophoneController.swift   # Lectura y confirmación de la entrada con CoreAudio
│   ├── Models.swift                 # Modelos Codable (perfiles, botones, widgets derechos, reposo, mini-apps, formatos de hora)
│   ├── IconHelper.swift             # Extracción de íconos de apps macOS y renderizado con atenuación OLED
│   ├── AutocorrectHelper.swift      # Corrector ortográfico universal (NSSpellChecker ES/EN + CGEvent)
│   └── WindowSnapHelper.swift       # Gestor nativo de ventanas (AXUIElement) y atajos de teclado (CGEvent)
├── TouchBar/
│   ├── TouchBarKeycapViews.swift    # Renderizador de teclas esculpidas, ActionTouchButton, RightActionButton y MarqueeMediaTouchView
│   ├── IdleAnimationView.swift      # Lienzo animado Core Graphics (5 estilos, 5 paletas, reloj centrado y atenuación OLED)
│   └── LiveTouchBarEngine.swift     # Motor modal NSTouchBar, overlays inline (volumen, brillo triple, portapapeles, tareas, reposo) y telemetría
├── State/
│   └── TouchBarStore.swift          # Estado reactivo @MainActor ObservableObject, persistencia JSON y motor de las 6 Mini-Apps
├── UI/
│   ├── DesignSystem.swift           # StudioCard, PremiumPressStyle, StudioColorSwatchGrid, StudioKeycapSurface
│   ├── LiveTouchBarPreviewBar.swift # Chasis interactivo de aluminio con tecla esc y aro Touch ID
│   ├── ContentView.swift            # Ventana de cristal transparente y navegación flotante tipo píldora
│   ├── ButtonsEditorView.swift      # Editor de botones izquierdos, ProfileInspectorView y ShortcutConfigEditor
│   ├── RightDockEditorView.swift    # Editor de elementos fijos del lado derecho
│   ├── MiniAppsView.swift           # Panel unificado de las 6 Mini-Apps integradas
│   └── IdleAndSystemView.swift      # Estudio de animación de reposo, temas, formato de hora, brillo OLED y respaldo
└── App/
    └── AppDelegate.swift            # Punto de entrada @main, menú superior, prevención de App Nap y observadores de suspensión/desbloqueo
```

## Decisiones técnicas clave

1. **Ítems individuales por botón en `NSTouchBar`:** cada botón y widget derecho se registra como un `NSCustomTouchBarItem` independiente con su propio `NSLayoutConstraint` de ancho (`30–200 px`), lo que permite redimensionar y recolorear en tiempo real sin reconstruir la barra.
2. **Overlays inline en lugar de `NSPopoverTouchBarItem`:** macOS no permite abrir popovers anidados sobre una barra modal del sistema; por eso Volumen, Brillo triple, Portapapeles, Mini Tareas y Reposo reemplazan temporalmente `defaultItemIdentifiers` con un botón `‹ Volver`.
3. **Brillo OLED real por software:** al ser una pantalla OLED, escalar la luminancia RGB de cada tecla, ícono y animación (`15%–100%`) reduce físicamente la luz emitida por los píxeles sin depender de controles bloqueados del sensor ambiental.
4. **Cero dependencias y compilación dual:** el código compila tanto con `scripts/build.sh` (`swiftc -O -parse-as-library`) como con Swift Package Manager (`Package.swift`) y Xcode.
5. **Persistencia local:** los perfiles viven en `~/Library/Application Support/TouchBarStudio/config.json`. El consentimiento para conservar copias y los permisos de ejecución se guardan en preferencias locales. Si falla la lectura, el guardado queda en pausa hasta recuperar la configuración.
