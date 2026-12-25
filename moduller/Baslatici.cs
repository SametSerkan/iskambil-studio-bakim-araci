// "İskambil Studio Bakım Aracı.exe": yanındaki aracı gizli bir PowerShell ile açar.
// Kurulum sırasında Windows'un kendi derleyicisiyle derlenir (Kurulum.ps1).
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;

[assembly: AssemblyTitle("İskambil Studio Bakım Aracı")]
[assembly: AssemblyProduct("İskambil Studio Bakım Aracı")]
[assembly: AssemblyCompany("İskambil Studio")]

static class Baslatici
{
    static void Main()
    {
        string klasor = AppDomain.CurrentDomain.BaseDirectory;
        string betik = Path.Combine(klasor, "IskambilStudio_Bakim_Araci.ps1");
        string sistem = Environment.GetFolderPath(Environment.SpecialFolder.System);
        // conhost: konsol penceresi araç tarafından yönetilebilsin
        var bilgi = new ProcessStartInfo(Path.Combine(sistem, "conhost.exe"),
            "\"" + Path.Combine(sistem, @"WindowsPowerShell\v1.0\powershell.exe") + "\"" +
            " -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + betik + "\"");
        bilgi.UseShellExecute = false;
        bilgi.WorkingDirectory = klasor;
        Process.Start(bilgi);
    }
}
