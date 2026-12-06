# PulsoPC 4.0

Optimizador y diagnosticador de Windows 10/11 en español, **sin instalación y sin descargas externas**: usa solo herramientas y APIs del propio Windows (DISM, SFC, cleanmgr, PowerCfg, SystemParametersInfo, CIM/WMI, Visor de eventos, `netsh`, `fsutil`, cmdlets de red y registro). No necesita .NET SDK, Python, Git ni conexión a Internet.

- **Un solo comando:** la opción **1 · APLICAR TODO** ejecuta las categorías activas del perfil guardado. **Ya no ignora las exclusiones del menú 12.**
- **Punto de restauración automático** antes de tocar nada. Si no se puede crear y verificar, la app **no aplica cambios**.
- **Deshacer** desde el menú 10 para registro, efectos, energía, red, servicios, inicio y almacenamiento. La opción 30 permite revertir **un ajuste concreto**.
- **Medición real:** línea base, medición final, repetición de muestras y comparación por mediana y variabilidad. Sin datos suficientes el veredicto es "no concluyente".
- **Motor de decisión** con siete estados: `APLICAR`, `OMITIR`, `MANUAL`, `DIAGNOSTICAR`, `NO COMPATIBLE`, `NO DISPONIBLE` y `BLOQUEADO POR SEGURIDAD`, siempre con motivo.

## Descarga

1. Descarga el repositorio con el botón **Code → Download ZIP**.
2. Extrae **todo** en una carpeta nueva (no ejecutes nada desde dentro del ZIP).
   Si Windows avisa de un archivo desconocido, lee [Si el antivirus o SmartScreen lo bloquean](#si-el-antivirus-o-smartscreen-lo-bloquean).
3. Ejecuta **`Iniciar.cmd`** con doble clic y acepta el aviso de administrador. Es la vía recomendada: un `.bat` normal que abre PowerShell, sin ejecutable compilado.
4. Escribe `1` y luego `TODO`.

`PulsoPC.exe` es opcional: hace lo mismo, con icono propio. Si tu antivirus lo bloquea, usa `Iniciar.cmd`.

## Novedades de 4.0

- **APLICAR TODO respeta el perfil:** muestra exactamente qué se ejecuta, qué está excluido y qué requiere intervención manual. Una categoría excluida no se ejecuta nunca. El plan son **25 pasos automáticos** en 18 categorías; las opciones 22–30 del menú son herramientas sueltas (diagnóstico, BIOS/GPU manual y reversión) y no forman parte de él, cosa que la propia pantalla indica.
- **Corrección de mediciones:** comparación por mediana con tolerancia basada en la variabilidad; nunca declara empeoramiento por una sola muestra ruidosa. La opción 30 detecta correlaciones entre ajustes y empeoramientos y permite revertir un ajuste concreto.
- **Red sin dogmas:** no se aplican TCPNoDelay, TcpAckFrequency ni NetworkThrottlingIndex por suponer una mejora. Primero se mide latencia, jitter, pérdida y DNS; si no hay evidencia, se omite.
- **Servicios con criterio:** SysMain y Windows Search ya no se desactivan en bloque. Se analizan disco, RAM, tipo de equipo y uso, y quedan como decisión manual.
- **Limpieza no destructiva:** la papelera ya no se vacía automáticamente; es una acción aparte con vista previa. Cada caché muestra ruta, tamaño, propietario, riesgo y si es recuperable.
- **Pagefile sin valores universales:** se decide con RAM y espacio libre; por defecto no se toca.
- **Módulos nuevos:** procesos y servicios avanzados, salud de Windows (DISM/SFC/eventos), NVIDIA/AMD/Intel, BIOS/UEFI + RAM + SSD, gaming y red avanzada, limpieza profunda, ocho perfiles inteligentes y correlación/benchmark.

## Qué hace cada opción

| Opción | Módulo | Qué hace |
|---|---|---|
| 1 | Plan TODO | Ejecuta las categorías activas del perfil, con protección y reanudación. |
| 2 | Diagnóstico | Solo lectura: métricas y comparación con el diagnóstico anterior. |
| 3–9 | Ajustes clásicos | Efectos, Widgets, apps opcionales, IA, limpieza, desinstalador, energía. |
| 10 | Deshacer | Restaura registro, efectos, energía, red, servicios, inicio y almacenamiento. |
| 11 | Herramientas | Restauración, herramientas de Windows y carpeta de informes. |
| 12 | Perfil | Activa/desactiva categorías del plan. **Ahora sí se respeta en la opción 1.** |
| 13 | WiFi y red | Adaptador, energía y DNS **medido**: solo cambia si la mejora es clara. |
| 14 | Windows limpio | Sugerencias, anuncios, historial y tareas de telemetría. |
| 15 | Inventario + motor | Hardware, perfil profundo y decisiones con los siete estados. |
| 16 | Rendimiento | Línea base de CPU, RAM, disco, GPU, arranque y temperatura ACPI. |
| 17 | Controladores | Dispositivos con error, gravedad y enlace oficial del fabricante. |
| 18 | Red | Adaptadores, IP, DNS, latencia, pérdida y resolución. |
| 19 | Inicio | Clasifica y desactiva solo lo PRESCINDIBLE, con reversión. |
| 20 | DPC/ISR | Detecta WPR, WPA y LatencyMon y explica el procedimiento. |
| 21 | Comparación | Compara con la línea base; exige datos suficientes. |
| **22** | **Procesos avanzados** | Procesos, svchost, servicios de terceros, tareas, apps UWP, firmas y clasificación ESENCIAL→DESCONOCIDO. |
| **23** | **Salud de Windows** | DISM CheckHealth, Defender, discos, errores de los últimos 7 días y reparación SFC/DISM con confirmación. |
| **24** | **NVIDIA / AMD / Intel** | GPU, driver, software oficial, guías por perfil y preferencias por aplicación. Nada de registro inventado. |
| **25** | **BIOS/UEFI, RAM y SSD** | Diagnóstico de placa, guía concreta para XMP/EXPO, ReBAR, PBO; RAM y pagefile; SMART, TRIM y firmware. |
| **26** | **Gaming** | Perfil GAMING/EQUILIBRADO/TRABAJO/BAJO CONSUMO, pantalla, HAGS (manual), captura y avisos honestos sobre FPS. |
| **27** | **Red avanzada** | Propiedades del adaptador, calidad medida (min/media/máx/jitter/pérdida) y decisión de DNS/TCP con evidencia. |
| **28** | **Limpieza profunda** | Vista previa con riesgo y recuperabilidad, papelera confirmada y funciones de Windows sin usar. |
| **29** | **Perfiles inteligentes** | Ocho perfiles ajustados al hardware y propuestas de automatización por fabricante. |
| **30** | **Correlación y reversión** | Mide 3 veces, detecta correlaciones con empeoramientos y revierte un ajuste concreto. |

## Decisiones que no se automatizan

Se muestran como `MANUAL` con instrucciones exactas y nunca se simulan:

- BIOS/UEFI: XMP/DOCP/EXPO, Resizable BAR, PBO, Curve Optimizer, PL1/PL2, SMT, CPPC, ventiladores.
- Paneles de GPU: modo de energía, baja latencia, G-SYNC/FreeSync, caché de sombreadores, perfiles por juego.
- Overclock, undervolt, voltajes, límites de potencia y flasheo de BIOS: **bloqueados por seguridad**.
- Secure Boot, TPM, Defender, firewall y Windows Update: **bloqueados por seguridad**.
- Instalación de drivers, firmware o software de fabricante.
- FPS y frametime: no se miden ni se estiman sin una herramienta compatible.

## Seguridad y alcance

- No desactiva Defender, Firewall, Windows Update, UAC, VBS ni SmartScreen.
- No desactiva ninguna tarjeta de red.
- No termina procesos a la fuerza ni cierra aplicaciones.
- No borra documentos, partidas, bibliotecas ni contraseñas.
- No vacía la papelera sin confirmación ni borra `Windows.old` fuera de su flujo con confirmación nativa.
- Los pasos se informan como `Completed`, `Skipped`, `Failed`, `Blocked`, `Partial`, `ManualRequired` o `NotApplicable`: **Completed significa que la operación terminó bien, no que suban los FPS**.
- Un punto de restauración **no** recupera archivos borrados, `Windows.old`, datos de apps ni capturas de Recall.
- Las correlaciones se presentan como correlación, nunca como causa demostrada.

Datos locales en `%LOCALAPPDATA%\PulsoPC` (respaldos, informes y registros). Nada se envía a Internet.

## Si el antivirus o SmartScreen lo bloquean

PulsoPC no lleva firma digital comercial. Sin firma, un `.exe` pequeño que abre PowerShell y cambia servicios y registro encaja con el patrón que los antivirus usan para detectar programas maliciosos (`Trojan:Win32/Wacatac.B!ml`, `HackTool`, `PUA` o "SmartScreen impidió el inicio").

El código es público y está completo en este repositorio: puedes leer cada línea antes de ejecutarlo.

### Qué hacer, en orden

1. **Extrae todo el ZIP** en una carpeta. Nunca lo ejecutes desde dentro del ZIP.
2. Ejecuta **`DESBLOQUEAR.cmd`**: quita la marca de "archivo descargado de Internet".
3. Si sale **"Windows protegió tu PC"**, pulsa **Más información → Ejecutar de todas formas**.
4. Si Defender ya lo puso en cuarentena: **Seguridad de Windows → Protección antivirus → Historial de protección → Acciones → Permitir en el dispositivo**.
5. Si tu antivirus sigue bloqueando el `.exe`, usa **`Iniciar.cmd`**.
6. Solo si has revisado el código, añade una **exclusión de carpeta**. Nunca desactives la protección en tiempo real.

### Comprobar que el archivo es el oficial

```powershell
Get-FileHash .\PulsoPC.exe -Algorithm SHA256
```

Debe coincidir con la línea de `PulsoPC.exe` en `SHA256SUMS.txt`.

### Ayuda a que deje de marcarse

Reporta el falso positivo en https://www.microsoft.com/en-us/wdsi/filesubmission indicando `PulsoPC.exe`.

## Requisitos

- Windows 10/11 de 64 bits (cliente, no Server).
- Windows PowerShell 5.1 (incluido en Windows). PowerShell 7 no es compatible.
- Permisos de administrador para los cambios; los diagnósticos funcionan sin elevar en su mayoría.
- Sin conexión a Internet para todas las funciones.

## Desarrollo

```
PulsoPC.ps1           motor, menú, protección, respaldos, deshacer, resumen inicial
Integrado.ps1         plan TODO, alcance del perfil, limpieza nativa y reversión
Extras-v3.ps1         WiFi/red, servicios con criterio, almacenamiento y apps protegidas
Inventario.ps1        hardware, firmware y software (solo lectura)
Motor.ps1             perfil de hardware, perfil profundo, decisiones y estado de fases
Debloat.ps1           Windows limpio: notificaciones, anuncios y tareas
Rendimiento.ps1       métricas, línea base, comparación y detección DPC/ISR
Controladores.ps1     dispositivos con error, gravedad y enlaces oficiales
Red.ps1               adaptadores, DNS, latencia, pérdida y resolución
Inicio.ps1            elementos de inicio y desactivación reversible
Procesos.ps1          procesos, svchost, servicios, tareas, UWP y clasificación
Salud.ps1             DISM/SFC, Defender, estabilidad y análisis de eventos
Fabricantes.ps1       NVIDIA, AMD e Intel: detección, guías y perfiles por aplicación
Plataforma.ps1        BIOS/UEFI, RAM, pagefile, SSD/NVMe y TRIM
Gaming.ps1            perfil de juego, pantalla, red avanzada y decisiones TCP/DNS
Limpieza.ps1          limpieza profunda con vista previa y funciones sin usar
Perfiles.ps1          ocho perfiles inteligentes y automatización por hardware
Correlacion.ps1       medición múltiple, correlación y reversión selectiva
Lanzador.cs           lanzador C# del .exe (usa icono.ico)
EfectosWindows.cs     puente a SystemParametersInfo
LimpiezaSegura.cs     borrado seguro de archivos temporales
Pruebas.ps1           batería de pruebas (127 casos, sin tocar el equipo)
```

Arquitectura, fases y límites reales: `ARQUITECTURA.md`.

Pruebas: `Probar.cmd` o `PulsoPC.exe --tests` (no requieren administrador ni Internet).
Validación de sintaxis: `PulsoPC.exe --validate`.

## Licencia

MIT. Consulta `LICENSE.txt`.
