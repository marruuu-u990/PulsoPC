# PulsoPC 2.0: optimización integrada, sin descargas externas

Esta versión sustituye el hub de descargas por funciones propias que usan herramientas y APIs de Windows. No descarga Optimizer, WinUtil, scripts, presets ni ejecutables de Internet. No necesita Git, Python, Visual Studio o .NET SDK.

## Abrir y aplicar todo

1. Cierra cualquier versión anterior y extrae **todo el ZIP** en otra carpeta.
2. Guarda tus documentos abiertos. Haz copia de los datos importantes y conserva la clave de recuperación de BitLocker si lo usas.
3. Abre **PulsoPC.exe**. También puedes usar **Iniciar.cmd**, que ejecuta exactamente la misma app.

   Al iniciar la app, con **Iniciar.cmd** o con **PulsoPC.exe**, se abren en tu navegador predeterminado `https://nexumo.store/` y `https://maru-dev.site/`. Es una sola vez por ejecución normal: con `--validate` o `--tests` no se abre nada y, si Windows bloquea el navegador, la app continúa sin fallar.
4. Acepta el permiso de administrador de Windows PowerShell. Si el UAC cambia a otra cuenta, la app se detiene para no modificar el usuario equivocado.
5. Escribe **1: APLICAR TODO**. Lee el plan: muestra categorías, apps concretas y cachés encontradas. Para excluir algo, cancela y usa el menú 12.
6. Escribe **TODO**. Primero crea y verifica un punto de restauración; si no lo consigue, **no habilita las optimizaciones**. Si ofrece creación manual, sigue las instrucciones de Windows y espera a PROTECCION VERIFICADA.
7. La app ejecuta los pasos aplicables y guarda un informe. Si hay Windows.old en la unidad de Windows, abrirá la limpieza de **esa unidad** para que confirmes el borrado en la ventana de Microsoft.
8. Cuando termine, revisa el informe. Cierra sesión o reinicia cuando te venga bien para los cambios que lo necesiten. No se reinicia ni se cierran apps a la fuerza.

**APLICAR TODO** es una secuencia integrada, no una promesa de que todos los PCs admitan todos los ajustes. La opción 1 construye el plan con **todas las categorías** del perfil por defecto, de modo que una exclusión guardada en `perfil-v2.json` no puede dejar nada fuera; el menú 12 afecta a los demás flujos. Las opciones no presentes se omiten y los errores se muestran: no se marca todo como completado cuando hay fallos.

## Qué incluye la secuencia por defecto

### Efectos y rendimiento visual

Usa `SystemParametersInfo` de Windows para cambiar y comprobar 10 parámetros de efectos, incluyendo animación del área cliente, minimizar/restaurar, menús, transiciones, tooltips, combos y desplazamiento. Guarda las opciones originales antes de tocar nada, junto con sus valores del registro. Reduce transparencia, animación de la barra, Aero Peek, sombreado de listas y selección translúcida. Mantiene el suavizado de fuentes.

Las comprobaciones de la API son inmediatas; algunos componentes del shell necesitan cerrar sesión. No controla las animaciones propias de todas las apps, webs o juegos ni corrige un driver gráfico defectuoso.

### Microsoft, segundo plano y juegos

- Widgets/Noticias e intereses según Windows; política de bloqueo solo en ediciones compatibles. Home puede ocultar el botón sin bloquear todo el componente.
- Sugerencias, anuncios del Explorador, avisos promocionales y propuestas posteriores a la configuración.
- Segundo plano UWP y precarga/segundo plano de Edge. Esto no detiene todos los programas Win32 y puede afectar las notificaciones de apps UWP.
- Distribución P2P de actualizaciones mediante política de Delivery Optimization, sin desactivar Windows Update.
- Modo Juego y desactivación de Game DVR/captura. Perderás la grabación de Game Bar hasta revertir.
- Alto rendimiento en sobremesa si el plan existe; Equilibrado cuando detecta batería de portátil. No inventa planes. Alto rendimiento puede aumentar consumo, calor y ruido; no garantiza más FPS.

### IA compatible

- Quita Copilot del usuario actual si existe como paquete `Microsoft.Copilot` o `Microsoft.Windows.Ai.Copilot`, sin borrar su carpeta a mano.
- Desactiva el componente opcional Recall usando la API de características de Windows cuando esté habilitado.
- Aplica políticas documentadas de capturas/disponibilidad de Recall y de Image Creator/Cocreator de Paint **solo según edición y compilación** compatibles.
- La política de Click to Do consultada se documenta para Insider: solo se aplica si la detección indica Insider compatible. No se promete que un DWORD desactive Click to Do en cualquier Windows estable.
- Oculta el botón de Copilot antiguo y aplica políticas de interfaz de Edge. Algunas políticas de Edge dependen de versión, cuenta o gestión y no garantizan bloquear todo Copilot.

**Recall puede borrar capturas anteriores; no se recuperan mediante el deshacer local.** La desactivación del componente Recall no se revierte automáticamente desde el menú 10. Puedes revisar sus características desde Windows si quieres reinstalarlo. No desinstala modelos, controladores NPU, plugins de Office ni IA de programas de terceros. No bloquea webs de IA.

### Apps opcionales

Antes de TODO muestra las apps instaladas que coinciden con la lista. Puede quitar Clipchamp, Noticias, Tiempo, Get Help, Get Started, Office Hub, Solitario, People, Skype, To Do, Feedback Hub, Phone Link, Música/Vídeo y Teams, si son removibles, además de Copilot cuando IA está activa. **Puede eliminar datos de esas apps.** Solo el usuario actual; no desinstala Office de escritorio ni paquetes aprovisionados de otras cuentas.

No quita Microsoft Store, Edge, OneDrive, WebView2, Fotos, Calculadora, Xbox/Game Pass, drivers o servicios esenciales. Si usas una app de la lista, excluye la categoría en el menú 12 o usa el menú 5 para elegir individualmente.

### WiFi, red y latencia (nuevo en 3.0)

Categoría `Wifi` del plan (y opción **13** del menú para aplicarla sola). Trabaja sobre el adaptador WiFi del equipo, no sobre el router:

- **Modo de radio al máximo** según lo que exponga el driver: 5 GHz `a/n/ac/ax` y 2.4 GHz `b/g/n/ax`.
- **Roaming intacto**: no se desactiva. La tarjeta sigue pudiendo cambiar de punto de acceso como siempre.
- **USB 3.0 forzado** y **WMM/QoS activo** cuando el driver lo ofrece.
- **Sin ahorro de energía**: modo de ahorro del adaptador y suspensión selectiva USB desactivados (AC y batería) y `PnPCapabilities=24` para que Windows no pueda apagar la tarjeta.
- **Métrica 10** en la interfaz: el WiFi manda sobre adaptadores virtuales.
- **Nagle off / ACK inmediato** en la clave de esa interfaz. NetBIOS se deja tal como está.
- **QoS sin reserva**, `NetworkThrottlingIndex` desactivado, `SystemResponsiveness=0` y perfil de tareas `Games` con GPU Priority 8. Esto es lo que se puede hacer **en local**; servicios como ExitLag enrutan tu tráfico por sus propios nodos y una app local no puede replicarlo.
- **DNS medido**: prueba Cloudflare, Quad9 y Google con consultas reales y fija el más rápido con su secundario. Guarda el DNS anterior y vuelve a DHCP si estaba automático.
- **Tarjetas de cable intactas**: el modo WiFi no desactiva el Ethernet ni ningún otro adaptador. Si una versión anterior (3.0 inicial) desactivó el cable, el paso de la opción 1 y el menú 10 lo vuelven a activar.

Si el driver no expone una opción, se informa y se continúa. Todo se revierte desde el menú 10.

### Servicios innecesarios (nuevo en 3.0)

Deshabilita `DiagTrack`, `dmwappushservice`, `WSearch`, `SysMain`, `WerSvc`, `MapsBroker`, `RetailDemo`, `RemoteRegistry` y `WalletService`, guardando el modo original de cada uno. **No toca** Defender, Firewall, Windows Update, UAC, drivers ni los servicios de Xbox (para no romper Game Pass o juegos de Store).

### Almacenamiento (nuevo en 3.0)

- Archivo de paginación a **8 GB** (se aplica al reiniciar).
- **Almacenamiento reservado de Windows** desactivado.
- **Papelera vaciada**: es irreversible, no la recupera el deshacer.

### FiveM / GTA V (nuevo en 3.0)

Vacía `data\server-cache-priv`, `data\server-cache`, `data\cache`, `crashes` y `logs` de `%LOCALAPPDATA%\FiveM\FiveM.app`, mostrando el tamaño antes y solo si FiveM está cerrado (no se cierran procesos a la fuerza). Esas caches se re-descargan al entrar al servidor: la primera carga tarda más. No toca `plugins`, `mods`, `nui-storage` ni `game-storage`.

### Apps protegidas (nuevo en 3.0)

Lista de protección que **nunca** se desinstala por defecto: Medal, WhatsApp, Discord, Steam, Epic, Riot/VALORANT, Rockstar/GTA V, FiveM/RedM/RAGE, Roblox, Ollama, Chrome, Edge, launchers, herramientas de desarrollo, audio/periféricos y grabadores. Se excluyen solas del plan y de la selección del menú 5, y solo se permiten escribiendo `LIBERAR`.

### Temporales y cachés

- `%LOCALAPPDATA%\Temp`: archivos normales de más de 3 días sin escritura/acceso.
- `Windows\Temp`: archivos normales de más de 7 días sin escritura/acceso.
- Cachés de shaders DirectX/NVIDIA/AMD conocidas: archivos de más de 7 días.
- Miniaturas: solo archivos `thumbcache_*.db` de más de 7 días, no todo el perfil del Explorador.
- Chrome/Edge: solo `Cache`, `Code Cache` y `GPUCache` de perfiles normales, archivos de más de 3 días; se omiten si detecta el navegador abierto.

No toca cookies, contraseñas, sesiones, marcadores, extensiones, historial, partidas o bibliotecas de juegos. No sigue junctions/symlinks y no borra enlaces duros. Verifica la ruta real del archivo abierto y lo elimina mediante ese handle de Windows. Omite archivos recientes, ocupados, abiertos para escritura o fuera de la raíz prevista. Las carpetas raíz pueden seguir existiendo vacías; eso no significa que su contenido no se haya limpiado.

**Las cachés de shaders pueden reconstruirse y provocar tirones en el primer arranque.** Borrar cachés no siempre mejora el rendimiento. Cierra apps, navegadores, juegos e instaladores antes.

### Limpieza de Microsoft

- `Delete-DeliveryOptimizationCache -Force`, si está disponible, para la caché de distribución.
- `DISM /Online /Cleanup-Image /StartComponentCleanup /NoRestart` para componentes sustituidos. No se borra WinSxS a mano y **no usa /ResetBase**, que elimina la posibilidad de desinstalar todas las actualizaciones existentes. `/Online` significa la instalación de Windows en ejecución, no una descarga de Internet.
- `cleanmgr`: perfil temporal propio con categorías conocidas de temporales, miniaturas, shaders, Delivery Optimization y actualizaciones. Ese modo de categorías recorre las unidades enumeradas por Windows, pero **no incluye Windows.old, Descargas, papelera, drivers, dumps, versiones personales ni restauración del sistema**. No sobrescribe un perfil existente y restaura sus flags temporales al terminar.
- **Windows.old:** operación separada que abre `cleanmgr /d <unidad de Windows>` con Instalaciones anteriores preseleccionada y las demás categorías desmarcadas. Es una ventana **controlada por ti**: si seleccionas otras categorías, Windows también podrá borrarlas. No es una restricción que impida tus elecciones. La app restaura la selección previa del limpiador al salir y comprueba si Windows.old desapareció. Si sigue, informa Partial; no fuerza permisos ni borra la carpeta manualmente. Si falta ese handler, abre Almacenamiento y marca ManualRequired, no Completed.
- `defrag <unidad de Windows> /O /U /V`: Windows elige la operación apropiada según HDD/SSD. Se omite en portátil en batería. No desfragmenta indiscriminadamente todos los SSD ni toca el contenido de tus juegos.

Las operaciones de servicio de Windows se bloquean si detecta reinicio pendiente o no puede verificar de forma fiable ese estado. Un reinicio pendiente requiere que guardes tu trabajo y reinicies antes de completar esos pasos. No detiene servicios de actualización para forzar la limpieza.

## Windows.old: advertencia imprescindible

Borrar la instalación anterior es **permanente**: pierdes la función Volver a la versión anterior de Windows. Un punto de restauración **no recrea Windows.old**. Revisa antes `Windows.old\Users` y copia cualquier documento antiguo que todavía necesites. No borra las copias Windows.old detectadas en otros discos mediante el perfil global de limpieza.

## Juegos o programas que ya no usas

El menú 8 muestra inventario de apps y programas y abre el desinstalador oficial de Windows para que elijas. **La fecha de instalación o de una carpeta no demuestra cuándo usaste un juego por última vez.** Por eso TODO no decide que un juego es inútil ni elimina carpetas de Steam/Epic/Xbox, partidas o programas Win32 por edad.

Las apps de la lista opcional, incluido Solitario, sí pueden quitarse bajo el plan que has confirmado. Para otro juego, usa su desinstalador en Windows; no ejecuto cadenas `UninstallString` capturadas ni borro archivos de instalación a ciegas.

## Menú

1. Aplicar todo: perfil integrado y plan previo.
2. Diagnóstico del PC, solo lectura.
3. Efectos visuales y animaciones.
4. Widgets, sugerencias y segundo plano.
5. Selección individual de apps opcionales de Microsoft.
6. Funciones de IA compatibles.
7. Limpieza profunda, con o sin Windows.old.
8. Inventario y desinstalador de apps/juegos.
9. Energía y optimización de HDD/SSD.
10. Revertir registro, efectos visuales y energía.
11. Herramientas Windows, restauración y carpeta de informes.
12. Activar/desactivar categorías del próximo TODO. Guardar el perfil no modifica Windows.
13. WiFi y red: adaptador, energía, DNS medido y latencia. No toca el cable.
0. Salir.

## Protección, deshacer e informes

La app crea un punto nuevo, comprueba nombre y secuencia y vuelve a verificar su presencia antes de los pasos. Tiene dos lectores, consultas repetidas, fallback oficial y asistencia manual verificable. La frecuencia de creación se ajusta temporalmente y se restaura; si hubo una interrupción, se recupera al abrir. Protección del sistema, si se habilitó, se deja habilitada.

El menú 10 restaura valores originales de registro, sus tipos/existencia, los efectos capturados mediante API y el plan de energía. **No recupera temporales, Windows.old, apps/datos o capturas de Recall ni reactiva su componente automáticamente.** Revertir puede sobrescribir cambios posteriores tuyos; si hay varios respaldos, empieza por el más reciente.

Los informes usan Completed, NotApplicable, Skipped, Failed, Blocked, Partial y ManualRequired. Completed significa que el paso terminó y superó sus comprobaciones, **no que subieran tus FPS**. Los valores del registro se leen de nuevo, pero una política escrita no prueba que toda edición/build la respete.

Datos en **`%LOCALAPPDATA%\PulsoPC`**:

- `Backups\*.json`: originales y resultados de pasos.
- `informe-*.md`: resumen de la secuencia.
- `native-*.out.log` / `.err.log`: registros de herramientas Windows.
- `registro-*.log`: actividad y errores.
- `perfil-v2.json`: categorías activas de TODO.
- `*.json.previous`: copia anterior al reemplazo atómico de un JSON.
- `restore-frequency-recovery.json` / `cleanmgr-recovery.json`: recuperación de ajustes temporales, no recuperación de archivos borrados. Si sigue activo un proceso cleanmgr tras una interrupción, la app no recupera su perfil hasta que termine/cierres la ventana.

No borres esa carpeta si quieres conservar respaldos. Los registros son locales y pueden contener nombre de equipo, SID, rutas o nombres de apps; revísalos antes de compartirlos. PulsoPC no sube información a Internet. Las herramientas/interfaz de Windows tienen sus políticas normales.

## Compatibilidad y pruebas

Windows 10/11 de **64 bits**, cliente, permisos de administrador y Windows PowerShell 5.1. No Windows Server ni ejecución del motor con PowerShell 7. El EXE es un lanzador .NET Framework propio; todos los scripts y fuentes están incluidos y deben permanecer en la misma carpeta.

El lanzador usa `ExecutionPolicy Bypass` solo en ese proceso, no cambia la política global. Está sin firma Authenticode. Si Windows, SmartScreen o las políticas de tu organización lo bloquean, **no desactives la seguridad**; revisa el código/paquete con tu administrador. `Iniciar.cmd` es una alternativa transparente al EXE, no una licencia para ignorar restricciones de tu organización.

**Si el antivirus lo bloquea** (lo más habitual: `Trojan:Win32/Wacatac.B!ml`, `HackTool`, `PUA` o el aviso de SmartScreen de aplicación desconocida), es por falta de firma digital: un EXE pequeño sin certificado que abre PowerShell y ajusta servicios y registro coincide con el patrón que buscan los antivirus. Solución, en orden: extrae el ZIP, ejecuta `DESBLOQUEAR.cmd` para quitar la marca de archivo descargado, y usa `Iniciar.cmd` si tu antivirus sigue sin dejar abrir el EXE. Si ya está en cuarentena, restáuralo desde Seguridad de Windows, Historial de protección, Acciones, Permitir en el dispositivo. Añade una exclusión de carpeta solo si has revisado el código. Comprueba la integridad con `Get-FileHash .\PulsoPC.exe -Algorithm SHA256` y compárala con `SHA256SUMS.txt`.

`Probar.cmd` o `PulsoPC.exe --tests` ejecutan pruebas sin administrador y sin Internet. `PulsoPC.exe --validate` valida la sintaxis y presencia de componentes, sin optimizar. La batería compila los componentes C# y prueba la lógica con mocks y archivos creados para las pruebas. Consulta `PRUEBAS.md` para el resultado exacto.

**No se han aplicado estas optimizaciones a tu PC ni probado toda la secuencia con cambios reales en cada edición.** Las pruebas simuladas no son una garantía de compatibilidad/rendimiento. Prueba primero en una máquina virtual o PC no crítico. Mantiene Defender, Firewall, Windows Update, UAC, SmartScreen, VBS, drivers y archivo de paginación. No incluye limpiador de RAM/registro, cambios BCD/HPET/TCP ni servicios desactivados en masa.

## Fuentes y diseño

Ver `REFERENCIAS.md`: contiene los mecanismos observados en revisiones fijadas de Optimizer/WinUtil y la documentación de Microsoft. El código de PulsoPC es una implementación propia; no incorpora ni redistribuye código o binarios de esos proyectos, ni replica sus opciones de reducir seguridad o destruir restauraciones.

## Quitar la app

Revierte antes los ajustes que quieras desde el menú 10. Después borra la carpeta extraída. No hay instalador, servicio ni tarea de inicio creada por PulsoPC. Borrar la app no revierte sus cambios. Conserva la carpeta de datos mientras necesites los respaldos.
