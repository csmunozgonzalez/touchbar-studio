# TouchBar Studio 1.1.2

**Plan de estabilización** · Base 1.1.1 (`a30f14e`) · 14 de diciembre de 2026

La versión debe conservar los perfiles ante fallos, confirmar el estado real de la entrada de audio, impedir la ejecución de scripts importados sin revisión y dar al usuario control sobre las copias que conserva la app.

## Estado de verificación local

Las 18 pruebas automatizadas pasaron. Se comprobó el ZIP universal descomprimido, la firma ad hoc y el destino mínimo de macOS 14 en ambas arquitecturas. El control de entrada de CoreAudio quedó encapsulado en el nuevo controlador. El editor abrió la configuración anterior, bloqueó los scripts pendientes de revisión y dejó el historial inactivo. La recuperación se verificó con una copia aislada del respaldo previo a la actualización. Falta confirmar los controles en la Touch Bar física con audio real.

## Orden de implementación

| Entrega | Cambio | Dependencia |
|---|---|---|
| PR 1 | Persistencia, recuperación y pruebas en integración continua | Base para migrar e importar |
| PR 2 | Revisión y autorización de acciones importadas | Usa el guardado validado del PR 1 |
| PR 3 | Confirmación del micrófono | Independiente de las migraciones |
| PR 4 | Consentimiento y limpieza del historial | Comprueba que el PR 2 respete la preferencia local |

Cada entrega incluye las pruebas de su sección y los mensajes de interfaz en español e inglés. Las rutas de código se indican desde `Sources/TouchBarStudio/`.

## PR 1 · Conservar la configuración

**Problema reproducido.** Al quitar `showLiveCPU` de una configuración válida, la versión 1.1.1 reemplazó un perfil personalizado por el predeterminado. También recreó nueve widgets al recargar una barra derecha vacía.

**Archivos.** Crear `Core/ConfigurationStore.swift`. Modificar `Core/Models.swift`, `State/TouchBarStore.swift`, `App/AppDelegate.swift` y `UI/IdleAndSystemView.swift`.

1. Separar la carga, validación y escritura del refresco visual. Eliminar el guardado implícito de `syncLiveBar()` y programarlo únicamente ante cambios persistentes. Auditar los editores y el menú para que sigan guardando sus cambios. Al salir, cancelar la espera de 200 ms y guardar la última edición válida pendiente.
2. Distinguir primera instalación, formato V2, V3, versión futura y fallo de lectura. Crear valores iniciales solo ante ausencia confirmada del archivo y de respaldo. Mantener V3 con versión explícita al guardar y admitir archivos anteriores sin esa clave. Completar campos opcionales conocidos, validar perfiles, identificadores, índices y rangos antes de aplicar. Migrar los widgets solo si falta la lista. Conservar una lista vacía.
3. Serializar escrituras. Codificar y validar antes de sustituir el archivo de forma atómica. Conservar la última versión válida en `config.json.bak` y una copia previa a la migración. Si falla el respaldo o la escritura, conservar el original, mostrar el error y permitir reintentar.
4. Si el archivo es ilegible, incompatible o inválido, bloquear el autoguardado incluso al iniciar, despertar o salir. Ofrecer restaurar una copia validada, importar otro archivo o restablecer con confirmación. Preservar el original antes de reemplazarlo. Mostrar éxito de exportación solo tras completar la escritura.

**Aceptación.** En un directorio temporal, probar primera instalación, V2, V3 sin `showLiveCPU`, lista vacía, índice inválido, JSON truncado, versión futura y escritura fallida. Comparar los bytes del original tras un fallo y un reinicio. Verificar que editar y cerrar de inmediato conserva el último cambio.

## PR 2 · Revisar los scripts antes de habilitarlos

**Riesgo.** La importación actual instala acciones sin revisión. La ejecución ocurre al pulsar el botón o usar **Probar**. Ocultar un botón deja disponible esta segunda vía.

**Archivos.** Crear `Core/ImportReview.swift` y `Core/ActionExecutor.swift`. Integrarlos en `State/TouchBarStore.swift`, `TouchBar/LiveTouchBarEngine.swift`, `UI/IdleAndSystemView.swift`, `UI/ButtonsEditorView.swift` y `UI/RightDockEditorView.swift`.

1. Leer una sola vez y validar en memoria. Inspeccionar todos los perfiles, incluso los inactivos, y el panel derecho. Identificar `.customScript`, `.pinnedScript` y atajos de macOS. Distinguir las acciones internas por identificadores exactos. El título y las coincidencias parciales de texto no determinan qué se ejecuta.
2. Mostrar perfil, botón, tipo y contenido completo de cada acción revisable. Ofrecer **Cancelar**, **Importar con acciones bloqueadas** como opción predeterminada y **Autorizar seleccionadas** sin selecciones previas. Explicar que los scripts se ejecutan con los permisos del usuario.
3. Conservar las acciones bloqueadas para revisión posterior. Guardar las autorizaciones fuera del JSON intercambiable, vinculadas al identificador, tipo y contenido exactos. Invalidarlas al cambiar el contenido o reimportar. Si falta la autorización, bloquear la ejecución. En la primera actualización, conservar los scripts locales existentes y pedir una revisión única antes de usarlos, ya que 1.1.1 no registra su procedencia.
4. Usar un único control de ejecución para la barra física y **Probar**. Resolver el modelo vigente por identificador al tocar. Reservar el intérprete de comandos para scripts autorizados y usar APIs nativas o argumentos separados para acciones estructuradas. Descartar campos de script sobrantes en otros tipos.
5. Guardar la selección validada mediante el PR 1 antes de sustituir el estado visible. Cancelar guardados antiguos que puedan sobrescribir la importación. Ante un fallo, conservar la configuración y los permisos previos.

**Aceptación.** Con un ejecutor simulado, verificar cero ejecuciones al importar, cancelar, pulsar una acción bloqueada o probarla desde ambos editores. Probar autorización parcial, reinicio, modificación, duplicación y reimportación. Solo la versión aprobada debe poder ejecutarse. Comprobar que cancelar deja intactos los perfiles y permisos.

## PR 3 · Confirmar el micrófono

**Riesgo.** `toggleMicLive()` cambia el icono y solicita una notificación antes de ejecutar la operación. Si la lectura falla, `readInputVolume()` devuelve un 85 % ficticio.

**Archivos.** Crear `Core/MicrophoneController.swift`. Adaptar `Core/SystemTouchBarBridge.swift` y `TouchBar/LiveTouchBarEngine.swift`. Mantener `Core/NotificationHelper.swift` como canal de avisos.

1. Consultar con CoreAudio la entrada predeterminada y sus capacidades. Representar los estados activo, silenciado, pendiente y desconocido. Distinguir el silenciamiento del dispositivo de una reducción de ganancia al 0 %. La interfaz debe indicar exactamente qué se verificó.
2. Al pulsar, leer el estado actual, solicitar el cambio y volver a leer el mismo dispositivo. Si se usa la ganancia, conservar el valor anterior por dispositivo y restaurarlo al reactivar. Si se desconoce el valor previo, pedir al usuario que elija el nivel.
3. Mientras se confirma, bloquear pulsaciones repetidas y descartar lecturas periódicas anteriores. Si cambia la entrada, vence el plazo o falla la operación, volver a consultar y mostrar el fallo. Solo publicar éxito cuando coincidan dispositivo y estado. Identificar la entrada en el aviso para evitar confusiones con aplicaciones que usan otro micrófono.

**Aceptación.** Simular éxito, error de lectura o escritura, resultado discordante, doble toque, cambio de entrada y respuesta tardía. Exigir cero avisos de éxito ante fallos y uno por cambio confirmado. En un Mac, comprobar la entrada integrada y una externa, el nivel restaurado y el indicador de sonido de macOS.

## PR 4 · Dar control sobre el historial

**Problema reproducido.** Después de limpiar el historial, el siguiente sondeo vuelve a guardar el texto actual aunque el usuario no haya copiado nada.

**Archivos.** Crear `Core/ClipboardHistory.swift`. Modificar `Core/Models.swift`, `State/TouchBarStore.swift`, `UI/MiniAppsView.swift`, `TouchBar/LiveTouchBarEngine.swift` y `Core/AutocorrectHelper.swift`.

1. Desactivar la captura inicialmente. Al actualizar desde 1.1.1, respetar el estado desactivado y pedir confirmación si estaba activo porque era el valor predeterminado. Guardar el consentimiento local por separado. Un JSON importado nunca debe activarlo.
2. Al iniciar o activar, registrar el contador `changeCount` sin copiar el contenido existente. Leer texto únicamente cuando cambie el contador y exista consentimiento. Excluir entradas marcadas como confidenciales o transitorias y las copias temporales del autocorrector. Advertir que las aplicaciones de origen pueden omitir esas marcas.
3. Al limpiar o desactivar, vaciar la memoria, actualizar el contador, cancelar pegados pendientes y cerrar el selector de la Touch Bar. Conservar el portapapeles de macOS. Seleccionar por identificador estable para evitar pegar otro texto si la lista cambia.
4. Mantener los límites actuales de 16 entradas, 4.000 caracteres por texto y cuatro accesos en la barra. Excluir el contenido del historial de archivos, respaldos, registros y notificaciones.

**Aceptación.** Con un portapapeles simulado, probar inicio, activación, limpieza seguida de varios sondeos, copia nueva, desactivación, importación, autocorrección y cambio de orden con el selector abierto. Verificar que el texto borrado no reaparece sin una nueva copia y que al reiniciar el historial está vacío.

## Condiciones de publicación

- [x] Añadir un objetivo de pruebas en `Package.swift` y ejecutar `swift test` en `.github/workflows/build.yml`. Usar datos ficticios, directorios temporales y servicios simulados.
- [x] Compilar con `./scripts/build.sh --universal --adhoc --zip`, verificar las dos arquitecturas y la firma local.
- [ ] Comprobar la actualización desde 1.1.1 y el funcionamiento físico de los cuatro flujos.
- [x] Actualizar `SECURITY.md`, ambos README, `CHANGELOG.md`, `Resources/Info.plist` y `scripts/build.sh`. Explicar la revisión única de scripts y la nueva activación del historial.
- [x] Ensayar la recuperación con la copia previa a la actualización. Si se vuelve a 1.1.1, restaurar esa copia con la app cerrada y advertir que la versión anterior no aplica los bloqueos nuevos.

Si se pierde una configuración, se confirma un cambio de audio no verificado, se ejecuta una acción bloqueada o se captura texto sin consentimiento, aplazar la publicación y añadir el caso a las pruebas de regresión.
