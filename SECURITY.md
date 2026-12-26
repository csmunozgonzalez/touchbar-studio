# Política de Seguridad

## Transparencia de permisos en macOS

TouchBar Studio consulta `wttr.in` al iniciar y cada 20 minutos mientras funciona el temporizador de la barra, incluso si el widget de clima está oculto. La petición puede incluir la ciudad configurada. Las acciones que autorices también pueden acceder a la red.

Para avisarte de versiones nuevas, consulta la página pública de versiones del proyecto en GitHub al iniciar y mientras está abierta, como máximo cada 12 horas. GitHub ve tu dirección IP, como en cualquier visita. La app solo envía su número de versión y nunca descarga ni instala nada por su cuenta.

- La app usa **Accesibilidad** para gestionar ventanas, enviar atajos, corregir texto y pegar desde el historial. El control de audio consulta la entrada predeterminada mediante CoreAudio.
- Los perfiles están en `~/Library/Application Support/TouchBarStudio/config.json`. El respaldo anterior termina en `.bak`, la copia previa a migrar en `.pre-1.1.2` y los originales recuperados en `.preserved-UUID`. Estos archivos pueden contener scripts, rutas y tareas en texto claro. Evita guardar credenciales en ellos.
- Las autorizaciones de scripts y atajos se guardan en preferencias locales mediante huellas SHA-256. La importación genera un identificador nuevo y descarta permisos anteriores. Revisa el contenido completo y el atajo local al que hace referencia. Los comandos autorizados se ejecutan con los permisos de tu cuenta. Abre únicamente configuraciones de confianza, pues también pueden incluir enlaces, aplicaciones, archivos y atajos de teclado.
- La preferencia del historial se guarda localmente. Las últimas 16 entradas de hasta 4.000 caracteres permanecen en memoria mientras el historial está activo. Se excluyen las copias temporales del autocorrector y los tipos marcados como confidenciales, transitorios o generados automáticamente. Estas marcas dependen de cada aplicación. Desactiva el historial si manejas secretos.
- Antes de volver a la versión 1.1.1, cierra la app y recupera la copia previa a la migración. Esa versión no comprueba los permisos nuevos de los scripts y puede reactivar la captura de texto.

## Reportar una vulnerabilidad

Si encuentras un problema de seguridad en **TouchBar Studio**, por favor **no abras un issue público**. Repórtalo de forma privada a través de la pestaña **Security → Advisories** del repositorio en GitHub o escribiendo directamente al mantenedor (`@csmunozgonzalez`).
