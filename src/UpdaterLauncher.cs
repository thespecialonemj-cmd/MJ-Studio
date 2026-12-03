using System;
using System.IO;
using System.Management.Automation;
using System.Management.Automation.Runspaces;
using System.Windows.Forms;
using System.Reflection;

[assembly: AssemblyTitle("Game Manager Updater")]
[assembly: AssemblyProduct("MJ / Studio")]
internal static class UpdaterLauncher
{
    [STAThread]
    private static int Main(string[] args)
    {
        bool noUI = Array.IndexOf(args, "--no-ui") >= 0;
        bool check = Array.IndexOf(args, "--check") >= 0;
        string source = AppDomain.CurrentDomain.BaseDirectory;
        if (!File.Exists(Path.Combine(source, "manifest.json")) && File.Exists(Path.Combine(source, "Release", "manifest.json"))) source = Path.Combine(source, "Release");
        string target = "";
        try
        {
            for (int i = 0; i < args.Length; i++)
            {
                if (args[i] == "--target" && i + 1 < args.Length) target = args[++i];
                else if (args[i] == "--source" && i + 1 < args.Length) source = args[++i];
                else if (args[i] != "--no-ui" && args[i] != "--check") throw new ArgumentException("Unbekanntes oder unvollständiges Argument: " + args[i]);
            }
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
                    shell.AddCommand(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "src", "Update.ps1"));
                    shell.AddParameter("Source", source);
                    shell.AddParameter("Target", target);
                    shell.AddParameter("NoUI", noUI);
                    shell.AddParameter("Check", check);
                    shell.Invoke();
                    if (shell.HadErrors) throw new Exception(String.Join(Environment.NewLine, shell.Streams.Error));
                }
            }
            return 0;
        }
        catch (Exception error)
        {
            if (!noUI) MessageBox.Show(error.Message, "Game Manager: Update fehlgeschlagen", MessageBoxButtons.OK, MessageBoxIcon.Error);
            else Console.Error.WriteLine(error.Message);
            return 1;
        }
    }
}
