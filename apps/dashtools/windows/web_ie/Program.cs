using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Text;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("DashTools - Navigateur IE")]
[assembly: AssemblyProduct("DashTools")]

namespace DashToolsWeb
{
    /// <summary>Choix valables pour toutes les fenêtres du processus.</summary>
    public sealed class Session
    {
        /// <summary>Version d'Internet Explorer imitée : 7 à 11.</summary>
        public int Mode = 7;

        /// <summary>Appareils dont les plugins ActiveX sont autorisés, oubliés à la fermeture.</summary>
        public readonly HashSet<string> PluginHosts = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

        /// <summary>Adresses Internet ouvertes malgré l'avertissement.</summary>
        public readonly HashSet<string> InternetHosts = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    }

    static class Program
    {
        const string FeatureKey =
            @"Software\Microsoft\Internet Explorer\Main\FeatureControl\FEATURE_BROWSER_EMULATION";

        /// <summary>DashToolsWeb.exe [--mode 7..11] [--plugins hôte]... [adresse]</summary>
        [STAThread]
        static void Main(string[] args)
        {
            var session = new Session();
            var url = "";
            for (var i = 0; i < args.Length; i++)
            {
                int mode;
                if (args[i] == "--mode" && i + 1 < args.Length)
                {
                    if (int.TryParse(args[++i], out mode) && mode >= 7 && mode <= 11) session.Mode = mode;
                }
                else if (args[i] == "--plugins" && i + 1 < args.Length) session.PluginHosts.Add(args[++i]);
                else url = args[i];
            }

            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);
            SetEmulation(session.Mode);

            var form = new BrowserForm(session, false);
            form.Shown += delegate { form.Open(url); };
            // Une fenêtre ouverte par l'appareil survit à la fenêtre principale.
            form.FormClosed += delegate { ExitWhenAllClosed(); };
            form.Show();
            Application.Run();
        }

        public static void ExitWhenAllClosed()
        {
            foreach (Form f in Application.OpenForms) if (!f.IsDisposed && f.Visible) return;
            Application.ExitThread();
        }

        /// <summary>
        /// Lu par le moteur à son premier chargement dans le processus : changer
        /// de version demande donc de relancer le programme (<see cref="Restart"/>).
        /// Une page sans DOCTYPE s'affiche en mode « quirks », comme dans le vrai navigateur.
        /// </summary>
        static void SetEmulation(int mode)
        {
            try
            {
                using (var key = Registry.CurrentUser.CreateSubKey(FeatureKey))
                    key.SetValue(Path.GetFileName(Application.ExecutablePath), mode * 1000, RegistryValueKind.DWord);
            }
            catch (UnauthorizedAccessException) { } // Registre verrouillé : mode par défaut (IE7).
        }

        public static void Restart(Session session, int mode, string url)
        {
            var a = new StringBuilder("--mode " + mode);
            foreach (var h in session.PluginHosts) a.Append(" --plugins \"" + h + "\"");
            // Une Uri n'a pas de guillemet : elle ne peut pas ajouter d'argument.
            if (url.Length > 0) a.Append(" \"" + url.Replace("\"", "%22") + "\"");
            Process.Start(new ProcessStartInfo(Application.ExecutablePath, a.ToString()) { UseShellExecute = false });
            Application.Exit();
        }
    }
}
