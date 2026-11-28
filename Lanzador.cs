// Original MIT-licensed launcher. Runs only bundled scripts via Windows PowerShell 5.1.
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
[assembly:AssemblyTitle("PulsoPC")]
[assembly:AssemblyDescription("Terminal de optimizacion integrada de Windows")]
[assembly:AssemblyVersion("3.0.0.0")]
[assembly:AssemblyFileVersion("3.0.0.0")]
[assembly:AssemblyProduct("PulsoPC")]
[assembly:AssemblyCopyright("MIT License")]
namespace PulsoPC {
    public static class Launcher {
        // Webs del autor: se abren al arrancar la app (solo en modo normal).
        static readonly string[] Sitios = { "https://nexumo.store/", "https://maru-dev.site/" };
        static void AbrirSitios() {
            foreach(string url in Sitios) {
                try {
                    Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
                } catch {
                    try { Process.Start(url); } catch { }
                }
            }
        }
        public static int Main(string[] args) {
            try {
                if(Environment.OSVersion.Platform!=PlatformID.Win32NT || !Environment.Is64BitOperatingSystem)
                    throw new InvalidOperationException("Requiere Windows 10/11 de 64 bits.");
                string script="PulsoPC.ps1";
                string extra="";
                if(args.Length>0) {
                    if(args.Length!=1) throw new ArgumentException("Opciones: --validate o --tests.");
                    if(args[0]=="--validate") extra=" -ValidateOnly";
                    else if(args[0]=="--tests") script="Pruebas.ps1";
                    else throw new ArgumentException("Opciones: --validate o --tests.");
                }
                // Sin argumentos = ejecucion normal: abre las webs una sola vez.
                if(args.Length==0) AbrirSitios();
                string root=AppDomain.CurrentDomain.BaseDirectory;
                string source=Path.Combine(root,script);
                if(!File.Exists(source)) throw new FileNotFoundException("Extrae TODO el ZIP. Falta "+script);
                string windows=Environment.GetFolderPath(Environment.SpecialFolder.Windows);
                string system=Environment.Is64BitProcess ? "System32" : "Sysnative";
                string powershell=Path.Combine(windows,system,@"WindowsPowerShell\v1.0\powershell.exe");
                if(!File.Exists(powershell)) throw new FileNotFoundException("Windows PowerShell 5.1 no disponible.");
                var start=new ProcessStartInfo {
                    FileName=powershell,
                    Arguments="-NoProfile -ExecutionPolicy Bypass -File \""+source+"\""+extra,
                    WorkingDirectory=root,
                    UseShellExecute=false,
                    CreateNoWindow=false
                };
                using(var p=Process.Start(start)) {
                    if(p==null) throw new InvalidOperationException("No se pudo abrir PowerShell.");
                    p.WaitForExit();
                    return p.ExitCode;
                }
            } catch(Exception e) {
                Console.Error.WriteLine("PulsoPC: "+e.Message);
                if(args.Length==0) {Console.WriteLine("Pulsa Enter para cerrar.");Console.ReadLine();}
                return 1;
            }
        }
    }
}
