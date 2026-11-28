# PulsoPC 3.0

Optimizador de Windows 10/11 en español, **sin instalación y sin descargas externas**: usa solo herramientas y APIs del propio Windows (DISM, cleanmgr, PowerCfg, SystemParametersInfo, PowerCfg, `netsh`, cmdlets de red y registro). No necesita .NET SDK, Python, Git ni conexión a Internet para funcionar.

- **Un solo comando:** la opción **1 · APLICAR TODO** ejecuta todas las categorías de una vez.
- **Punto de restauración automático** antes de tocar nada. Si no se puede crear y verificar, la app **no aplica cambios**.
- **Deshacer** desde el menú 10 para los ajustes de registro, efectos visuales, plan de energía, red, servicios y almacenamiento.

## Descarga

1. Descarga el repositorio (botón **Code → Download ZIP**) o el archivo `PulsoPC-v3.0-Windows.zip`.
2. Extrae **todo** en una carpeta nueva (no ejecutes nada desde dentro del ZIP).
3. Ejecuta `PulsoPC.exe` y acepta el aviso de administrador.
4. Escribe `1` y luego `TODO`.

Al abrir `PulsoPC.exe` se abre también el sitio del proyecto en el navegador.

## Qué hace

| Categoría | Resumen |
|---|---|
| Efectos y animaciones | Desactiva animaciones y transparencia por API de Windows, guardando los originales. |
| Widgets y sugerencias | Quita Widgets/Noticias, anuncios, sugerencias y propuestas de configuración. |
| Segundo plano | Apps UWP y precarga de Edge; P2P de actualizaciones limitado a la red local. |
| Modo Juego | Activa Game Mode y desactiva la captura en segundo plano de Game Bar. |
| **WiFi y red** | Modo de radio al máximo, roaming fijo, USB 3.0, sin ahorro de energía, métrica preferente, NetBIOS y Nagle off, QoS sin reserva, perfil `Games` de alta prioridad, **DNS medido y fijado al más rápido**, y tarjetas de cable desactivadas. |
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
- No mata procesos ni cierra aplicaciones a la fuerza.
- No borra documentos, partidas, bibliotecas de juegos ni contraseñas.
- Los pasos se informan como `Completed`, `Skipped`, `Failed`, `Blocked`, `Partial` o `ManualRequired`: **Completed significa que la operación terminó bien, no que suban los FPS**.
- Un punto de restauración **no** recupera archivos borrados, `Windows.old`, datos de apps ni capturas de Recall.

Datos locales en `%LOCALAPPDATA%\PulsoPC` (respaldos, informes y registros). Nada se envía a Internet.

## Requisitos

- Windows 10/11 de 64 bits (cliente, no Server).
- Windows PowerShell 5.1 (incluido en Windows).
- Permisos de administrador.
- Windows puede mostrar SmartScreen porque el ejecutable no está firmado. El código fuente completo (`PulsoPC.ps1`, `Integrado.ps1`, `Extras-v3.ps1`, `Lanzador.cs`) está en el repositorio para revisarlo.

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
