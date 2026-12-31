using System;
using System.Diagnostics;
using System.IO;

internal static class ValorantResolutionLauncher
{
    [STAThread]
    private static int Main(string[] args)
    {
        string folder = AppDomain.CurrentDomain.BaseDirectory;
        try
        {
            bool checkOnly = args.Length == 1 && args[0] == "--check";
            bool restoreNow = args.Length == 1 && args[0] == "--restore";
            if (args.Length > 0 && !checkOnly && !restoreNow) return 2;
            string script = Path.Combine(folder, "ValorantResolution.ps1");
            if (!File.Exists(script)) throw new FileNotFoundException("Resolution watcher is missing.", script);
            string extraFlag = checkOnly ? "-CheckOnly" : (restoreNow ? "-RestoreNow" : "-DeferCurrentGame");
            var start = new ProcessStartInfo
            {
                FileName = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), @"WindowsPowerShell\v1.0\powershell.exe"),
                Arguments = "-NoLogo -NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File \"" + script + "\" " + extraFlag,
                WorkingDirectory = folder,
                UseShellExecute = false,
                CreateNoWindow = true,
                WindowStyle = ProcessWindowStyle.Hidden,
                RedirectStandardOutput = checkOnly || restoreNow,
                RedirectStandardError = checkOnly || restoreNow
            };
            using (var process = Process.Start(start))
            {
                if (checkOnly || restoreNow)
                {
                    string output = process.StandardOutput.ReadToEnd();
                    string errors = process.StandardError.ReadToEnd();
                    process.WaitForExit();
                    string logFile = checkOnly ? "launcher-check.log" : "launcher-restore.log";
                    File.WriteAllText(Path.Combine(folder, logFile), output + errors + Environment.NewLine + "ExitCode=" + process.ExitCode);
                }
                else process.WaitForExit();
                return process.ExitCode;
            }
        }
        catch (Exception error)
        {
            try { File.AppendAllText(Path.Combine(folder, "launcher-error.log"), DateTime.Now.ToString("o") + " " + error + Environment.NewLine); }
            catch { }
            return 1;
        }
    }
}
