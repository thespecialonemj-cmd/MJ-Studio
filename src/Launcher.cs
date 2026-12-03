using System;
using System.IO;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
using System.Windows.Forms;
using System.Reflection;
using System.Threading;
using System.Security.Cryptography;
using System.Text;

[assembly: AssemblyTitle("Game Manager")]
[assembly: AssemblyProduct("MJ / Studio")]

internal static class Launcher
{
    [STAThread]
    private static int Main(string[] args)
    {
        string folder = Path.GetFullPath(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "data")).TrimEnd(Path.DirectorySeparatorChar).ToUpperInvariant();
        string hash;
        using (SHA256 digest = SHA256.Create()) hash = BitConverter.ToString(digest.ComputeHash(Encoding.UTF8.GetBytes(folder))).Replace("-", "");
        bool created;
        using (Mutex instance = new Mutex(true, "Local\\GameManager.Data." + hash, out created))
        {
            if (!created)
            {
                if (Array.IndexOf(args, "--check") < 0) MessageBox.Show("Game Manager ist für diesen Datenordner bereits geöffnet. Bitte die vorhandene Instanz verwenden.", "Game Manager");
                return 1;
            }
            try { return Run(args); }
            finally { instance.ReleaseMutex(); }
        }
    }

    private static int Run(string[] args)
    {
        bool check = Array.IndexOf(args, "--check") >= 0;
        try
        {
            InitialSessionState state = InitialSessionState.CreateDefault();
            state.ExecutionPolicy = Microsoft.PowerShell.ExecutionPolicy.Bypass;
            using (Runspace runspace = RunspaceFactory.CreateRunspace(state))
            {
                runspace.ApartmentState = System.Threading.ApartmentState.STA;
                runspace.ThreadOptions = PSThreadOptions.UseCurrentThread;
                runspace.Open();
                using (PowerShell shell = PowerShell.Create())
                {
                shell.Runspace = runspace;
                shell.AddCommand(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "src", "App.ps1"));
                if (check) shell.AddParameter("Check");
                shell.Invoke();
                if (shell.HadErrors)
                {
                    if (!check) MessageBox.Show(String.Join(Environment.NewLine, shell.Streams.Error), "Game Manager: Startfehler");
                    return 1;
                }
                }
            }
        }
        catch (Exception error)
        {
            if (!check) MessageBox.Show(error.Message, "Game Manager: Startfehler");
            return 1;
        }
        return 0;
    }
}
