# Cambios de 2.0 a 3.0

> **Correccion: el WiFi solo mejora, no desactiva nada.** La 3.0 inicial desactivaba las tarjetas Ethernet fisicas, fijaba el roaming en Disable y apagaba NetBIOS. Se eliminaron las tres cosas: ahora el paso del cable solo REACTIVA lo que desactivo esa version, el roaming se deja como esta para que la tarjeta pueda cambiar de punto de acceso y NetBIOS no se toca (compartir archivos e impresoras en red local sigue funcionando). El resto (radio al maximo, USB 3.0, energia, DNS medido, metrica, Nagle, QoS y perfil Games) se mantiene.

- Nuevo modulo `Extras-v3.ps1` con las optimizaciones aplicadas a mano en este PC, ahora integradas y reversibles desde el menu 10.
- **WiFi y red (opcion 13 y categoria del plan TODO):** modo de radio al maximo (5 GHz a/n/ac/ax, 2.4 GHz b/g/n/ax), USB 3.0 forzado, WMM/QoS activo, ahorro de energia del adaptador y suspension selectiva USB desactivados, `PnPCapabilities=24` para que Windows no apague la tarjeta, metrica 10 para que el WiFi mande sobre adaptadores virtuales, Nagle/ACK inmediato por interfaz, QoS sin reserva, `NetworkThrottlingIndex` fuera, `SystemResponsiveness=0` y perfil de tareas `Games` con GPU Priority 8 (lo mas cercano a ExitLag que se puede hacer en local: ExitLag enruta trafico por sus nodos y eso no lo puede hacer una app local).
- **DNS medido, no adivinado:** prueba Cloudflare, Quad9 y Google con `Resolve-DnsName` y fija el mas rapido con su secundario; guarda el DNS original y restaura DHCP si estaba automatico.
- **Ethernet intacta:** el modo WiFi no desactiva ninguna tarjeta de red. El paso `Cable Ethernet restaurado` solo vuelve a activar las que desactivo la 3.0 inicial (solo fisicas, nunca virtuales) y no hace nada si no hay ninguna registrada.
- **Servicios innecesarios:** DiagTrack, dmwappushservice, WSearch, SysMain, WerSvc, MapsBroker, RetailDemo, RemoteRegistry y WalletService a Deshabilitado, guardando el modo original. Los servicios de Xbox, Defender, Firewall, Windows Update, UAC y drivers NO se tocan.
- **Almacenamiento:** pagefile a 8 GB, almacenamiento reservado de Windows desactivado y papelera vaciada (esta ultima es irreversible y se avisa).
- **FiveM/GTA V:** vacia `data\server-cache-priv`, `data\server-cache`, `data\cache`, `crashes` y `logs`, solo si FiveM esta cerrado, mostrando tamano antes de hacerlo. Se re-descarga al entrar al servidor.
- **Lista de apps protegidas:** Medal, WhatsApp, Discord, Steam, Epic, Riot/VALORANT, Rockstar/GTA V, FiveM/RedM/RAGE, Roblox, Ollama, Chrome, Edge, launchers, herramientas de desarrollo, audio/perifericos y grabadores no se pueden desinstalar. Se excluyen solas y solo se permiten escribiendo `LIBERAR`.
- **Punto de restauracion automatico:** la opcion 1 crea y verifica el punto antes de cualquier cambio; si no lo consigue, bloquea todo. No se ha relajado esa garantia.
- Todos los ajustes nuevos se guardan en la sesion (`Extras`) y se revierten desde el menu 10, salvo papelera y caches borradas, que no se recuperan.
- **Icono propio del ejecutable:** `icono.ico` multirresolucion (16, 24, 32, 48, 64, 128 y 256 px) con fondo degradado teal y una linea de pulso; `Lanzador.cs` recompilado con `-win32icon`, version 3.0.0.0 y `ProductName` PulsoPC. Esquinas transparentes (fondo real, sin halo blanco) y trazo del pulso en blanco. Se incluyen `icono.png` (1024 px con alfa) y `icono-src.png` (original sin recortar, por si quieres regenerarlo).
- **Apertura de webs al arrancar:** al iniciar la app, con `Iniciar.cmd` o con `PulsoPC.exe`, se abren `https://nexumo.store/` y `https://maru-dev.site/` en el navegador predeterminado, una vez por ejecucion normal. Se hace desde `PulsoPC.ps1` (`Open-AuthorSites`) y no desde el EXE, para que tambien funcione con `Iniciar.cmd`; el relanzamiento elevado por UAC no las abre otra vez y con `--validate` o `--tests` no se abre nada. Si Windows bloquea el navegador, el fallo se ignora y la app sigue.
- **Opcion 1 = TODO:** `Invoke-AllInOne` construye el plan con el perfil completo por defecto, asi que ya no depende de `perfil-v2.json` y no puede quedarse una categoria fuera por una exclusion guardada. El menu 12 sigue afectando al resto de flujos.
- Pruebas: 81/81 correctas. Los pasos nuevos degradan a `Skipped` cuando el entorno no expone CIM, registro o adaptador, en vez de abortar la secuencia.

# Cambios de 1.0.1 a 2.0

- Eliminado el hub de descargas de Optimizer/OptimizerNXT/WinUtil. La app no consulta GitHub ni descarga código al ejecutarse.
- Añadida opción 1 APLICAR TODO con previsualización, consentimiento TODO, creación de protección previa y secuencia integrada.
- Lanzador EXE propio, además de CMD; no se empaquetan binarios de otros optimizadores. Su fuente C# está incluida.
- Efectos y animaciones mediante SystemParametersInfo, comprobados por lectura de la API, además de registro. Originales de API/registro guardados antes de cambiar; deshacer de API primero y registro al final.
- Ampliados Widgets, sugerencias, promociones, segundo plano UWP/Edge, distribución P2P y juegos sin captura.
- Copilot, Recall y funciones de Paint/IA con condiciones de edición/versión. Los cambios que pueden solicitar reinicio se ejecutan al final para no bloquear la limpieza anterior de la propia secuencia.
- Temporales del usuario y Windows; cachés DirectX/NVIDIA/AMD, miniaturas y caches específicas de Chrome/Edge con navegador cerrado. Selección por edad/patrón, no barrido de perfiles ni partidas.
- Integración nativa de DISM, cleanmgr, Delete-DeliveryOptimizationCache, PowerCfg y optimización adecuada de unidad HDD/SSD.
- Windows.old separado del perfil global: se abre la UI de limpieza de la unidad de Windows con selección inicial de instalaciones anteriores y confirmación del usuario. Se verifica si la carpeta desapareció; no se fuerza su eliminación ni se borran copias de otros discos en el perfil global.
- Perfiles temporales de cleanmgr respaldados y ligados a la invocación; no ejecuta números de perfil ajenos ni selecciona Descargas/papelera/dumps.
- Guardas de reinicio pendiente, errores de lectura conservadores y recuperación de flags tras interrupciones.
- Perfil configurable en opción 12 e informes por pasos con resultados reales o limitaciones explícitas.
- Inventario de apps/juegos y desinstalador de Windows. No infiere último uso por fechas de carpetas ni borra bibliotecas a mano.

Las pruebas siguen siendo simulaciones de cambios de sistema y operaciones sobre archivos creados para las pruebas. No se ha ejecutado APLICAR TODO con cambios reales en el PC del usuario.
