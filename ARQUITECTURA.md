# Arquitectura de PulsoPC 4.0

PulsoPC sigue siendo un `.cmd` + Windows PowerShell 5.1, sin instalador, sin dependencias y sin descargas.
La version 4.0 anade ocho modulos (`Procesos`, `Salud`, `Fabricantes`, `Plataforma`, `Gaming`, `Limpieza`, `Perfiles`,
`Correlacion`), el motor de siete estados, el perfil profundo, la medicion multiple y la reversion selectiva; no
sustituye nada de lo que ya funcionaba.

## Modulos

| Archivo | Funcion | Cambia el sistema |
|---|---|---|
| `Iniciar.cmd` / `PulsoPC.exe` | Lanzador con permisos de administrador | No |
| `PulsoPC.ps1` | Motor, menu, proteccion, respaldos, deshacer, diagnostico | Solo con proteccion |
| `Integrado.ps1` | Plan TODO, pasos, limpieza nativa, informes | Solo con proteccion |
| `Extras-v3.ps1` | WiFi, servicios, almacenamiento, apps protegidas | Solo con proteccion |
| `Inventario.ps1` | Hardware, firmware y software; solo lectura | No |
| `Motor.ps1` | Perfil de hardware, decisiones, herramientas, estado de fases | No |
| `Debloat.ps1` | Windows limpio: notificaciones, anuncios, tareas | Solo con proteccion |
| `Rendimiento.ps1` | Medicion de rendimiento, linea base, comparacion y DPC/ISR | No |
| `Controladores.ps1` | Dispositivos con error, gravedad y enlaces oficiales | No |
| `Red.ps1` | Adaptadores, DNS, latencia, perdida y resolucion | No |
| `Inicio.ps1` | Elementos de inicio, clasificacion y desactivacion reversible | Solo lo que el usuario confirme |
| `Procesos.ps1` | Procesos, svchost, servicios, tareas, UWP, firmas y clasificacion | Solo servicios PRESCINDIBLE confirmados |
| `Salud.ps1` | DISM/SFC, Defender, discos y analisis de eventos | Solo la reparacion confirmada |
| `Fabricantes.ps1` | NVIDIA/AMD/Intel: deteccion, guias y preferencias | No |
| `Plataforma.ps1` | BIOS/UEFI, RAM, pagefile, SSD/NVMe y TRIM | Solo TRIM confirmado |
| `Gaming.ps1` | Perfil de juego, pantalla y red medida | Solo lo que el usuario confirme |
| `Limpieza.ps1` | Limpieza con vista previa y funciones sin usar | Solo lo confirmado |
| `Perfiles.ps1` | Ocho perfiles inteligentes y automatizacion | Via plan con proteccion |
| `Correlacion.ps1` | Medicion multiple, correlacion y reversion selectiva | Solo la reversion pedida |
| `LimpiezaSegura.cs` | Borrado por handle de Windows | Solo al limpiar |
| `EfectosWindows.cs` | Puente a `SystemParametersInfo` | Solo con proteccion |
| `Pruebas.ps1` | 127 pruebas sin tocar el equipo | No |

Todos los modulos se cargan en el mismo proceso y comparten `$script:Session`, `$script:Settings` y `$script:Inventario`.
No hay procesos independientes que puedan aplicar configuraciones contradictorias.

## Flujo de una ejecucion

1. **Inventario** (`Get-Inventario`): CPU, GPU, RAM, placa/BIOS, discos, red, dispositivos con error.
2. **Perfil** (`Get-HardwareProfile`): AMD/Intel, NVIDIA/AMD/Intel, portatil o sobremesa, SSD/NVMe/HDD, WiFi, RAM, modo UEFI.
3. **Decisiones** (`Get-Recommendations`): cada categoria recibe `Aplicar`, `Omitir` o `Manual` con su motivo.
   Las categorias que dependen de hardware que no existe se marcan `Omitir`; lo que no se puede automatizar con seguridad
   (BIOS, PBO/EXPO, voltajes, PL1/PL2, paneles de GPU) se marca `Manual` y queda como propuesta.
   Desde 4.0 cada decision usa uno de siete valores: `APLICAR`, `OMITIR`, `MANUAL`, `DIAGNOSTICAR`, `NO COMPATIBLE`,
   `NO DISPONIBLE` o `BLOQUEADO POR SEGURIDAD`, siempre con su motivo. `DIAGNOSTICAR` significa que faltan mediciones:
   no se toca nada hasta tenerlas. `NO COMPATIBLE` indica hardware o version que no admite la funcion; `NO DISPONIBLE`
   un sensor o herramienta ausente; `BLOQUEADO POR SEGURIDAD` lo que nunca se automatiza (Secure Boot, TPM, Defender,
   voltajes, overclock).
3.1. **Perfil profundo** (`Get-DeepProfile`, opcion 15): anade nucleos/hilos, generacion, VRAM, canales y frecuencia de
   RAM, chipset, BIOS, SMART, TRIM, red, energia, temperatura y software de fabricante. `Get-AutoDecisions` produce el
   plan con los siete estados.
4. **Proteccion**: un unico punto de restauracion verificado; si no se puede verificar, no se aplica nada.
   Cada fase conserva ademas su propio respaldo de valores originales en `%LOCALAPPDATA%\PulsoPC\Backups`.
5. **Pasos**: `Get-IntegratedSteps` construye la lista ordenada y `Invoke-PlanStep` la ejecuta mostrando `[n/total]` y segundos.
6. **Reversion**: el menu 10 restaura registro, efectos, energia, red, servicios, almacenamiento, tareas exportadas y valores de inicio.

Si el perfil tiene la categoria `Diagnostics` activa (lo esta por defecto), el plan mide una linea base al empezar
(`RENDIMIENTO-BASE.json`), repite la medicion al final y escribe el veredicto; ademas guarda el informe final de
controladores e inicio. Sin datos medidos en las dos mediciones no se declara ninguna mejora. Las pruebas largas
(pings, DPC/ISR) quedan fuera del plan y solo se ejecutan cuando el usuario abre las opciones 18 y 20.

## Reanudar tras un reinicio

`estado-fases.json` guarda que pasos terminaron (`Completed`, `NotApplicable`, `Skipped`) y si la ejecucion quedo pendiente.
Al volver a abrir la opcion 1, si el estado es de este equipo y esta pendiente, se ofrece **CONTINUAR**: se omiten los pasos
ya completados y se siguen los demas. Un FALLO no se marca como completado, asi que se reintenta.

Limite real: los pasos con ventana propia de Microsoft (por ejemplo cleanmgr o Windows.old) no pueden continuar solos
dentro de una ventana que ya se cerro; si el usuario cancela, el paso se informa como `Partial` o `ManualRequired`.

## Windows limpio (debloat)

`Debloat.ps1` aplica 11 ajustes de registro y deshabilita 6 tareas de telemetria, todo por la misma via reversible:

- Sugerencias de aplicaciones y de Configuracion, datos de Spotlight y superposicion de la pantalla de bloqueo.
- Recomendaciones y avisos de cuenta del menu Inicio.
- Boton de chat de la barra de tareas (oculta el acceso, no desinstala Teams).
- Resultados web en la busqueda del Inicio (la busqueda local sigue funcionando).
- Historial de actividad: publicar y subir actividades.

Lo que **no** se toca a proposito: `ToastEnabled` global, Defender, Firewall, Windows Update, UAC, Microsoft Store,
RPC, Plug and Play, drivers, servicios de Xbox y el propio componente de notificaciones del sistema. Ocultar un icono no
se presenta como desinstalar nada.

Antes de deshabilitar una tarea se exporta su XML a `%LOCALAPPDATA%\PulsoPC\Tareas`; el deshacer la vuelve a dejar como estaba.
El resultado se escribe en **`WINDOWS_DEBLOAT_REPORT.txt`** con valor original, valor nuevo, motivo, estado y reversion.

## Diagnostico de rendimiento (`Rendimiento.ps1`)

`Get-RendimientoSnapshot` mide, cuando Windows lo permite: uso y frecuencia de CPU, RAM usada/disponible/comprometida,
actividad y tiempo de respuesta del disco, espacio libre, uso y VRAM de GPU, duracion del arranque y temperatura ACPI.
Cada metrica guarda `Value`, `Unit`, `Status` y si un valor mayor o menor es mejor:

- `medido`: el contador respondio y el valor es real.
- `no disponible`: la clase o el contador existen pero no devolvieron dato.
- `no compatible`: la fuente no existe en este equipo (por ejemplo temperatura ACPI en sobremesa).
- `aprox`: valor derivado, nunca presentado como medicion exacta.

`Save-Rendimiento -Baseline` guarda `RENDIMIENTO-BASE.json`. `Compare-Rendimiento` solo compara metricas con valor real
en las dos mediciones y aplica umbrales por metrica. Veredictos posibles: `Mejora verificada` (dos o mas metricas
mejoran y ninguna empeora), `Empeoramiento medible`, `Sin cambios medibles` y `Resultado no concluyente`.
Una sola metrica mejorada **no** se anuncia como mejora.

El diagnostico DPC/ISR (`Get-DpcToolStatus`, opcion 20) solo detecta si WPR, WPA y LatencyMon estan instalados y
explica el procedimiento y las fuentes oficiales. No descarga, no instala y no simula mediciones.

## Controladores y dispositivos (`Controladores.ps1`)

`Get-DriverReport` lee `Win32_PnPEntity` (dispositivos con `ConfigManagerErrorCode`) y `Win32_PnPSignedDriver`.
Traduce el codigo de error de Windows, asigna gravedad (`Alta`, `Media`, `Baja`) y enlaza al fabricante solo cuando el
`VEN_` del identificador es conocido (NVIDIA, AMD, Intel, Realtek, Broadcom, Qualcomm, MediaTek). Sin `VEN_` conocido
no se inventa un enlace. Informe en `CONTROLADORES-<fecha>.json`. No descarga, instala, actualiza ni desinstala nada.

## Red (`Red.ps1`)

`Get-RedReport` mide estado y velocidad de los adaptadores, IP y puerta de enlace, servidores DNS, latencia de la puerta
de enlace y de Internet, perdida de paquetes, resolucion DNS y contadores de error. `Get-RedAssessment` solo propone algo
cuando hay un problema medido (perdida, DNS lento, adaptador caido) y explica el motivo; no cambia DNS, MTU ni TCP.

## Inicio de Windows (`Inicio.ps1`)

`Get-StartupItems` lee claves Run/RunOnce (HKLM, WOW6432Node y HKCU) y tareas con disparador de inicio de sesion;
los servicios automaticos solo se listan para analisis. `Get-StartupClass` clasifica cada elemento como `ESENCIAL`,
`RECOMENDADO`, `OPCIONAL`, `PRESCINDIBLE` o `DESCONOCIDO`. Solo se pueden desactivar los `PRESCINDIBLE` de registro o
tarea: se guarda el valor original en la sesion (`Startup`) y el menu 10 lo recrea; el deshacer comprueba que el valor
volvio. `DESCONOCIDO` y los servicios no se tocan nunca desde este modulo.

## Modulos de 4.0: decision por evidencia

- **`Procesos.ps1` (22):** agrupa servicios por `svchost`, detecta servicios de terceros, tareas activas, apps UWP con acceso en segundo plano y firmas. Clasifica por reglas cerradas; lo que no reconoce queda `DESCONOCIDO` y no se toca. Solo desactiva servicios `PRESCINDIBLE`, guardando modo original, motivo y reversion.
- **`Salud.ps1` (23):** `DISM /CheckHealth` se interpreta con `Get-IntegrityDecision` (espanol o ingles) y nunca se asume sano. Los eventos se agrupan por categoria (BSOD, WHEA, disco, graficos, servicios, aplicaciones, energia); un evento aislado se presenta como aislado. La reparacion `RestoreHealth` + `SFC /scannow` exige administrador y confirmacion.
- **`Fabricantes.ps1` (24):** detecta GPU por `Win32_VideoController` y software oficial por carpeta y lista de programas. Las recomendaciones de panel salen de una tabla de ajustes documentados con cinco perfiles; se guardan como preferencias (`PERFILES-GPU.json`) y se aplican a mano. No hay escritura de registro inventado.
- **`Plataforma.ps1` (25):** `Get-BiosReport` reune placa, BIOS, UEFI, Secure Boot, TPM, chipset (solo si un dispositivo lo identifica) y RAM. `Get-BiosGuide` genera valores actuales y recomendados con riesgo y restauracion; indica que los nombres de menu varian. `Get-PagefileDecision` no aplica tamanos universales. `Get-StorageRecommendations` propone TRIM y avisa de salud, desgaste, temperatura, firmware y espacio.
- **`Gaming.ps1` (26 y 27):** decide Modo Juego, captura y energia; conserva Game DVR si detecta grabadores; deja HAGS, G-SYNC/FreeSync y perfiles por juego como `MANUAL`. En red, `Measure-RedQuality` obtiene minimo/media/maximo/jitter/perdida y `Get-DnsDecision`/`Get-TcpTweakDecision` deciden con evidencia.
- **`Limpieza.ps1` (28):** define objetivos con propietario, riesgo y recuperabilidad; la vista previa precede a cualquier borrado y usa `LimpiezaSegura.cs`. La papelera es un flujo aparte. Tambien enumera componentes de Windows sin usar con su estado real.
- **`Perfiles.ps1` (29):** ocho perfiles como conjuntos de categorias. `Get-ProfileCompatibility` elimina lo inviable (WiFi sin adaptador) y avisa de lo delicado (maximo rendimiento en portatil, servicios en HDD). `Get-AutomationProposal` separa lo automatizable de lo que requiere el panel del fabricante o la BIOS.
- **`Correlacion.ps1` (30):** `Get-MultiSampleSnapshot` toma de 1 a 10 muestras. `Get-PerfStats` resume media, mediana, minimo, maximo, desviacion y variabilidad. `Compare-MetricStats` exige que la diferencia supere el umbral, la desviacion de las muestras y el 2% del valor inicial. `Get-CorrelationRows` relaciona empeoramientos con ajustes y lo etiqueta como correlacion. `Undo-Adjustment` revierte un unico ajuste verificado.

## Medicion multiple y correlacion

La comparacion simple (opcion 21) usa una medicion antes y otra despues. La opcion 30 anade tres muestras por defecto y compara medianas, porque una media con una sola muestra ruidosa produce conclusiones falsas. La tolerancia efectiva es:

    max(umbral_de_la_metrica, desviacion_antes + desviacion_despues, 2% de la mediana inicial)

Si la diferencia no supera esa tolerancia, el veredicto es `no concluyente`, no `empeora`. Cuando hay empeoramiento, la app lista los ajustes aplicados en la misma epoca, pero **no afirma causalidad**: un proceso de fondo, una actualizacion o la temperatura pueden explicarlo. La reversion individual restaura el original del respaldo que contiene ese ajuste y verifica el valor leido, sin tocar los demas.

## Limites de 4.0

- No existe API oficial y documentada para escribir los ajustes de los paneles NVIDIA/AMD/Intel, ni para modificar variables UEFI de forma generica: por eso son `MANUAL` con guia.
- No se descargan drivers, firmware, BIOS ni utilidades; solo se detectan y se enlazan fuentes oficiales.
- FPS y frametime no se miden sin una herramienta compatible; no se estiman.
- `Get-PhysicalDisk`/SMART puede no estar disponible en algunos equipos; se informa como `no disponible`.
- La deteccion de chipset depende de que Windows enumere un dispositivo con el nombre del chipset; si no, se dice `no consultable`.
- La correlacion es estadistica descriptiva, no un experimento controlado.

## Herramientas externas

PulsoPC **detecta** Autoruns, Process Explorer/Monitor, RAMMap, TCPView, System Informer, HWiNFO, CPU-Z, GPU-Z,
CrystalDiskInfo, LatencyMon, WizTree y Process Lasso, y dice cuales faltan. No las descarga ni las ejecuta: la aplicacion
no hace peticiones de red y una prueba estatica lo comprueba en cada bateria. Instalar software de terceros es decision
del usuario y, si se instala, sus datos se revisan a mano.

## Lo que no es automatizable (y por eso no se simula)

- **BIOS/UEFI**: no existe API universal. XMP/EXPO, Resizable BAR, Above 4G, CPPC, PBO y limites de potencia se proponen,
  nunca se escriben. Nada de SPI, voltajes ni Secure Boot/TPM.
- **Overclock y undervolt**: mismo motivo; se documentan como recomendacion.
- **Controladores y firmware**: no se descargan ni instalan; se detectan versiones y dispositivos con error.
- **Reparaciones destructivas**: `chkdsk` reparador, formateo o borrado de particiones no se ejecutan.

## Datos en `%LOCALAPPDATA%\PulsoPC`

| Archivo | Contenido |
|---|---|
| `Backups\*.json` | Originales, pasos, tareas y resultados de cada sesion |
| `informe-*.md` | Resumen de la secuencia con estados reales |
| `INVENTARIO-*.json` | Ultimo inventario completo |
| `RENDIMIENTO-BASE.json` | Linea base de rendimiento para comparar |
| `RENDIMIENTO-*.json` | Cada medicion de rendimiento |
| `CONTROLADORES-*.json` | Informe de dispositivos y controladores |
| `RED-*.json` | Informe de red medido |
| `INICIO-*.json` | Analisis de elementos de inicio |
| `diagnostico-*.json` | Mediciones de la opcion 2 para comparar antes/despues |
| `WINDOWS_DEBLOAT_REPORT.txt` | Informe del modulo Windows limpio |
| `estado-fases.json` | Pasos completados y ejecucion pendiente |
| `Tareas\*.xml` | Copia de las tareas programadas modificadas |
| `registro-*.log` | Actividad y errores |

## Anadir un ajuste nuevo

1. Anade la entrada a `$script:Settings` (o `$script:ExtraSettings` / `$script:DebloatSettings`) con `Path`, `Name`, `Kind` y `Value`.
2. Usa `Set-SavedSetting` (verifica valor y guarda el original antes de escribir).
3. Si el ajuste depende de hardware, decidelo en `Get-Recommendations` y anade una prueba en `Pruebas.ps1`.
4. Actualiza `CAMBIOS.md` y `PRUEBAS.md`.

## Pruebas

`Probar.cmd` o `PulsoPC.exe --tests`: 127 casos con mocks, sin administrador y sin Internet. Los pasos que hablan con el
equipo real (WiFi, servicios, almacenamiento, tareas) se sustituyen por dobles; las pruebas no cambian el Windows donde se ejecutan.
`PulsoPC.exe --validate` comprueba sintaxis de todos los modulos.
