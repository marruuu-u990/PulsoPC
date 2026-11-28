// PulsoPC: delete through verified Windows file handles, not a second path lookup.
// Compiled locally only when the user requests temporary-file cleanup.
using System;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;

namespace PulsoPC {
    public static class NativeTempCleaner {
        private const uint ReadAttributes = 0x80;
        private const uint DeleteAccess = 0x10000;
        private const uint OpenExisting = 3;
        private const uint OpenReparsePoint = 0x00200000;
        private const uint BackupSemantics = 0x02000000;
        private const uint ReparsePoint = 0x400;
        private const uint DirectoryAttribute = 0x10;

        [StructLayout(LayoutKind.Sequential)]
        private struct FileTime { public uint Low; public uint High; }
        [StructLayout(LayoutKind.Sequential)]
        private struct FileInformation {
            public uint Attributes;
            public FileTime Creation;
            public FileTime LastAccess;
            public FileTime LastWrite;
            public uint VolumeSerial;
            public uint SizeHigh;
            public uint SizeLow;
            public uint Links;
            public uint IndexHigh;
            public uint IndexLow;
        }
        [StructLayout(LayoutKind.Sequential)]
        private struct Disposition {
            [MarshalAs(UnmanagedType.U1)] public bool DeleteFile;
        }
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        private static extern SafeFileHandle CreateFileW(string name, uint access, uint share, IntPtr security,
            uint disposition, uint flags, IntPtr template);
        [DllImport("kernel32.dll", SetLastError=true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GetFileInformationByHandle(SafeFileHandle file, out FileInformation info);
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
        private static extern uint GetFinalPathNameByHandleW(SafeFileHandle file, StringBuilder path, uint length, uint flags);
        [DllImport("kernel32.dll", SetLastError=true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetFileInformationByHandle(SafeFileHandle file, int infoClass,
            ref Disposition info, uint size);

        private static string NormalPath(string value) {
            if (value.StartsWith(@"\\?\UNC\", StringComparison.OrdinalIgnoreCase)) value=@"\\" + value.Substring(8);
            else if (value.StartsWith(@"\\?\", StringComparison.Ordinal)) value=value.Substring(4);
            return Path.GetFullPath(value).TrimEnd('\\');
        }
        private static string FinalPath(SafeFileHandle handle) {
            var text=new StringBuilder(32768);
            uint n=GetFinalPathNameByHandleW(handle,text,(uint)text.Capacity,0);
            if (n==0 || n>=text.Capacity) throw new Win32Exception(Marshal.GetLastWin32Error());
            return NormalPath(text.ToString());
        }
        private static long FileTimeValue(FileTime t) { return ((long)t.High << 32) | t.Low; }

        public static SafeFileHandle OpenRoot(string root) {
            string expected=NormalPath(root);
            // Allow read/write, but deny deletion/renaming while this handle is held.
            var handle=CreateFileW(expected,ReadAttributes,3,IntPtr.Zero,OpenExisting,
                BackupSemantics | OpenReparsePoint,IntPtr.Zero);
            if (handle.IsInvalid) { handle.Dispose(); throw new Win32Exception(Marshal.GetLastWin32Error()); }
            try {
                FileInformation info;
                if (!GetFileInformationByHandle(handle,out info)) throw new Win32Exception(Marshal.GetLastWin32Error());
                if ((info.Attributes & DirectoryAttribute)==0 || (info.Attributes & ReparsePoint)!=0)
                    throw new IOException("La raiz temporal es un enlace o no es una carpeta normal.");
                if (!String.Equals(FinalPath(handle),expected,StringComparison.OrdinalIgnoreCase))
                    throw new IOException("La ruta temporal se resuelve a otra ubicacion. Limpieza bloqueada.");
                return handle;
            } catch { handle.Dispose(); throw; }
        }

        public static bool TryDelete(SafeFileHandle rootHandle,string root,string candidate,long cutoffUtcFileTime,
            out long deletedBytes,out string reason) {
            deletedBytes=0; reason="";
            try {
                if (rootHandle==null || rootHandle.IsClosed || rootHandle.IsInvalid) throw new IOException("Raiz no protegida.");
                string expected=NormalPath(root);
                string rootFinal=FinalPath(rootHandle);
                if (!String.Equals(rootFinal,expected,StringComparison.OrdinalIgnoreCase)) throw new IOException("La raiz cambio de ubicacion.");
                string prefix=rootFinal + @"\";
                string requested=NormalPath(candidate);
                if (!requested.StartsWith(prefix,StringComparison.OrdinalIgnoreCase)) throw new IOException("Ruta fuera de Temp.");
                // Deny concurrent writers and deletion. ReparsePoint opens the link itself, never its target.
                using (var file=CreateFileW(requested,DeleteAccess | ReadAttributes,1,IntPtr.Zero,OpenExisting,
                    OpenReparsePoint,IntPtr.Zero)) {
                    if (file.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error());
                    FileInformation info;
                    if (!GetFileInformationByHandle(file,out info)) throw new Win32Exception(Marshal.GetLastWin32Error());
                    if ((info.Attributes & (DirectoryAttribute | ReparsePoint))!=0) throw new IOException("Carpeta o enlace omitido.");
                    // The handle points at the actual object. An ancestor-junction swap cannot hide its final path.
                    if (!FinalPath(file).StartsWith(prefix,StringComparison.OrdinalIgnoreCase)) throw new IOException("Archivo resuelto fuera de Temp.");
                    if (info.Links!=1) throw new IOException("Archivo con enlaces duros omitido.");
                    if (FileTimeValue(info.LastWrite)>=cutoffUtcFileTime || FileTimeValue(info.LastAccess)>=cutoffUtcFileTime)
                        throw new IOException("Archivo reciente o utilizado de nuevo.");
                    long bytes=((long)info.SizeHigh << 32) | info.SizeLow;
                    var disposition=new Disposition { DeleteFile=true };
                    // FILE_DISPOSITION_INFO = 4. Deletion attaches to this verified handle, not to a path.
                    if (!SetFileInformationByHandle(file,4,ref disposition,(uint)Marshal.SizeOf(typeof(Disposition))))
                        throw new Win32Exception(Marshal.GetLastWin32Error());
                    deletedBytes=bytes;
                    return true;
                }
            } catch (Exception e) { reason=e.Message; return false; }
        }
    }
}
