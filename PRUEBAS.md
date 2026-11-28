# Verificacion de PulsoPC 2.0

Resultado: **81/81 correctas, 0 fallos**.
Windows PowerShell 5.1.26100.9818. Fecha: 2026-11-11T15:26:50.2508226+01:00.

## Realizado

- Sintaxis y carga de los scripts con Windows PowerShell 5.1.
- Compilacion de EfectosWindows.cs sin ejecutar sus setters reales.
- Compilacion del lanzador PulsoPC.exe y ejecucion real de --validate, con codigo de salida 0 y sin optimizaciones.
- Compilacion y pruebas reales del limpiador por handles sobre archivos CREADOS PARA LAS PRUEBAS: normales, recientes/ocupados, junctions y enlaces duros.
- Registro, puntos de restauracion, energia, servicios, paquetes, IA, comandos de Windows y limpieza Windows.old mediante mocks. NO se modificaron esos elementos reales de Windows.
- Secuencia TODO, guardas de proteccion, originales antes de modificar, reversion, perfiles propios de cleanmgr, categorias excluidas, cancelacion, errores, reinicio pendiente/no verificable, informes y Recall al final para no bloquear la limpieza anterior.
- Revision estatica de integracion, UI y limpieza. La UI de Windows.old se describe como controlada por el usuario, no como restriccion de sus casillas.

## No realizado

**No se ha ejecutado TODO con cambios reales en el PC del usuario**, ni un ciclo real de crear/restaurar punto, desinstalacion real, desactivacion real de IA, purga real Windows.old, DISM/defrag reales, benchmarks/FPS o compatibilidad en cada edicion Windows. Las pruebas no garantizan una mejora ni sustituyen la prueba inicial en VM/PC no critico.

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

## Reproducir

Extrae todo el ZIP. Probar.cmd o PulsoPC.exe --tests ejecutan la bateria sin administrador y sin Internet; producen resultado.json en una carpeta temporal. PulsoPC.exe --validate comprueba sintaxis/presencia de fuentes.
