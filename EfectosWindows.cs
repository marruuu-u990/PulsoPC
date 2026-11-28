// Original PulsoPC implementation of documented Windows SystemParametersInfo APIs.
using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.InteropServices;
namespace PulsoPC {
    public static class WindowsEffects {
        private static readonly Dictionary<string,uint[]> Actions=new Dictionary<string,uint[]>(StringComparer.Ordinal) {
            {"UIEffects",new uint[]{0x103e,0x103f}},
            {"ClientArea",new uint[]{0x1042,0x1043}},
            {"MenuAnimation",new uint[]{0x1002,0x1003}},
            {"MenuFade",new uint[]{0x1012,0x1013}},
            {"TooltipAnimation",new uint[]{0x1016,0x1017}},
            {"TooltipFade",new uint[]{0x1018,0x1019}},
            {"ComboAnimation",new uint[]{0x1004,0x1005}},
            {"ListSmoothScroll",new uint[]{0x1006,0x1007}},
            {"SelectionFade",new uint[]{0x1014,0x1015}}
        };
        [StructLayout(LayoutKind.Sequential)]
        private struct AnimationInfo { public uint Size; public int MinAnimate; }
        [DllImport("user32.dll",EntryPoint="SystemParametersInfoW",SetLastError=true)]
        [return:MarshalAs(UnmanagedType.Bool)]
        private static extern bool GetBool(uint action,uint param,ref int value,uint flags);
        [DllImport("user32.dll",EntryPoint="SystemParametersInfoW",SetLastError=true)]
        [return:MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetBool(uint action,uint param,IntPtr value,uint flags);
        [DllImport("user32.dll",EntryPoint="SystemParametersInfoW",SetLastError=true)]
        [return:MarshalAs(UnmanagedType.Bool)]
        private static extern bool Animation(uint action,uint param,ref AnimationInfo value,uint flags);
        public static bool Get(string name) {
            if(name=="MinimizeAnimation") {
                var a=new AnimationInfo {Size=(uint)Marshal.SizeOf(typeof(AnimationInfo))};
                if(!Animation(0x48,a.Size,ref a,0)) throw new Win32Exception(Marshal.GetLastWin32Error());
                return a.MinAnimate!=0;
            }
            if(!Actions.ContainsKey(name)) throw new ArgumentException("Efecto no permitido.");
            int result=0;
            if(!GetBool(Actions[name][0],0,ref result,0)) throw new Win32Exception(Marshal.GetLastWin32Error());
            return result!=0;
        }
        public static void Set(string name,bool enabled) {
            // UPDATEINIFILE | SENDCHANGE: persist and notify the current user's Windows session.
            if(name=="MinimizeAnimation") {
                var a=new AnimationInfo {Size=(uint)Marshal.SizeOf(typeof(AnimationInfo)),MinAnimate=enabled?1:0};
                if(!Animation(0x49,a.Size,ref a,3)) throw new Win32Exception(Marshal.GetLastWin32Error());
            } else {
                if(!Actions.ContainsKey(name)) throw new ArgumentException("Efecto no permitido.");
                if(!SetBool(Actions[name][1],0,new IntPtr(enabled?1:0),3)) throw new Win32Exception(Marshal.GetLastWin32Error());
            }
            if(Get(name)!=enabled) throw new InvalidOperationException("Windows no confirmo el efecto solicitado.");
        }
    }
}
