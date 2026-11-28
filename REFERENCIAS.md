# Mecanismos integrados y referencias

Revisión realizada el 11-11-2026. Son referencias del diseño, no enlaces que la app deba descargar/ejecutar. PulsoPC usa código propio y utilidades de Windows instaladas.

## Optimizer

Revisión fijada: `cc88a0e79bde103dd30dcb9fa1f166ac9ad5d924`.

- Transparencia `EnableTransparency`: [OptimizeHelper.cs, 534–550](https://github.com/hellzerg/optimizer/blob/cc88a0e79bde103dd30dcb9fa1f166ac9ad5d924/Optimizer/OptimizeHelper.cs#L534-L550).
- Captura de juegos `AppCaptureEnabled` y `GameDVR_Enabled`: [1214–1223](https://github.com/hellzerg/optimizer/blob/cc88a0e79bde103dd30dcb9fa1f166ac9ad5d924/Optimizer/OptimizeHelper.cs#L1214-L1223). PulsoPC no copia todas sus políticas ni desinstala Xbox.
- Sugerencias/avisos promocionales: [1285–1312](https://github.com/hellzerg/optimizer/blob/cc88a0e79bde103dd30dcb9fa1f166ac9ad5d924/Optimizer/OptimizeHelper.cs#L1285-L1312).
- Botón Widgets `TaskbarDa`: [1647–1655](https://github.com/hellzerg/optimizer/blob/cc88a0e79bde103dd30dcb9fa1f166ac9ad5d924/Optimizer/OptimizeHelper.cs#L1647-L1655).
- Copilot antiguo: [1806–1817](https://github.com/hellzerg/optimizer/blob/cc88a0e79bde103dd30dcb9fa1f166ac9ad5d924/Optimizer/OptimizeHelper.cs#L1806-L1817). No se considera prueba de que esas políticas desactiven la app nueva o todas las funciones de IA; se contrastan con Microsoft.
- Limpieza por archivos y temporales: [CleanHelper.cs, 123–178](https://github.com/hellzerg/optimizer/blob/cc88a0e79bde103dd30dcb9fa1f166ac9ad5d924/Optimizer/CleanHelper.cs#L123-L178). PulsoPC usa su propio borrado por handles, selección de edad y protección contra enlaces; no copia el barrido de perfiles completo.

Se excluyen sus opciones de desactivar Defender/SmartScreen/VBS, borrar todas las shadow copies o terminar apps automáticamente. También se excluye la eliminación de contraseñas, sesiones, bases de datos de marcadores y otros datos del navegador.

## WinUtil

Revisión fijada: `2ef5e5dc7852634bc40ad789a3d1115ee3913c41`.

[config/tweaks.json](https://github.com/ChrisTitusTech/winutil/blob/2ef5e5dc7852634bc40ad789a3d1115ee3913c41/config/tweaks.json):

- `WPFTweaksDiskCleanup`: usa cleanmgr y DISM. Su opción inspeccionada incluye `/ResetBase`; PulsoPC NO incluye ese switch y NO usa /VERYLOWDISK con categorías sin selección explícita.
- `WPFTweaksDeleteTempFiles`: barre temporales del usuario y Windows. PulsoPC los selecciona por edad y los borra por handle sin seguir enlaces ni borrar todo el árbol.
- Ajustes visuales con MinAnimate, TaskbarAnimations, VisualFXSetting y otros valores. PulsoPC usa además SystemParametersInfo para cambio/lectura real de efectos y restaura originales, no valores supuestos.
- Creación de punto mediante Checkpoint-Computer. PulsoPC no confía solo en que el cmdlet haya terminado: busca el punto nuevo solicitado y su secuencia.

No se copia ni ejecuta el JSON, código o binarios de WinUtil. No se desactiva almacenamiento reservado ni servicios en masa.

## Microsoft

- [SystemParametersInfoW](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-systemparametersinfow): consulta/cambio de efectos y persistencia/notificación.
- [Limpieza del almacén WinSxS con DISM](https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/clean-up-the-winsxs-folder?view=windows-11): StartComponentCleanup y advertencia de ResetBase. No borrar WinSxS manualmente.
- [cleanmgr](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/cleanmgr): `/sagerun` enumera las unidades y no respeta `/d` para limitar ese modo. Por eso Windows.old nunca forma parte del perfil global de PulsoPC.
- [Automatizar Disk Cleanup](https://learn.microsoft.com/en-us/troubleshoot/windows-server/backup-and-storage/automating-disk-cleanup-tool): StateFlagsNNNN y selección de categorías.
- [Contrato de Disk Cleanup](https://learn.microsoft.com/en-us/windows/win32/lwef/disk-cleanup): flags de selección normal y perfiles. El modo Windows.old de PulsoPC abre la UI de Windows con `/d` para la unidad del sistema y selección inicial; no intenta un COM no verificado o borrado forzado.
- [Eliminar tu versión anterior de Windows](https://support.microsoft.com/en-us/windows/deployment/install-upgrade/delete-your-previous-version-of-windows): borrado irreversible y pérdida de Volver.
- [defrag](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/defrag): `/O` realiza la optimización apropiada para el tipo de medio.
- [WindowsAI](https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-windowsai): requisitos de edición/compilación, Recall/Paint, política antigua de Copilot depreciada y Click to Do documentado para Insider.
- [Administrar Recall](https://learn.microsoft.com/en-us/windows/client-management/manage-recall): componente y políticas; desactivar puede eliminar capturas.
- [Política Widgets](https://learn.microsoft.com/en-us/windows/client-management/mdm/policy-csp-newsandinterests): ediciones compatibles.
- [Edge StartupBoostEnabled](https://learn.microsoft.com/en-us/deployedge/microsoft-edge-policies/startupboostenabled) y [HubsSidebarEnabled](https://learn.microsoft.com/en-us/deployedge/microsoft-edge-policies/hubssidebarenabled): comportamiento y límites por versión/perfil.
- [Checkpoint-Computer](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/checkpoint-computer?view=powershell-5.1) y [CreateRestorePoint](https://learn.microsoft.com/en-us/windows/win32/sr/createrestorepoint-systemrestore): verificación y frecuencia de puntos.

Los mecanismos pueden cambiar con actualizaciones. Una escritura de registro leída de nuevo confirma el dato, no el cumplimiento de toda política ni una mejora de rendimiento universal.
