# PulsoPC 4.0: diagnóstico avanzado y optimización basada en mediciones, sin descargas externas

Esta versión añade el motor de siete estados, análisis de procesos y servicios, herramientas de Microsoft, módulos de NVIDIA/AMD/Intel, BIOS/UEFI, RAM, SSD, gaming, red medida, limpieza con vista previa, perfiles inteligentes y correlación con reversión selectiva, además de todo lo que ya existía. No descarga Optimizer, WinUtil, scripts, presets ni ejecutables de Internet. No necesita Git, Python, Visual Studio o .NET SDK.

Si ya conocías la 3.3: **APLICAR TODO ahora respeta el perfil del menú 12**, la red ya no aplica ajustes TCP universales, SysMain y Windows Search no se desactivan solos, la papelera no se vacía automáticamente y el pagefile no se fija a 8 GB.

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

**APLICAR TODO** es una secuencia integrada, no una promesa de que todos los PCs admitan todos los ajustes. Desde 4.0 la opción 1 usa **el perfil guardado del menú 12**: antes de pedir `TODO` muestra tres listas separadas (lo que se ejecuta, lo que está excluido y lo que requiere intervención manual), la cobertura exacta (25 pasos automáticos en las 18 categorías) y **no ejecuta una categoría excluida**.

El menú tiene 30 opciones, pero no todas son «aplicar»: las **22–30** son herramientas sueltas (análisis de procesos, salud, paneles de GPU, BIOS, gaming, limpieza con vista previa, perfiles y reversión) y la propia opción 1 dice por qué no se ejecutan solas. Metidos en `APLICAR TODO` solo entran sus equivalentes automáticos y reversibles: servicios prescindibles, caches, DISM de componentes, TRIM, Modo Juego, WiFi medido y las mediciones inicial y final. Las opciones no presentes se omiten y los errores se muestran: no se marca todo como completado cuando hay fallos.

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
- **Sin métrica forzada**: la interfaz se deja como está salvo que exista un problema medido. Forzar la métrica puede enviar tráfico por el adaptador equivocado.
- **Sin ajustes TCP universales (corregido en 4.0)**: `TCPNoDelay`, `TcpAckFrequency`, `NetworkThrottlingIndex` y `SystemResponsiveness` ya no se aplican por suponer una mejora. Se mide la puerta de enlace (mínimo, media, máximo, jitter y pérdida): con pérdida o jitter alto se diagnostica la señal o el router; si no hay problema, se omite. Nagle/ACK queda como acción manual y explícita, con su original guardado.
- **QoS y prioridad de juegos**: solo se informan. No se fuerza una reserva de ancho de banda ni un perfil de tareas sin evidencia. Servicios como ExitLag enrutan tu tráfico por sus propios nodos y una app local no puede replicarlo.
- **DNS medido y comparado**: prueba Cloudflare, Quad9 y Google con consultas reales y mide el DNS actual. Solo lo cambia si el actual tarda más de 80 ms y el mejor mejora más del 30%; si ya resuelve bien, lo deja. Guarda el DNS anterior y vuelve a DHCP si estaba automático.
- **Tarjetas de cable intactas**: el modo WiFi no desactiva el Ethernet ni ningún otro adaptador. Si una versión anterior (3.0 inicial) desactivó el cable, el paso de la opción 1 y el menú 10 lo vuelven a activar.

Si el driver no expone una opción, se informa y se continúa. Todo se revierte desde el menú 10.

### Servicios: decisión según hardware (corregido en 4.0)

El plan automático solo deshabilita `DiagTrack`, `dmwappushservice`, `WerSvc`, `MapsBroker`, `RetailDemo`, `RemoteRegistry` y `WalletService`, guardando el modo original de cada uno. **`SysMain` y `WSearch` ya no se desactivan en bloque**: con HDD se omiten porque aportan caché e índice; con SSD quedan como decisión manual en la opción 22, con el disco y la RAM a la vista. **No toca** Defender, Firewall, Windows Update, UAC, drivers ni los servicios de Xbox (para no romper Game Pass o juegos de Store). La opción 22 permite elegir caso por caso y revertir cada servicio.

### Almacenamiento (corregido en 4.0)

- **Archivo de paginación**: no se aplica un tamaño fijo universal. Se decide con RAM, espacio libre y configuración actual; por defecto no se toca y se explica el motivo.
- **Almacenamiento reservado de Windows** desactivado (reversible).
- **Papelera**: ya **no se vacía automáticamente**. Es una acción aparte, con tamaño y confirmación, en la opción 28. Sigue siendo irreversible.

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
2. Diagnóstico del PC, solo lectura: guarda la medición y la compara con la anterior (RAM y disco libres, servicios, procesos e inicio).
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
14. Windows limpio: sugerencias, anuncios, historial de actividad, búsqueda web y tareas de telemetría, con informe propio.
15. Inventario de hardware y recomendaciones: CPU, GPU, RAM, placa/BIOS, discos con SMART, red, dispositivos con error y qué se va a aplicar, omitir o dejar como propuesta manual.
16. Diagnóstico de rendimiento: mide CPU, RAM, discos, GPU y arranque cuando Windows lo permite, y guarda una línea base para comparar después. Cada dato indica si está medido, no disponible o no compatible.
17. Diagnóstico de controladores: dispositivos con error, código de Windows, gravedad, versión y enlace oficial del fabricante. No descarga ni instala controladores.
18. Diagnóstico de red: estado y velocidad de los adaptadores, IP, DNS, latencia, pérdida de paquetes y resolución. No cambia DNS, MTU ni parámetros TCP.
19. Análisis del inicio de Windows: clasifica elementos de registro y tareas en ESENCIAL, RECOMENDADO, OPCIONAL, PRESCINDIBLE o DESCONOCIDO. Solo desactiva prescindibles, guardando el original para el menú 10.
20. Diagnóstico avanzado DPC/ISR: detecta si WPR, WPA o LatencyMon están instalados y explica el procedimiento y sus fuentes oficiales. No descarga nada ni inventa mediciones.
21. Comparación de rendimiento antes/después: repite la medición y compara con la línea base. Solo declara mejora si dos o más métricas mejoran y ninguna empeora.
22. Procesos, servicios, tareas y apps UWP en segundo plano: clasificación ESENCIAL/RECOMENDADO/OPCIONAL/PRESCINDIBLE/DESCONOCIDO, firmas, consumo y desactivación reversible solo de lo prescindible.
23. Herramientas Microsoft y salud del sistema: DISM CheckHealth, Defender, discos, errores de los últimos 7 días (BSOD, WHEA, disco, gráficos) y reparación SFC/DISM con confirmación.
24. Fabricantes: NVIDIA, AMD e Intel. Detecta GPU, driver, VRAM y software oficial; guías por perfil y preferencias por aplicación. No escribe registro inventado ni instala drivers.
25. BIOS/UEFI, RAM y SSD/NVMe: diagnóstico de placa y guía concreta para XMP/EXPO, Resizable BAR, PBO, SMT, Secure Boot y TPM; RAM/pagefile; SMART, TRIM y firmware.
26. Gaming: perfil GAMING/EQUILIBRADO/TRABAJO/BAJO CONSUMO, pantalla, captura y avisos honestos. No promete FPS ni desactiva seguridad.
27. Red avanzada: propiedades del adaptador, latencia, jitter, pérdida y DNS medido; decisión TCP con evidencia, sin ajustes universales.
28. Limpieza profunda y funciones de Windows sin usar: vista previa con ruta, tamaño, propietario, riesgo y recuperabilidad; papelera con confirmación.
29. Perfiles inteligentes y automatización por hardware: ocho perfiles y propuestas por fabricante, aplicando solo lo compatible.
30. Correlación, benchmark y reversión selectiva: tres muestras, mediana y variabilidad, correlaciones con empeoramientos y reversión de un ajuste concreto.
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
- `diagnostico-*.json`: mediciones de la opción 2 para comparar antes y después de optimizar.
- `INVENTARIO-*.json`: último inventario de hardware y software de la opción 15.
- `RENDIMIENTO-BASE.json` y `RENDIMIENTO-*.json`: línea base y mediciones de las opciones 16 y 21.
- `CONTROLADORES-*.json`, `RED-*.json` e `INICIO-*.json`: informes de las opciones 17, 18 y 19.
- `WINDOWS_DEBLOAT_REPORT.txt`: informe del módulo Windows limpio con valores originales y reversión.
- `estado-fases.json`: pasos completados, para continuar una ejecución interrumpida tras reiniciar.
- `Tareas\*.xml`: copia de las tareas programadas antes de deshabilitarlas.
- `*.json.previous`: copia anterior al reemplazo atómico de un JSON.
- `restore-frequency-recovery.json` / `cleanmgr-recovery.json`: recuperación de ajustes temporales, no recuperación de archivos borrados. Si sigue activo un proceso cleanmgr tras una interrupción, la app no recupera su perfil hasta que termine/cierres la ventana.

No borres esa carpeta si quieres conservar respaldos. Los registros son locales y pueden contener nombre de equipo, SID, rutas o nombres de apps; revísalos antes de compartirlos. PulsoPC no sube información a Internet. Las herramientas/interfaz de Windows tienen sus políticas normales.

## Compatibilidad y pruebas

Windows 10/11 de **64 bits**, cliente, permisos de administrador y Windows PowerShell 5.1. No Windows Server ni ejecución del motor con PowerShell 7. El EXE es un lanzador .NET Framework propio; todos los scripts y fuentes están incluidos y deben permanecer en la misma carpeta.

El lanzador usa `ExecutionPolicy Bypass` solo en ese proceso, no cambia la política global. Está sin firma Authenticode. Si Windows, SmartScreen o las políticas de tu organización lo bloquean, **no desactives la seguridad**; revisa el código/paquete con tu administrador. `Iniciar.cmd` es una alternativa transparente al EXE, no una licencia para ignorar restricciones de tu organización.

**Si el antivirus lo bloquea** (lo más habitual: `Trojan:Win32/Wacatac.B!ml`, `HackTool`, `PUA` o el aviso de SmartScreen de aplicación desconocida), es por falta de firma digital: un EXE pequeño sin certificado que abre PowerShell y ajusta servicios y registro coincide con el patrón que buscan los antivirus. Solución, en orden: extrae el ZIP, ejecuta `DESBLOQUEAR.cmd` para quitar la marca de archivo descargado, y usa `Iniciar.cmd` si tu antivirus sigue sin dejar abrir el EXE. Si ya está en cuarentena, restáuralo desde Seguridad de Windows, Historial de protección, Acciones, Permitir en el dispositivo. Añade una exclusión de carpeta solo si has revisado el código. Comprueba la integridad con `Get-FileHash .\PulsoPC.exe -Algorithm SHA256` y compárala con `SHA256SUMS.txt`.

`Probar.cmd` o `PulsoPC.exe --tests` ejecutan pruebas sin administrador y sin Internet. `PulsoPC.exe --validate` valida la sintaxis y presencia de componentes, sin optimizar. La batería compila los componentes C# y prueba la lógica con mocks y archivos creados para las pruebas. Consulta `PRUEBAS.md` para el resultado exacto.

El diagnóstico de rendimiento, el de controladores y el de inicio se han ejecutado una vez en este PC real en modo de solo lectura para comprobar que miden lo que dicen; el análisis de red se ha ejecutado con pings reales. Ninguna de esas lecturas cambia Windows. Las pruebas automáticas sustituyen las fuentes por dobles para que la batería no dependa del equipo donde se ejecute ni haga esperas de red.

**No se han aplicado estas optimizaciones a tu PC ni probado toda la secuencia con cambios reales en cada edición.** Las pruebas simuladas no son una garantía de compatibilidad/rendimiento. Prueba primero en una máquina virtual o PC no crítico. Mantiene Defender, Firewall, Windows Update, UAC, SmartScreen, VBS, drivers y archivo de paginación. No incluye limpiador de RAM/registro, cambios BCD/HPET/TCP ni servicios desactivados en masa.

## Fuentes y diseño

Ver `REFERENCIAS.md`: contiene los mecanismos observados en revisiones fijadas de Optimizer/WinUtil y la documentación de Microsoft. El código de PulsoPC es una implementación propia; no incorpora ni redistribuye código o binarios de esos proyectos, ni replica sus opciones de reducir seguridad o destruir restauraciones.

## Quitar la app

Revierte antes los ajustes que quieras desde el menú 10. Después borra la carpeta extraída. No hay instalador, servicio ni tarea de inicio creada por PulsoPC. Borrar la app no revierte sus cambios. Conserva la carpeta de datos mientras necesites los respaldos.
