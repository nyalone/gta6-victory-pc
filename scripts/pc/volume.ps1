# Sets the game's volume in the Windows mixer (its process's audio
# sessions on every active output), as the mixer's per-app slider does:
# Windows keeps it for that program from then on.
# Usage: volume.ps1 [-Level 0.2] [-Wait <seconds to wait for the game's sound>] [-Process victory]
param([double]$Level = 0.2, [int]$Wait = 0, [string]$Process = 'victory')
if ($Level -gt 1) { $Level = $Level / 100 }
$Level = [Math]::Max([double]0, [Math]::Min([double]1, $Level))
if (-not ('GameVolume.Mixer' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace GameVolume {
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")] class MMDeviceEnumerator {}
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator { [PreserveSig] int EnumAudioEndpoints(int flow, int mask, out IMMDeviceCollection devices); }
    [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceCollection { [PreserveSig] int GetCount(out int n); [PreserveSig] int Item(int i, out IMMDevice device); }
    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice { [PreserveSig] int Activate(ref Guid iid, int context, IntPtr parameters, [MarshalAs(UnmanagedType.IUnknown)] out object made); }
    [ComImport, Guid("77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionManager2 { void GetAudioSessionControl(); void GetSimpleAudioVolume(); [PreserveSig] int GetSessionEnumerator(out IAudioSessionEnumerator sessions); }
    [ComImport, Guid("E2F5BB11-0570-40CA-ACDD-3AA01277DEE8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionEnumerator { [PreserveSig] int GetCount(out int n); [PreserveSig] int GetSession(int i, [MarshalAs(UnmanagedType.IUnknown)] out object session); }
    [ComImport, Guid("BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioSessionControl2 {
        void GetState(); void GetDisplayName(); void SetDisplayName(); void GetIconPath(); void SetIconPath();
        void GetGroupingParam(); void SetGroupingParam(); void RegisterAudioSessionNotification(); void UnregisterAudioSessionNotification();
        void GetSessionIdentifier(); void GetSessionInstanceIdentifier();
        [PreserveSig] int GetProcessId(out uint pid);
    }
    [ComImport, Guid("87CE5498-68D6-44E5-9215-6DA47EF883D8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface ISimpleAudioVolume { [PreserveSig] int SetMasterVolume(float level, ref Guid context); [PreserveSig] int GetMasterVolume(out float level); }
    public static class Mixer {
        /// Sets the volume of `name`'s sessions on every active output; says what it changed.
        public static string Set(string name, float level) {
            var said = new System.Text.StringBuilder();
            var enumerator = (IMMDeviceEnumerator)new MMDeviceEnumerator();
            IMMDeviceCollection devices;
            if (enumerator.EnumAudioEndpoints(0 /* render */, 1 /* active */, out devices) != 0) return "";
            int count; devices.GetCount(out count);
            Guid iid = typeof(IAudioSessionManager2).GUID;
            for (int i = 0; i < count; i++) {
                IMMDevice device; if (devices.Item(i, out device) != 0) continue;
                object made; if (device.Activate(ref iid, 23 /* CLSCTX_ALL */, IntPtr.Zero, out made) != 0) continue;
                IAudioSessionEnumerator sessions; if (((IAudioSessionManager2)made).GetSessionEnumerator(out sessions) != 0) continue;
                int n; sessions.GetCount(out n);
                for (int j = 0; j < n; j++) {
                    object session; if (sessions.GetSession(j, out session) != 0) continue;
                    uint pid; if (((IAudioSessionControl2)session).GetProcessId(out pid) != 0 || pid == 0) continue;
                    string process;
                    try { process = System.Diagnostics.Process.GetProcessById((int)pid).ProcessName; } catch { continue; }
                    if (!string.Equals(process, name, StringComparison.OrdinalIgnoreCase)) continue;
                    var volume = (ISimpleAudioVolume)session;
                    float before; volume.GetMasterVolume(out before);
                    Guid none = Guid.Empty; volume.SetMasterVolume(level, ref none);
                    said.AppendFormat("{0} (pid {1}): {2:0}% -> {3:0}%; ", process, pid, before * 100, level * 100);
                }
            }
            return said.ToString();
        }
    }
}
'@
}
$until = (Get-Date).AddSeconds($Wait)
do {
    $said = [GameVolume.Mixer]::Set($Process, [float]$Level)
    if ($said) { "volume: $said"; return }
    if ((Get-Date) -lt $until) { Start-Sleep -Seconds 2 }
} while ((Get-Date) -lt $until)
"volume: no sound of '$Process' playing yet"
