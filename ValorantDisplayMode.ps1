if (-not ('ValorantResolutionMode' -as [type])) {
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Linq;
using System.Runtime.InteropServices;
using System.Text;

public static class ValorantResolutionMode
{
    const uint CurrentSettings = 0xffffffff;
    const uint RegistrySettings = 0xfffffffe;
    const uint UpdateRegistry = 1;
    const uint TestMode = 2;
    const uint ModeFields = 0x7c0000; // color depth, dimensions, flags, frequency
    const uint Attached = 1;
    const uint Primary = 4;
    const uint MonitorInterfaceName = 1;
    const int ModeSize = 220; // sizeof(DEVMODEW), excluding driver data

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct DisplayDevice
    {
        public int Size;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Name;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Description;
        public uint Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Id;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string Key;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern bool EnumDisplayDevicesW(string device, uint index, ref DisplayDevice result, uint flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern bool EnumDisplaySettingsW(string device, uint mode, [In, Out] byte[] data);
    [DllImport("user32.dll", CharSet = CharSet.Unicode, ExactSpelling = true)]
    static extern int ChangeDisplaySettingsExW(string device, [In] byte[] data, IntPtr hwnd, uint flags, IntPtr param);
    [DllImport("user32.dll")]
    static extern int GetDisplayConfigBufferSizes(uint flags, out uint paths, out uint modes);
    [DllImport("user32.dll")]
    static extern int QueryDisplayConfig(uint flags, ref uint pathCount, [Out] byte[] paths,
                                         ref uint modeCount, [Out] byte[] modes, IntPtr topology);
    [DllImport("user32.dll")]
    static extern int DisplayConfigGetDeviceInfo([In, Out] byte[] request);

    // Query active paths because EnumDisplayDevices can omit disabled PnP monitor entries.
    static string[] MonitorIds(string device)
    {
        const uint onlyActivePaths = 2;
        const int pathSize = 72;
        const int configModeSize = 64;
        for (int attempt = 0; attempt < 3; attempt++)
        {
            uint pathCount, modeCount;
            if (GetDisplayConfigBufferSizes(onlyActivePaths, out pathCount, out modeCount) != 0) break;
            var paths = new byte[pathCount * pathSize];
            var modes = new byte[modeCount * configModeSize];
            int result = QueryDisplayConfig(onlyActivePaths, ref pathCount, paths, ref modeCount, modes, IntPtr.Zero);
            if (result == 122) continue; // Display topology changed during enumeration.
            if (result != 0) break;
            var monitors = new List<string>();
            for (int index = 0; index < pathCount; index++)
            {
                int path = index * pathSize;
                var source = DeviceInfo(1, 84, paths, path);
                if (DisplayConfigGetDeviceInfo(source) != 0 ||
                    !String.Equals(ReadString(source, 20, 32), device, StringComparison.OrdinalIgnoreCase)) continue;
                var target = DeviceInfo(2, 420, paths, path + 20);
                if (DisplayConfigGetDeviceInfo(target) != 0) continue;
                string name = ReadString(target, 36, 64);
                string monitorPath = ReadString(target, 164, 128);
                if (name.Length != 0 || monitorPath.Length != 0) monitors.Add(name + " " + monitorPath);
            }
            return monitors.ToArray();
        }
        return new string[0];
    }

    static byte[] DeviceInfo(int type, int size, byte[] paths, int pathOffset)
    {
        var request = new byte[size];
        Array.Copy(BitConverter.GetBytes(type), 0, request, 0, 4);
        Array.Copy(BitConverter.GetBytes(size), 0, request, 4, 4);
        Array.Copy(paths, pathOffset, request, 8, 12); // Adapter LUID and source/target ID.
        return request;
    }

    static string ReadString(byte[] data, int offset, int characters)
    {
        string value = Encoding.Unicode.GetString(data, offset, characters * 2);
        int end = value.IndexOf('\0');
        return end < 0 ? value : value.Substring(0, end);
    }

    public sealed class Mode
    {
        internal readonly byte[] Data;
        internal Mode(byte[] data) { Data = data; }
        public uint Depth { get { return BitConverter.ToUInt32(Data, 168); } }
        public uint Width { get { return BitConverter.ToUInt32(Data, 172); } }
        public uint Height { get { return BitConverter.ToUInt32(Data, 176); } }
        public uint Flags { get { return BitConverter.ToUInt32(Data, 180); } }
        public uint Hz { get { return BitConverter.ToUInt32(Data, 184); } }
        internal uint Orientation { get { return BitConverter.ToUInt32(Data, 84); } }
        public string Encode() { return Convert.ToBase64String(Data); }
        public override string ToString() { return Width + "x" + Height + " @ " + Hz + " Hz"; }
    }

    public sealed class Plan
    {
        public string Device { get; internal set; }
        public string Identity { get; internal set; }
        public uint RefreshCap { get; internal set; }
        public string[] Monitors { get; internal set; }
        public bool IsDellSE2417HG { get { return IsAffectedDell(Monitors); } }
        public Mode Desktop { get; internal set; }
        public Mode Guide { get; internal set; }
        public Mode Target { get; internal set; }
    }

    static DisplayDevice NewDevice()
    {
        return new DisplayDevice { Size = Marshal.SizeOf(typeof(DisplayDevice)) };
    }

    static string Identify(DisplayDevice source)
    {
        var monitors = new List<string>();
        for (uint index = 0; ; index++)
        {
            var monitor = NewDevice();
            if (!EnumDisplayDevicesW(source.Name, index, ref monitor, MonitorInterfaceName)) break;
            if ((monitor.Flags & Attached) != 0 && !String.IsNullOrEmpty(monitor.Id))
                monitors.Add(monitor.Id);
        }
        monitors.Sort(StringComparer.OrdinalIgnoreCase);
        return source.Name + "|" + source.Key + "|" + String.Join("|", monitors);
    }

    static DisplayDevice FindDisplay(string name)
    {
        for (uint index = 0; ; index++)
        {
            var display = NewDevice();
            if (!EnumDisplayDevicesW(null, index, ref display, 0)) break;
            if ((display.Flags & Attached) == 0) continue;
            if (name == null ? (display.Flags & Primary) != 0 : String.Equals(display.Name, name, StringComparison.OrdinalIgnoreCase))
                return display;
        }
        throw new InvalidOperationException(name == null ? "Windows reports no primary display." : name + " is disconnected.");
    }

    static Mode Read(string device, uint index)
    {
        byte[] data = new byte[ModeSize];
        Array.Copy(BitConverter.GetBytes((ushort)ModeSize), 0, data, 68, 2);
        return EnumDisplaySettingsW(device, index, data) ? new Mode(data) : null;
    }

    static Mode ReadCurrent(string device)
    {
        var mode = Read(device, CurrentSettings);
        if (mode == null) throw new InvalidOperationException("Cannot read the current display mode for " + device + ".");
        return mode;
    }

    static int Change(string device, Mode mode, uint flags)
    {
        byte[] data = (byte[])mode.Data.Clone();
        // Do not pass through position, orientation, or unrelated DEVMODE fields.
        Array.Copy(BitConverter.GetBytes(ModeFields), 0, data, 72, 4);
        data[70] = data[71] = 0;
        return ChangeDisplaySettingsExW(device, data, IntPtr.Zero, flags, IntPtr.Zero);
    }

    public static Mode HighestSupported(IEnumerable<Mode> modes, Mode desktop, uint width, uint height, Func<Mode, bool> accepts)
    {
        return modes.Where(mode => mode.Width == width && mode.Height == height &&
                                  mode.Depth == desktop.Depth && mode.Orientation == desktop.Orientation &&
                                  mode.Hz > 1 && (mode.Flags & 2) == 0)
                    .OrderByDescending(mode => mode.Hz)
                    .FirstOrDefault(accepts);
    }

    public static Mode HighestSupported(IEnumerable<Mode> modes, Mode desktop, uint height, Func<Mode, bool> accepts)
    {
        return HighestSupported(modes, desktop, 1280, height, accepts);
    }

    static bool IsAffectedDell(IEnumerable<string> monitorIds)
    {
        return monitorIds != null && monitorIds.Any(id =>
            id.IndexOf("DELD08E", StringComparison.OrdinalIgnoreCase) >= 0 ||
            id.IndexOf("SE2417HG", StringComparison.OrdinalIgnoreCase) >= 0);
    }

    public static uint RefreshCapFor(IEnumerable<string> monitorIds, IEnumerable<Mode> modes, Mode desktop)
    {
        if (IsAffectedDell(monitorIds)) return 60;
        // If Windows cannot identify the monitor, avoid faster reduced-resolution
        // timings on displays that only expose up to 60 Hz at their desktop size.
        if ((monitorIds == null || !monitorIds.Any()) && desktop.Hz <= 60 && !modes.Any(mode => mode.Width == desktop.Width &&
            mode.Height == desktop.Height && mode.Hz > 60)) return 60;
        return UInt32.MaxValue;
    }

    public static Plan GetPlan()
    {
        return GetPlan(1280, 960, 1280, 882, true, 0);
    }

    public static Plan GetPlan(uint targetWidth, uint targetHeight, uint guideWidth, uint guideHeight, bool useGuide, uint userMaxRefreshHz)
    {
        var source = FindDisplay(null);
        var desktop = ReadCurrent(source.Name);
        var modes = new List<Mode>();
        for (uint index = 0; ; index++)
        {
            var mode = Read(source.Name, index);
            if (mode == null) break;
            modes.Add(mode);
        }

        var monitors = MonitorIds(source.Name);
        uint cap = RefreshCapFor(monitors, modes, desktop);
        if (userMaxRefreshHz > 0 && userMaxRefreshHz < cap) cap = userMaxRefreshHz;

        Func<Mode, bool> accepts = mode => mode.Hz <= cap && Change(source.Name, mode, TestMode) == 0;
        var target = HighestSupported(modes, desktop, targetWidth, targetHeight, accepts);
        Mode guide = null;
        if (useGuide && target != null && guideWidth > 0 && guideHeight > 0 &&
            (guideWidth != targetWidth || guideHeight != targetHeight))
        {
            guide = HighestSupported(modes, desktop, guideWidth, guideHeight, accepts);
        }

        return new Plan {
            Device = source.Name, Identity = Identify(source), Desktop = desktop, Target = target,
            Guide = guide, RefreshCap = cap, Monitors = monitors
        };
    }

    public static string[] ListSupportedResolutions(uint userMaxRefreshHz)
    {
        var source = FindDisplay(null);
        var desktop = ReadCurrent(source.Name);
        var modes = new List<Mode>();
        for (uint index = 0; ; index++)
        {
            var mode = Read(source.Name, index);
            if (mode == null) break;
            modes.Add(mode);
        }
        var monitors = MonitorIds(source.Name);
        uint cap = RefreshCapFor(monitors, modes, desktop);
        if (userMaxRefreshHz > 0 && userMaxRefreshHz < cap) cap = userMaxRefreshHz;

        return modes.Where(m => m.Depth == desktop.Depth && m.Orientation == desktop.Orientation &&
                                m.Hz > 1 && m.Hz <= cap && (m.Flags & 2) == 0)
                    .GroupBy(m => m.Width + "x" + m.Height)
                    .Select(g => g.OrderByDescending(m => m.Hz).First())
                    .OrderByDescending(m => m.Width)
                    .ThenByDescending(m => m.Height)
                    .Select(m => m.ToString())
                    .ToArray();
    }

    public static Mode Decode(string encoded)
    {
        byte[] data = Convert.FromBase64String(encoded);
        if (data.Length != ModeSize)
            throw new FormatException("Invalid saved display mode.");
        ushort headerSize = BitConverter.ToUInt16(data, 68);
        // Some drivers return an older header size that still includes the mode fields through frequency.
        if (headerSize < 188 || headerSize > ModeSize)
            throw new FormatException("Invalid saved display mode.");
        return new Mode(data);
    }

    static bool Matches(Mode actual, Mode expected)
    {
        return actual != null && actual.Width == expected.Width && actual.Height == expected.Height &&
               actual.Depth == expected.Depth && actual.Flags == expected.Flags &&
               (expected.Hz <= 1 || actual.Hz == expected.Hz);
    }

    public static bool Apply(string device, string identity, Mode mode, bool restore)
    {
        var display = FindDisplay(device);
        if (!restore && (display.Flags & Primary) == 0)
            throw new InvalidOperationException(device + " is no longer the primary display. Skipping the game mode change.");
        if (!String.Equals(Identify(display), identity, StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException("Display hardware changed on " + device + ".");
        var current = ReadCurrent(device);
        if (current.Orientation != mode.Orientation)
            throw new InvalidOperationException("Display orientation changed on " + device + ".");
        if (Matches(current, mode) && (!restore || Matches(Read(device, RegistrySettings), mode))) return false;
        if (restore && Change(device, mode, TestMode) != 0)
            throw new InvalidOperationException("The original desktop mode is no longer available on " + device + ".");
        int result = Change(device, mode, restore ? UpdateRegistry : 0);
        if (result != 0 || !Matches(ReadCurrent(device), mode))
            throw new InvalidOperationException("Windows did not apply " + mode + " to " + device + " (result " + result + ").");
        return true;
    }
}
'@
}
