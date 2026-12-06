# Verificacion de PulsoPC 4.0

Resultado: **128/128 correctas, 0 fallos**.
Windows PowerShell 5.1.26100.10068. Fecha de la ultima ejecucion: 2026-12-06 (bateria 4.0).

## Realizado

- Sintaxis y carga de los scripts con Windows PowerShell 5.1, incluidos los cuatro modulos de 3.3 (`Rendimiento.ps1`, `Controladores.ps1`, `Red.ps1`, `Inicio.ps1`) y los ocho de 4.0 (`Procesos.ps1`, `Salud.ps1`, `Fabricantes.ps1`, `Plataforma.ps1`, `Gaming.ps1`, `Limpieza.ps1`, `Perfiles.ps1`, `Correlacion.ps1`), ademas del diagnostico DPC/ISR.
- 27 casos nuevos de 4.0 (incluye comprobar que el alcance de APLICAR TODO nombra las 9 opciones que no ejecuta): alcance del plan y perfil guardado, plan de servicios por disco/RAM, clasificacion de servicios y procesos, lectura de DISM, analisis de eventos, pagefile sin tamano universal, DNS comparado, TCP sin ajustes universales, estadisticas y comparacion por mediana con variabilidad, correlacion (no causalidad), reversion de un solo ajuste, guia de BIOS, RAM, almacenamiento, perfiles de GPU, gaming, ocho perfiles inteligentes, compatibilidad por hardware, perfil profundo con siete estados y funciones de Windows sin usar.
- Compilacion de EfectosWindows.cs sin ejecutar sus setters reales.
- Compilacion del lanzador PulsoPC.exe y ejecucion real de --validate, con codigo de salida 0 y sin optimizaciones.
- Compilacion y pruebas reales del limpiador por handles sobre archivos CREADOS PARA LAS PRUEBAS: normales, recientes/ocupados, junctions y enlaces duros.
- Registro, puntos de restauracion, energia, servicios, paquetes, IA, comandos de Windows y limpieza Windows.old mediante mocks. NO se modificaron esos elementos reales de Windows.
- Secuencia TODO, guardas de proteccion, originales antes de modificar, reversion, perfiles propios de cleanmgr, categorias excluidas, cancelacion, errores, reinicio pendiente/no verificable, informes y Recall al final para no bloquear la limpieza anterior. El plan incluye ahora la linea base y la medicion final dentro de la categoria `Diagnostics`.
- Revision estatica de integracion, UI y limpieza. La UI de Windows.old se describe como controlada por el usuario, no como restriccion de sus casillas.
- Los pasos que hablan con el equipo real (adaptador WiFi, energia del adaptador, DNS, `netsh`, servicios, pagefile y papelera) se ejecutan con dobles en las pruebas: no se llama a `Set-Service`, `Set-NetAdapterAdvancedProperty`, `netsh` ni `Clear-RecycleBin` reales.
- Inventario, rendimiento, controladores e inicio ejecutados una vez en este PC real en modo de solo lectura (Ryzen 5 5600X, RTX 3060, 2x8 GB DDR4, KIOXIA NVMe, ROG STRIX B550-F): 10 de 12 metricas de rendimiento medidas (RAM, CPU, discos y GPU), arranque `no disponible` y temperatura ACPI `no compatible`; 1 dispositivo con error (Intel I225-V, gravedad baja); 102 elementos de inicio (92 desconocidos, 0 prescindibles). No se cambio nada.
- Analisis de red ejecutado con pings reales en ese mismo equipo: puerta de enlace 2,2 ms, 0 % de perdida, resolucion DNS 49 ms. El veredicto fue `OMITIR`: sin problemas medibles. No se modifico ningun adaptador ni DNS.
- Deteccion DPC/ISR real: WPR presente en `C:\WINDOWS\System32\wpr.exe`; WPA y LatencyMon no detectados. No se genero ninguna traza ni se simulo ninguna medicion.
- El modulo Windows limpio, las tareas programadas, las decisiones y el estado de fases se prueban con mocks: ningun ajuste, tarea ni clave real se modifico durante la bateria. El deshacer de inicio se prueba sobre una clave de registro falsa.
- La comparacion antes/despues se prueba con metricas sinteticas: iguales, una sola mejorada, dos mejoradas, una empeorada y metricas no disponibles. Se comprueba que un dato no disponible no se compara como cero y que una sola mejora no se declara "Mejora verificada".

## No realizado

**No se ha ejecutado TODO con cambios reales en el PC del usuario**, ni un ciclo real de crear/restaurar punto, desinstalacion real, desactivacion real de IA, purga real Windows.old, DISM/defrag reales, benchmarks/FPS o compatibilidad en cada edicion Windows. Tampoco se ha capturado una traza real con WPR/WPA, ni ejecutado LatencyMon, ni actualizado ningun controlador. Las pruebas no garantizan una mejora ni sustituyen la prueba inicial en VM/PC no critico.

En 4.0 tampoco se ha probado con hardware real: no se han abierto los paneles de NVIDIA, AMD o Intel, no se ha entrado en ninguna BIOS, no se ha cambiado XMP/EXPO ni Resizable BAR, no se ha ejecutado una reparacion DISM/SFC real y no se ha aplicado ningun perfil de juego. Las guias de BIOS y de paneles son recomendaciones de configuracion, no una verificacion de que esa placa o ese monitor concreto las admita. Las correlaciones se calculan sobre ajustes registrados, no sobre un experimento controlado: por eso se presentan como correlacion.

PulsoPC.exe es un lanzador propio de 6144 bytes, sin firma Authenticode. No incluye ejecutables de terceros. El codigo fuente y todos los componentes se empaquetan para inspeccion.

## Casos

1. PASS: Missing protection blocks modifications
2. PASS: Cancelled protection changes nothing
3. PASS: New restore point is verified and frequency absent stays absent
4. PASS: Existing restore frequency is preserved exactly
5. PASS: Checkpoint failure blocks session and restores frequency
6. PASS: Missing new checkpoint is not silently accepted
7. PASS: Enable failure restores bootstrap state
8. PASS: Disappeared checkpoint blocks later writes
9. PASS: Cross-user checkpoint cannot authorize changes
10. PASS: Original registry value is persisted before modification
11. PASS: Reapplying does not replace the original baseline
12. PASS: Existing key is not recreated or unrelated values changed
13. PASS: New value can be reverted to absence
14. PASS: String registry type and value are restored
15. PASS: Binary and multistring original values survive JSON roundtrip
16. PASS: Failed registry write retains a pending original
17. PASS: Unknown and bootstrap settings cannot be applied as tweaks
18. PASS: Invalid power GUID is rejected before any native command
19. PASS: Battery-powered laptop blocks high performance
20. PASS: Power plan original is captured before changing
21. PASS: Optional apps whitelist preserves essential apps and games
22. PASS: Invalid app selection does not remove anything
23. PASS: Selected app removal is journaled and verified
24. PASS: Rollback restores original and invalidates active baseline
25. PASS: Interrupted checkpoint recovers original frequency first
26. PASS: Temp preview includes only old normal files
27. PASS: Temp traversal ignores a junction to another folder
28. PASS: Temp root itself cannot be a junction
29. PASS: App batch stops if checkpoint disappears after first removal
30. PASS: Atomic journal replacement keeps valid previous JSON
31. PASS: Native cleaner deletes old normal file through its handle
32. PASS: Native cleaner preserves recent and concurrently written files
33. PASS: Native cleaner rejects candidate through an outside junction
34. PASS: Native cleaner rejects hardlinked temporary files
35. PASS: Delayed point is polled instead of immediately rejected
36. PASS: Secondary reader verifies point when primary reader fails
37. PASS: Primary reader works when direct CIM reader fails
38. PASS: Both failed readers block before changing protection settings
39. PASS: Official Checkpoint-Computer fallback is verified
40. PASS: Success without a visible point stays blocked and saves diagnostics
41. PASS: Manual freshly created point must match the requested name
42. PASS: Manual cancellation does not unlock changes
43. PASS: Old or unrelated checkpoint is never used as protection
44. PASS: Successful CIM begin is paired with matching end event
45. PASS: Failed CIM end event invokes the verified official fallback
46. PASS: Startup recovery precedes the menu (static guard)
47. PASS: Production app contains no downloader or remote execution
48. PASS: Native effects component compiles without calling its setters
49. PASS: Profile defaults and saved exclusions are honored
50. PASS: Nonboolean profile settings are rejected
51. PASS: Cancelled Apply All does not create protection or modify anything
52. PASS: Apply All creates protection then runs integrated native plan
53. PASS: Failed protection blocks every Apply All operation
54. PASS: All visual originals are saved before API writes
55. PASS: Visual rollback restores exact API states and registry mask last
56. PASS: Failed visual setter retains recoverable pending originals
57. PASS: Cleanmgr excludes personal files, recycle bin and diagnostics
58. PASS: Cleanmgr keeps existing profiles intact and restores its flags
59. PASS: Cleanmgr failure restores temporary registry profile in finally
60. PASS: Remaining Windows.old is reported Partial, never force deleted
61. PASS: Pending reboot blocks DISM and Windows.old cleanup
62. PASS: Native DISM command has no ResetBase and cannot run arbitrary commands
63. PASS: Drive optimization skips a laptop on battery
64. PASS: Delivery cache uses Windows cmdlet with protection
65. PASS: AI policies are gated by edition, build and Insider support
66. PASS: Recall is disabled through optional-feature API without reboot
67. PASS: Integrated app list includes Copilot but preserves Store and games
68. PASS: Cache cleanup deletes only approved pattern in test folder
69. PASS: Running browser cache is skipped without killing process
70. PASS: Failed native step is reported and later independent steps can run
71. PASS: Lost restore point aborts remaining plan and still saves report
72. PASS: Global cleanmgr refuses Windows.old and any unowned profile
73. PASS: Windows.old is scoped to system-drive Windows UI and checked afterwards
74. PASS: Windows.old UI restores exact prior selection flags even after cancellation
75. PASS: Native servicing boundary repeats pending-reboot guard
76. PASS: Pending-reboot detector includes file rename and computer rename markers
77. PASS: Interrupted cleanup profile is not recovered while cleanmgr is active
78. PASS: Unverifiable reboot registry state fails closed
79. PASS: Cleanup boundary rejects mismatched IDs and injected unsafe categories
80. PASS: Recall that requests reboot runs after all servicing cleanup
81. PASS: Unrestorable original registry types are not overwritten
82. PASS: Performance comparison is honest without evidence
83. PASS: Unavailable performance data is never compared as zero
84. PASS: Hardware matrix covers AMD, Intel, GPU vendors, laptops and disks
85. PASS: Driver severity and vendor links are evidence based
86. PASS: Network assessment proposes only with measured evidence
87. PASS: Startup classification protects essential and unknown items
88. PASS: Startup disable is journaled, verified and reverted
89. PASS: Startup disable rejects non-disposable and service items
90. PASS: DPC/ISR tools are detected, never simulated
91. PASS: Previous menu options are preserved
92. PASS: Debloat applies only the allowlist and writes the report
93. PASS: Debloat never touches global notifications, security or services
94. PASS: Debloat scheduled task is exported, disabled and reverted
95. PASS: Resume state skips steps completed before a reboot
96. PASS: Hardware profile and decisions fit a laptop without WiFi
97. PASS: New modules contain no downloader or remote execution
98. PASS: Live WiFi, service and storage steps are simulated, never applied
99. PASS: Pagefile is written on the Windows drive, not a fixed C:
100. PASS: Registry writes are verified by value, not only by presence
101. PASS: Before/after diagnostics compare only shared metrics
102. PASS: Version 4.0.0 is declared and every module loads
103. PASS: New menu options 22 to 30 are present without removing older ones
104. PASS: New modules contain no downloader or remote execution
105. PASS: APLICAR TODO honours the saved profile exclusions
106. PASS: Plan scope lists runs, exclusions and manual work separately
107. PASS: Plan scope names every menu option that APLICAR TODO does not run
108. PASS: Service plan never disables SysMain or Windows Search on an HDD
109. PASS: Service plan makes SysMain and Search manual on an SSD with enough RAM
110. PASS: Service and process classification never guesses in favour of disabling
111. PASS: Integrity decision reads DISM output instead of assuming
112. PASS: Event analysis does not call one event a defective component
113. PASS: Pagefile decision never applies a fixed universal size
114. PASS: DNS is not changed when it already resolves well
115. PASS: Universal TCP tweaks are omitted and packet loss is diagnosed
116. PASS: Performance statistics use median and variability
117. PASS: Metric comparison needs more than noise to declare a worsening
118. PASS: Correlations are presented as correlation, not as proven cause
119. PASS: A single adjustment can be reverted without touching the rest
120. PASS: BIOS guide uses measured RAM speed and never claims to write UEFI
121. PASS: RAM recommendations detect XMP off and never clean memory
122. PASS: Storage recommendations protect data and reactivate only TRIM
123. PASS: GPU profiles differ per use and stay manual
124. PASS: Gaming decisions protect security and keep capture when recording exists
125. PASS: Smart profiles exist and only enable their own categories
126. PASS: Profile compatibility removes WiFi and warns about laptops
127. PASS: Deep profile and seven-state decisions cover unavailable hardware
128. PASS: Unused Windows features never include Store, Defender or Update

## Reproducir

Extrae todo el ZIP. Probar.cmd o PulsoPC.exe --tests ejecutan la bateria sin administrador y sin Internet; producen resultado.json en una carpeta temporal. PulsoPC.exe --validate comprueba sintaxis/presencia de fuentes.
