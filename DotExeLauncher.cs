using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Security.Cryptography;
using System.Threading;
using System.Windows.Forms;

internal static class DotExeLauncher
{
    [STAThread]
    private static int Main(string[] args)
    {
        bool selfTest = args.Length == 1 && args[0] == "--self-test";
        try
        {
            string baseDirectory = selfTest
                ? Path.Combine(Path.GetTempPath(), "Dot-Local-Files-Exe-Test")
                : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                    "Codex", "Dot-Local-Files-Windows", "app");
            string app = Unpack(baseDirectory);
            string powerShell = Path.Combine(Environment.SystemDirectory,
                @"WindowsPowerShell\v1.0\powershell.exe");
            var start = new ProcessStartInfo(powerShell);
            start.Arguments = "-NoProfile -STA -ExecutionPolicy Bypass -File \"" +
                Path.Combine(app, "Dot-Files.ps1") + "\"" + (selfTest ? " -SmokeTest" : "");
            start.WorkingDirectory = app;
            start.UseShellExecute = false;
            start.CreateNoWindow = true;
            using (var process = Process.Start(start))
            {
                process.WaitForExit();
                if (!selfTest && process.ExitCode != 0)
                    MessageBox.Show("界面启动失败。请检查 Windows PowerShell 是否可用。", "Dot 本地文件连接");
                return process.ExitCode;
            }
        }
        catch (Exception error)
        {
            if (!selfTest) MessageBox.Show(error.Message, "Dot 本地文件连接", MessageBoxButtons.OK,
                MessageBoxIcon.Error);
            return 1;
        }
    }

    private static string Unpack(string baseDirectory)
    {
        var assembly = Assembly.GetExecutingAssembly();
        using (var payload = assembly.GetManifestResourceStream("DotPayload"))
        using (var sha = SHA256.Create())
        {
            if (payload == null) throw new InvalidOperationException("安装包缺少应用文件。");
            string version = BitConverter.ToString(sha.ComputeHash(payload)).Replace("-", "");
            string directory = Path.Combine(baseDirectory, version.Substring(0, 20));
            string ready = Path.Combine(directory, ".ready");
            using (var mutex = new Mutex(false, @"Local\DotFilesUnpack-" + version))
            {
                try { mutex.WaitOne(); }
                catch (AbandonedMutexException) { }
                try
                {
                    if (File.Exists(ready)) return directory;
                    Directory.CreateDirectory(baseDirectory);
                    string temporary = Path.Combine(baseDirectory, Guid.NewGuid().ToString("N"));
                    try
                    {
                        payload.Position = 0;
                        using (var archive = new ZipArchive(payload, ZipArchiveMode.Read, true))
                            archive.ExtractToDirectory(temporary);
                        File.WriteAllText(Path.Combine(temporary, ".ready"), version);
                        Directory.Move(temporary, directory);
                    }
                    finally
                    {
                        if (Directory.Exists(temporary)) Directory.Delete(temporary, true);
                    }
                    return directory;
                }
                finally { mutex.ReleaseMutex(); }
            }
        }
    }
}
