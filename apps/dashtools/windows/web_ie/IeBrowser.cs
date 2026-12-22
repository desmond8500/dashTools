using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using Microsoft.Win32;

namespace DashToolsWeb
{
    /// <summary>
    /// Contrôle WebBrowser de Windows (MSHTML) complété de ce que WinForms ne
    /// propose pas : fenêtres ouvertes par la page, erreurs de script muettes et
    /// droits des plugins ActiveX décidés appareil par appareil, sans toucher aux
    /// options Internet du PC.
    /// </summary>
    [ComVisible(true)]
    public class IeBrowser : WebBrowser
    {
        readonly Session session;
        readonly Dictionary<string, bool> installAnswers = new Dictionary<string, bool>();
        AxHost.ConnectionPointCookie cookie;

        public IeBrowser(Session session)
        {
            this.session = session;
            Dock = DockStyle.Fill;
            AllowWebBrowserDrop = false;
        }

        /// <summary>La page ouvre une fenêtre : rend le navigateur qui l'affichera.</summary>
        public Func<object> PopupRequested;
        public Action CloseRequested;
        public Action<int, int> SizeRequested;
        public Action ScriptError;

        /// <summary>L'appareil (hôte) veut un plugin qui n'est pas autorisé.</summary>
        public Action<string> PluginBlocked;

        protected override WebBrowserSiteBase CreateWebBrowserSiteBase()
        {
            return new HostSite(this);
        }

        protected override void CreateSink()
        {
            base.CreateSink();
            cookie = new AxHost.ConnectionPointCookie(ActiveXInstance, new EventSink(this), typeof(DWebBrowserEvents2));
        }

        protected override void DetachSink()
        {
            if (cookie != null) cookie.Disconnect();
            cookie = null;
            base.DetachSink();
        }

        // ----- Droits des plugins -----

        const uint DownloadSigned = 0x1001, DownloadUnsigned = 0x1004;
        const uint RunActiveX = 0x1200, RunUnsafe = 0x1201, FirstRunOptIn = 0x1208;
        const uint RunScript = 0x1400, ScriptSafeActiveX = 0x1405;
        const uint AutomaticPrompt = 0x2201, BinaryBehaviors = 0x2000, ActiveXFiltering = 0x2702;
        const uint NoUi = 0x1;

        /// <summary>Décision pour une action ; <c>null</c> : règle habituelle de Windows.</summary>
        bool? Decide(string url, uint action, uint flags)
        {
            Uri u;
            if (!Uri.TryCreate(url, UriKind.Absolute, out u) || !LocalAddress.IsWeb(u)) return null;
            // Une interface d'appareil ne marche pas sans script.
            if (action == RunScript) return LocalAddress.IsLocal(u.Host) ? true : (bool?)null;

            var install = action == DownloadSigned || action == DownloadUnsigned;
            if (!session.PluginHosts.Contains(u.Host))
            {
                // Installation, objet non sûr ou jamais utilisé : c'est un vrai
                // plugin, pas un composant courant comme Microsoft.XMLHTTP.
                if (install || action == RunUnsafe || action == FirstRunOptIn)
                {
                    if (PluginBlocked != null) PluginBlocked(u.Host);
                    return false;
                }
                return null;
            }
            switch (action)
            {
                case RunActiveX:
                case RunUnsafe:
                case FirstRunOptIn:
                case ScriptSafeActiveX:
                case AutomaticPrompt:
                case BinaryBehaviors:
                case ActiveXFiltering:
                    return true;
            }
            return install ? AskInstall(u.Host, action, flags) : (bool?)null;
        }

        /// <summary>
        /// Objet créé par script (<c>new ActiveXObject</c>) : le moteur passe par
        /// cette question et non par <see cref="Decide"/>.
        /// </summary>
        bool AllowScriptedObject(string url, IntPtr context, uint contextSize)
        {
            Uri u;
            if (!Uri.TryCreate(url, UriKind.Absolute, out u) || !LocalAddress.IsWeb(u)) return false;
            if (session.PluginHosts.Contains(u.Host)) return true;
            if (PluginBlocked != null && !IsMarkedSafe(context, contextSize)) PluginBlocked(u.Host);
            return false;
        }

        /// <summary>Vrai pour les composants courants (Microsoft.XMLHTTP...), que Windows accepte déjà.</summary>
        static bool IsMarkedSafe(IntPtr context, uint contextSize)
        {
            // struct CONFIRMSAFETY { CLSID clsid; IUnknown* pUnk; DWORD dwFlags; }
            if (context == IntPtr.Zero || contextSize < 16 + IntPtr.Size) return true;
            var unknown = Marshal.ReadIntPtr(context, 16);
            if (unknown != IntPtr.Zero)
            {
                IntPtr safety;
                var iid = new Guid("CB5BDC81-93C1-11CF-8F20-00805F2CD064"); // IObjectSafety
                if (Marshal.QueryInterface(unknown, ref iid, out safety) == 0)
                {
                    Marshal.Release(safety);
                    return true;
                }
            }
            var clsid = (Guid)Marshal.PtrToStructure(context, typeof(Guid));
            const string safeForScripting = "{7DD95801-9882-11CF-9FA9-00AA006C42C4}";
            using (var k = Registry.ClassesRoot.OpenSubKey(
                @"CLSID\" + clsid.ToString("B") + @"\Implemented Categories\" + safeForScripting))
                return k != null;
        }

        bool AskInstall(string host, uint action, uint flags)
        {
            var key = action + " " + host;
            bool answer;
            if (installAnswers.TryGetValue(key, out answer)) return answer;
            if ((flags & NoUi) != 0) return false;
            answer = MessageBox.Show(
                FindForm(),
                "L'appareil " + host + " veut installer un plugin ActiveX" +
                (action == DownloadUnsigned ? " NON SIGNÉ (éditeur inconnu)" : " signé") + " sur ce PC.\n\n" +
                "Le plugin aura accès à votre session Windows. L'installer ?",
                "Installer un plugin", MessageBoxButtons.YesNo, MessageBoxIcon.Warning,
                MessageBoxDefaultButton.Button2) == DialogResult.Yes;
            installAnswers[key] = answer;
            return answer;
        }

        // ----- Interfaces COM fournies au moteur -----

        [ComVisible(true)]
        protected class HostSite : WebBrowserSite, IServiceProviderCom, IInternetSecurityManager, IOleCommandTarget
        {
            const int Ok = 0, False = 1;
            const int NoInterface = unchecked((int)0x80004002);
            const int DefaultAction = unchecked((int)0x800C0011);
            const int UnknownGroup = unchecked((int)0x80040104);
            const int NotSupported = unchecked((int)0x80040100);
            static readonly Guid SecurityManagerId = typeof(IInternetSecurityManager).GUID;
            static readonly Guid DocHostCommands = new Guid("F38BC242-B950-11D1-8918-00C04FC2C836");
            static readonly Guid ConfirmObjectSafety = new Guid("10200490-FA38-11D0-AC0E-00A0C90FFFC0");
            const uint ShowScriptError = 40;

            readonly IeBrowser owner;

            public HostSite(IeBrowser owner) : base(owner) { this.owner = owner; }

            int IServiceProviderCom.QueryService(ref Guid service, ref Guid iid, out IntPtr result)
            {
                result = IntPtr.Zero;
                if (service != SecurityManagerId || iid != SecurityManagerId) return NoInterface;
                result = Marshal.GetComInterfaceForObject(this, typeof(IInternetSecurityManager));
                return Ok;
            }

            int IInternetSecurityManager.ProcessUrlAction(string url, uint action, IntPtr policy, uint policySize,
                IntPtr context, uint contextSize, uint flags, uint reserved)
            {
                var allow = owner.Decide(url, action, flags);
                if (allow == null) return DefaultAction;
                if (policy != IntPtr.Zero && policySize >= 4) Marshal.WriteInt32(policy, allow.Value ? 0 : 3);
                return allow.Value ? Ok : False;
            }

            int IInternetSecurityManager.SetSecuritySite(IntPtr site) { return DefaultAction; }
            int IInternetSecurityManager.GetSecuritySite(out IntPtr site) { site = IntPtr.Zero; return DefaultAction; }
            int IInternetSecurityManager.MapUrlToZone(string url, out uint zone, uint flags)
            {
                zone = 0;
                return DefaultAction;
            }
            int IInternetSecurityManager.GetSecurityId(string url, IntPtr id, ref uint size, IntPtr reserved)
            {
                return DefaultAction;
            }
            int IInternetSecurityManager.QueryCustomPolicy(string url, ref Guid key, out IntPtr policy, out uint policySize,
                IntPtr context, uint contextSize, uint reserved)
            {
                policy = IntPtr.Zero;
                policySize = 0;
                if (key != ConfirmObjectSafety || !owner.AllowScriptedObject(url, context, contextSize)) return DefaultAction;
                policy = Marshal.AllocCoTaskMem(4); // Libéré par l'appelant.
                Marshal.WriteInt32(policy, 0);
                policySize = 4;
                return Ok;
            }
            int IInternetSecurityManager.SetZoneMapping(uint zone, string pattern, uint flags) { return DefaultAction; }
            int IInternetSecurityManager.GetZoneMappings(uint zone, out IntPtr patterns, uint flags)
            {
                patterns = IntPtr.Zero;
                return DefaultAction;
            }

            int IOleCommandTarget.QueryStatus(IntPtr group, uint count, IntPtr commands, IntPtr text)
            {
                return UnknownGroup;
            }

            int IOleCommandTarget.Exec(IntPtr group, uint id, uint option, IntPtr input, IntPtr output)
            {
                if (group == IntPtr.Zero || (Guid)Marshal.PtrToStructure(group, typeof(Guid)) != DocHostCommands)
                    return UnknownGroup;
                if (id != ShowScriptError) return NotSupported;
                // Pas de boîte de dialogue, et le script continue.
                if (output != IntPtr.Zero) Marshal.GetNativeVariantForObject(true, output);
                if (owner.ScriptError != null) owner.ScriptError();
                return Ok;
            }
        }

        [ComVisible(true), ClassInterface(ClassInterfaceType.None)]
        public class EventSink : DWebBrowserEvents2
        {
            readonly IeBrowser owner;
            int width, height;

            public EventSink(IeBrowser owner) { this.owner = owner; }

            void DWebBrowserEvents2.NewWindow3(ref object browser, ref bool cancel, uint flags, string from, string url)
            {
                if (owner.PopupRequested != null) browser = owner.PopupRequested();
            }

            void DWebBrowserEvents2.WindowClosing(bool isChild, ref bool cancel)
            {
                // Annulé : sinon Windows détruit le contrôle sans prévenir la fenêtre.
                cancel = true;
                if (owner.CloseRequested != null) owner.BeginInvoke(owner.CloseRequested);
            }

            void DWebBrowserEvents2.WindowSetWidth(int value) { width = value; Resize(); }
            void DWebBrowserEvents2.WindowSetHeight(int value) { height = value; Resize(); }

            void Resize()
            {
                if (width > 0 && height > 0 && owner.SizeRequested != null) owner.SizeRequested(width, height);
            }
        }
    }

    [ComImport, Guid("6D5140C1-7436-11CE-8034-00AA006009FA"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IServiceProviderCom
    {
        [PreserveSig]
        int QueryService(ref Guid service, ref Guid iid, out IntPtr result);
    }

    [ComImport, Guid("79EAC9EE-BAF9-11CE-8C82-00AA004BA90B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IInternetSecurityManager
    {
        [PreserveSig]
        int SetSecuritySite(IntPtr site);
        [PreserveSig]
        int GetSecuritySite(out IntPtr site);
        [PreserveSig]
        int MapUrlToZone([MarshalAs(UnmanagedType.LPWStr)] string url, out uint zone, uint flags);
        [PreserveSig]
        int GetSecurityId([MarshalAs(UnmanagedType.LPWStr)] string url, IntPtr id, ref uint size, IntPtr reserved);
        [PreserveSig]
        int ProcessUrlAction([MarshalAs(UnmanagedType.LPWStr)] string url, uint action, IntPtr policy, uint policySize,
            IntPtr context, uint contextSize, uint flags, uint reserved);
        [PreserveSig]
        int QueryCustomPolicy([MarshalAs(UnmanagedType.LPWStr)] string url, ref Guid key, out IntPtr policy,
            out uint policySize, IntPtr context, uint contextSize, uint reserved);
        [PreserveSig]
        int SetZoneMapping(uint zone, [MarshalAs(UnmanagedType.LPWStr)] string pattern, uint flags);
        [PreserveSig]
        int GetZoneMappings(uint zone, out IntPtr patterns, uint flags);
    }

    [ComImport, Guid("B722BCCB-4E68-101B-A2BC-00AA00404770"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IOleCommandTarget
    {
        [PreserveSig]
        int QueryStatus(IntPtr group, uint count, IntPtr commands, IntPtr text);
        [PreserveSig]
        int Exec(IntPtr group, uint id, uint option, IntPtr input, IntPtr output);
    }

    [ComImport, Guid("34A715A0-6587-11D0-924A-0020AFC7AC4D"), InterfaceType(ComInterfaceType.InterfaceIsIDispatch)]
    public interface DWebBrowserEvents2
    {
        [DispId(263)]
        void WindowClosing([In] bool isChild, [In, Out] ref bool cancel);
        [DispId(267)]
        void WindowSetWidth([In] int value);
        [DispId(268)]
        void WindowSetHeight([In] int value);
        [DispId(273)]
        void NewWindow3([In, Out, MarshalAs(UnmanagedType.IDispatch)] ref object browser, [In, Out] ref bool cancel,
            [In] uint flags, [In, MarshalAs(UnmanagedType.BStr)] string from, [In, MarshalAs(UnmanagedType.BStr)] string url);
    }
}
