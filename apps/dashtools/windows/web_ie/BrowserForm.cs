using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Drawing;
using System.Windows.Forms;

namespace DashToolsWeb
{
    /// <summary>Fenêtre du navigateur : barre d'adresse, bandeau d'avertissement, page.</summary>
    public class BrowserForm : Form
    {
        static readonly Color Green = Color.FromArgb(0x03, 0x84, 0x32);
        static readonly Color BandColor = Color.FromArgb(0xFE, 0xF3, 0xC7);

        readonly Session session;
        readonly IeBrowser web;
        readonly ToolStripButton back, forward;
        readonly ToolStripTextBox address;
        readonly ToolStripButton plugins;
        readonly Panel band;
        readonly Label bandText;
        readonly Button bandAction;
        readonly ToolStripStatusLabel status, errors;
        Action onBand;
        int scriptErrors;

        public BrowserForm(Session session, bool popup)
        {
            this.session = session;
            Text = "DashTools - Navigateur IE";
            Font = new Font("Segoe UI", 9F);
            Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            StartPosition = popup ? FormStartPosition.WindowsDefaultLocation : FormStartPosition.CenterScreen;
            var area = Screen.PrimaryScreen.WorkingArea;
            Size = popup
                ? new Size(900, 700)
                : new Size(Math.Min(1280, area.Width), Math.Min(860, area.Height));
            KeyPreview = true;

            web = new IeBrowser(session);

            back = Item("◀", "Page précédente (Alt+Gauche)", delegate { web.GoBack(); });
            forward = Item("▶", "Page suivante (Alt+Droite)", delegate { web.GoForward(); });
            back.Enabled = forward.Enabled = false;
            address = new ToolStripTextBox { AutoSize = false, BorderStyle = BorderStyle.FixedSingle };
            address.KeyDown += (s, e) =>
            {
                if (e.KeyCode != Keys.Enter) return;
                e.SuppressKeyPress = true;
                Open(address.Text);
            };
            var mode = new ToolStripDropDownButton("Mode IE" + session.Mode)
            {
                ToolTipText = "Version d'Internet Explorer imitée"
            };
            for (var v = 7; v <= 11; v++)
            {
                var version = v;
                mode.DropDownItems.Add(new ToolStripMenuItem("Internet Explorer " + v, null, delegate
                {
                    if (version != session.Mode) Program.Restart(session, version, CurrentUrl);
                })
                { Checked = v == session.Mode });
            }
            plugins = Item("Plugins", "", delegate { TogglePlugins(); });
            var bar = new ToolStrip
            {
                GripStyle = ToolStripGripStyle.Hidden,
                Padding = new Padding(6, 4, 6, 4),
                CanOverflow = false,
                ShowItemToolTips = true
            };
            bar.Items.AddRange(new ToolStripItem[]
            {
                back, forward,
                Item("Actualiser", "Recharger la page (F5)", delegate { web.Refresh(WebBrowserRefreshOption.Completely); }),
                address,
                Item("Ouvrir", "Aller à cette adresse", delegate { Open(address.Text); }),
                new ToolStripSeparator(), mode, plugins,
                Item("Autre navigateur", "Ouvrir la page dans le navigateur habituel du PC", delegate { OpenOutside(); })
            });
            // La barre d'adresse prend la place restante.
            bar.Layout += delegate
            {
                var used = bar.Padding.Horizontal + 8;
                foreach (ToolStripItem i in bar.Items) if (i != address) used += i.Width + i.Margin.Horizontal;
                var width = Math.Max(120, bar.Width - used - address.Margin.Horizontal);
                if (address.Width != width) address.Width = width;
            };

            bandText = new Label { Dock = DockStyle.Fill, TextAlign = ContentAlignment.MiddleLeft, AutoEllipsis = true };
            bandAction = new Button
            {
                Dock = DockStyle.Right,
                AutoSize = true,
                FlatStyle = FlatStyle.Flat,
                BackColor = Green,
                ForeColor = Color.White
            };
            bandAction.FlatAppearance.BorderSize = 0;
            bandAction.Click += delegate
            {
                var run = onBand;
                HideBand();
                if (run != null) run();
            };
            band = new Panel { Dock = DockStyle.Top, Height = 40, Padding = new Padding(10, 5, 10, 5), BackColor = BandColor, Visible = false };
            band.Controls.Add(bandText);
            band.Controls.Add(bandAction);

            status = new ToolStripStatusLabel { Spring = true, TextAlign = ContentAlignment.MiddleLeft };
            errors = new ToolStripStatusLabel();
            var statusBar = new StatusStrip();
            statusBar.Items.AddRange(new ToolStripItem[] { status, errors });

            // Ordre d'ancrage : la page occupe ce que les barres laissent.
            Controls.Add(web);
            Controls.Add(band);
            Controls.Add(bar);
            Controls.Add(statusBar);

            web.Navigating += OnNavigating;
            web.Navigated += delegate
            {
                if (!address.Focused) address.Text = CurrentUrl;
                UpdatePlugins();
            };
            web.DocumentTitleChanged += delegate
            {
                Text = (web.DocumentTitle.Length > 0 ? web.DocumentTitle + " - " : "") + "DashTools - Navigateur IE";
            };
            web.CanGoBackChanged += delegate { back.Enabled = web.CanGoBack; };
            web.CanGoForwardChanged += delegate { forward.Enabled = web.CanGoForward; };
            web.StatusTextChanged += delegate { status.Text = web.StatusText; };
            web.ScriptError = delegate
            {
                scriptErrors++;
                errors.Text = "Erreurs de script ignorées : " + scriptErrors;
            };
            web.PluginBlocked = host => BeginInvoke(new Action(() => ShowBand(
                "L'appareil " + host + " demande un plugin ActiveX. Autorisez-le seulement si vous connaissez cet appareil.",
                "Autoriser les plugins",
                () => AllowPlugins(host))));
            web.PopupRequested = () =>
            {
                var f = new BrowserForm(session, true);
                f.FormClosed += delegate { Program.ExitWhenAllClosed(); };
                f.Show();
                return f.web.ActiveXInstance;
            };
            // Une page ne ferme que les fenêtres qu'elle a ouvertes.
            web.CloseRequested = () => { if (popup) Close(); };
            web.SizeRequested = (w, h) =>
            {
                if (!popup) return;
                var max = Screen.FromControl(this).WorkingArea;
                ClientSize = new Size(
                    Math.Min(Math.Max(w, 420), max.Width - 40),
                    Math.Min(Math.Max(h, 120) + bar.Height + statusBar.Height, max.Height - 60));
            };
            UpdatePlugins();
        }

        static ToolStripButton Item(string text, string tip, EventHandler click)
        {
            return new ToolStripButton(text, null, click)
            {
                DisplayStyle = ToolStripItemDisplayStyle.Text,
                ToolTipText = tip,
                Margin = new Padding(2, 1, 2, 1)
            };
        }

        string CurrentUrl
        {
            get { return web.Url != null && LocalAddress.IsWeb(web.Url) ? web.Url.AbsoluteUri : address.Text; }
        }

        string CurrentHost
        {
            get { return web.Url != null && LocalAddress.IsWeb(web.Url) ? web.Url.Host : ""; }
        }

        /// <summary>Ouvre une adresse saisie ; <c>http://</c> est ajouté si besoin.</summary>
        public void Open(string text)
        {
            text = text.Trim();
            if (text.Length == 0)
            {
                address.Focus();
                return;
            }
            Uri url;
            if (!Uri.TryCreate(text.Contains("://") ? text : "http://" + text, UriKind.Absolute, out url) || !LocalAddress.IsWeb(url))
            {
                ShowBand("Adresse invalide : " + text, null, null);
                return;
            }
            address.Text = url.AbsoluteUri;
            HideBand();
            web.Focus();
            web.Navigate(url);
        }

        /// <summary>Appelé pour la page et pour chacun de ses cadres.</summary>
        void OnNavigating(object sender, WebBrowserNavigatingEventArgs e)
        {
            var url = e.Url;
            if (LocalAddress.IsWeb(url))
            {
                if (LocalAddress.IsLocal(url.Host) || session.InternetHosts.Contains(url.Host)) return;
                e.Cancel = true;
                var frame = e.TargetFrameName;
                ShowBand(
                    url.Host + " n'est pas sur le réseau local. Ce moteur ancien n'est pas sûr sur Internet.",
                    "Ouvrir quand même",
                    () =>
                    {
                        session.InternetHosts.Add(url.Host);
                        if (string.IsNullOrEmpty(frame)) web.Navigate(url);
                        else web.Navigate(url, frame);
                    });
                return;
            }
            // Pages vides, scripts et pages d'erreur du moteur.
            if (url.Scheme == "about" || url.Scheme == "javascript" || url.Scheme == "res") return;
            e.Cancel = true;
            ShowBand("Lien bloqué (" + url.Scheme + ":)", null, null);
        }

        void TogglePlugins()
        {
            var host = CurrentHost;
            if (host.Length == 0) return;
            if (session.PluginHosts.Remove(host)) web.Refresh(WebBrowserRefreshOption.Completely);
            else AllowPlugins(host);
            UpdatePlugins();
        }

        void AllowPlugins(string host)
        {
            session.PluginHosts.Add(host);
            HideBand();
            UpdatePlugins();
            web.Refresh(WebBrowserRefreshOption.Completely);
        }

        void UpdatePlugins()
        {
            var host = CurrentHost;
            var allowed = host.Length > 0 && session.PluginHosts.Contains(host);
            plugins.Enabled = host.Length > 0;
            plugins.Checked = allowed;
            plugins.Text = allowed ? "Plugins autorisés" : "Plugins";
            plugins.ToolTipText = allowed
                ? "Ne plus autoriser les plugins ActiveX de " + host
                : "Autoriser les plugins ActiveX de cet appareil jusqu'à la fermeture";
        }

        void OpenOutside()
        {
            Uri url;
            if (!Uri.TryCreate(CurrentUrl, UriKind.Absolute, out url) || !LocalAddress.IsWeb(url)) return;
            try { Process.Start(new ProcessStartInfo(url.AbsoluteUri) { UseShellExecute = true }); }
            catch (Win32Exception e) { ShowBand("Ouverture impossible : " + e.Message, null, null); }
        }

        void ShowBand(string text, string action, Action run)
        {
            bandText.Text = text;
            bandAction.Text = action ?? "Fermer";
            onBand = run;
            band.Visible = true;
        }

        void HideBand()
        {
            onBand = null;
            band.Visible = false;
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keys)
        {
            if (keys == (Keys.Control | Keys.L) || keys == (Keys.Alt | Keys.D))
            {
                address.Focus();
                address.SelectAll();
                return true;
            }
            return base.ProcessCmdKey(ref msg, keys);
        }
    }
}
