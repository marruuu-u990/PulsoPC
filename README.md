# PulsoPC 3.0

Optimizador de Windows 10/11 en español, **sin instalación y sin descargas externas**: usa solo herramientas y APIs del propio Windows (DISM, cleanmgr, PowerCfg, SystemParametersInfo, PowerCfg, `netsh`, cmdlets de red y registro). No necesita .NET SDK, Python, Git ni conexión a Internet para funcionar.

- **Un solo comando:** la opción **1 · APLICAR TODO** ejecuta todas las categorías de una vez.
- **Punto de restauración automático** antes de tocar nada. Si no se puede crear y verificar, la app **no aplica cambios**.
- **Deshacer** desde el menú 10 para los ajustes de registro, efectos visuales, plan de energía, red, servicios y almacenamiento.

## Descarga

1. Descarga el repositorio con el botón **Code → Download ZIP**.
2. Extrae **todo** en una carpeta nueva (no ejecutes nada desde dentro del ZIP).
   Si Windows avisa de un archivo desconocido, lee [Si el antivirus o SmartScreen lo bloquean](#si-el-antivirus-o-smartscreen-lo-bloquean).
3. Ejecuta **`Iniciar.cmd`** con doble clic y acepta el aviso de administrador. Es la vía recomendada: un `.bat` normal que abre PowerShell, sin ejecutable compilado, así que no aparece el aviso de SmartScreen.
4. Escribe `1` y luego `TODO`.

`PulsoPC.exe` es opcional: hace lo mismo, con icono propio y abriendo el sitio del proyecto. Si tu antivirus lo bloquea, usa `Iniciar.cmd` y ya está.

## Qué hace

| Categoría | Resumen |
|---|---|
| Efectos y animaciones | Desactiva animaciones y transparencia por API de Windows, guardando los originales. |
| Widgets y sugerencias | Quita Widgets/Noticias, anuncios, sugerencias y propuestas de configuración. |
| Segundo plano | Apps UWP y precarga de Edge; P2P de actualizaciones limitado a la red local. |
| Modo Juego | Activa Game Mode y desactiva la captura en segundo plano de Game Bar. |
| **WiFi y red** | Modo de radio al máximo, USB 3.0, sin ahorro de energía del adaptador, métrica preferente, Nagle off, QoS sin reserva, perfil `Games` de alta prioridad y **DNS medido y fijado al más rápido**. Solo mejoras: no desactiva roaming, NetBIOS, el adaptador ni ninguna otra función de red. No toca las tarjetas de cable: el Ethernet sigue funcionando. |
| **Servicios** | Deshabilita telemetría, indexado, SysMain, informes de error, mapas, demo, registro remoto y cartera. Nunca Defender, Firewall, Windows Update, UAC ni drivers. |
| **Almacenamiento** | Pagefile a 8 GB, almacenamiento reservado desactivado y papelera vaciada. |
| **FiveM / GTA V** | Vacía las cachés de servidores, crashes y logs (se re-descargan al entrar). |
| Apps opcionales | Quita apps de Microsoft de una lista permitida, con **lista de protección** para lo que no se debe tocar. |
| Limpieza de Windows | Temporales, cachés de shaders y navegadores, Delivery Optimization, `cleanmgr` y `DISM /StartComponentCleanup`. |
| Energía y unidad | Plan de energía según equipo y optimización de HDD/SSD por Windows. |
| IA compatible | Desactiva Copilot/Recall/Paint según edición y compilación, sin tocar IA de terceros. |

## Apps protegidas

Estas no se desinstalan nunca por defecto (solo escribiendo `LIBERAR`): Medal, WhatsApp, Discord, Steam, Epic, Riot/VALORANT, Rockstar/GTA V, FiveM/RedM/RAGE, Roblox, Ollama, Chrome, Edge, launchers, herramientas de desarrollo, audio/periféricos y grabadores.

## Seguridad y alcance

- No desactiva Defender, Firewall, Windows Update, UAC, VBS ni SmartScreen.
- No desactiva ninguna tarjeta de red (ni WiFi ni Ethernet). Si una versión anterior desactivó el cable, la opción 1 la vuelve a activar.
- No mata procesos ni cierra aplicaciones a la fuerza.
- No borra documentos, partidas, bibliotecas de juegos ni contraseñas.
- Los pasos se informan como `Completed`, `Skipped`, `Failed`, `Blocked`, `Partial` o `ManualRequired`: **Completed significa que la operación terminó bien, no que suban los FPS**.
- Un punto de restauración **no** recupera archivos borrados, `Windows.old`, datos de apps ni capturas de Recall.

Datos locales en `%LOCALAPPDATA%\PulsoPC` (respaldos, informes y registros). Nada se envía a Internet.

## Si el antivirus o SmartScreen lo bloquean

PulsoPC no lleva firma digital comercial (un certificado de firma de código cuesta cientos de euros al año). Sin firma, un `.exe` pequeño que abre PowerShell y cambia servicios y registro encaja con el patrón que los antivirus usan para detectar programas maliciosos. Los avisos habituales son `Trojan:Win32/Wacatac.B!ml`, `HackTool`, `PUA` o "SmartScreen impidió el inicio de una aplicación desconocida".

El código es público y está completo en este repositorio: puedes leer cada línea antes de ejecutarlo.

### Qué hacer, en orden

1. **Extrae todo el ZIP** en una carpeta. Nunca lo ejecutes desde dentro del ZIP.
2. Ejecuta **`DESBLOQUEAR.cmd`**. Quita la marca de "archivo descargado de Internet" a todos los archivos de la carpeta y con eso desaparecen la mayoría de avisos de SmartScreen.
3. Si sale **"Windows protegió tu PC"**, pulsa **Más información → Ejecutar de todas formas**.
4. Si Defender ya lo puso en cuarentena: **Seguridad de Windows → Protección antivirus y contra amenazas → Historial de protección → Acciones → Permitir en el dispositivo**.
5. Si tu antivirus sigue bloqueando el `.exe`, quédate con **`Iniciar.cmd`**: hace exactamente lo mismo sin ejecutable compilado y casi ningún antivirus lo marca.
6. Solo si has revisado el código, añade una **exclusión de carpeta** en tu antivirus. Nunca desactives la protección en tiempo real.

### Comprobar que el archivo es el oficial

```powershell
Get-FileHash .\PulsoPC.exe -Algorithm SHA256
```

El resultado debe coincidir con la línea de `PulsoPC.exe` en `SHA256SUMS.txt`. Si no coincide, no lo ejecutes: no es el archivo publicado aquí.

### Ayuda a que deje de marcarse

Reporta el falso positivo a Microsoft en https://www.microsoft.com/en-us/wdsi/filesubmission indicando el archivo `PulsoPC.exe` y que se detecta incorrectamente como amenaza. Cuantos más reportes lleguen, antes deja Defender de marcarlo.

## Requisitos

- Windows 10/11 de 64 bits (cliente, no Server).
- Windows PowerShell 5.1 (incluido en Windows).
- Permisos de administrador.
- El ejecutable no está firmado, así que SmartScreen o tu antivirus pueden avisar. Mira la sección **Si el antivirus o SmartScreen lo bloquean**: el código fuente completo (`PulsoPC.ps1`, `Integrado.ps1`, `Extras-v3.ps1`, `Lanzador.cs`) está aquí para revisarlo.

## Desarrollo

```
PulsoPC.ps1           motor y menú
Integrado.ps1         plan TODO EN UNO, limpieza nativa y reversión
Extras-v3.ps1         WiFi/red, servicios, almacenamiento y apps protegidas
Lanzador.cs           lanzador C# del .exe (usa el icono icono.ico)
EfectosWindows.cs     puente a SystemParametersInfo
LimpiezaSegura.cs     borrado seguro de archivos temporales
Pruebas.ps1           batería de pruebas (81 casos, sin tocar el equipo)
```

Pruebas: `Probar.cmd` o `PulsoPC.exe --tests` (no requieren administrador ni Internet).
Validación de sintaxis: `PulsoPC.exe --validate`.

## Licencia

MIT. Consulta `LICENSE.txt`.
