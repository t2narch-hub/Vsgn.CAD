using System;
using System.IO;
using System.Linq;
using System.Windows;
using System.Windows.Input;
using Autodesk.AutoCAD.Runtime;
using Autodesk.Windows;
using AcadApp = Autodesk.AutoCAD.ApplicationServices.Application;

[assembly: ExtensionApplication(typeof(VsgnCad.Loader.LoaderApp))]
[assembly: CommandClass(typeof(VsgnCad.Loader.LoaderApp))]

namespace VsgnCad.Loader
{
    public class LoaderApp : IExtensionApplication
    {
        private const string TabId = "VSGN_CAD_TAB";
        private const string UpdateCommand = "VSGNUPDATE";
        private const string Title = "Vsgn.CAD Update";

        private static readonly ToolStore Store =
            new ToolStore(Path.GetDirectoryName(typeof(LoaderApp).Assembly.Location)!);
        private static ToolHost? _host;
        private static bool _rebuild;

        public void Initialize()
        {
            // Newest first; an update that does not load falls back to the previous one
            foreach (var tools in Store.Installed())
            {
                try
                {
                    _host = Start(tools);
                    Store.RemoveOldUpdates(tools.Path);
                    break;
                }
                catch (System.Exception ex)
                {
                    Write("Vsgn.CAD " + tools.Version + " could not be loaded: " + Reason(ex));
                }
            }

            AcadApp.Idle += OnIdle;
            // Switching workspace rebuilds the ribbon and drops custom tabs
            AcadApp.SystemVariableChanged += (s, e) =>
            {
                if (string.Equals(e.Name, "WSCURRENT", StringComparison.OrdinalIgnoreCase)) RefreshRibbon(false);
            };
        }

        public void Terminate() { }

        [CommandMethod(UpdateCommand, CommandFlags.Session)]
        public static void Update()
        {
            try
            {
                Mouse.OverrideCursor = Cursors.Wait;
                LatestTools latest;
                try { latest = Store.GetLatest(); }
                finally { Mouse.OverrideCursor = null; }

                var current = _host?.Tools.Version;
                if (current != null && latest.Version <= current)
                {
                    Show("You have the latest version (" + current + ").", MessageBoxImage.Information);
                    return;
                }
                if (latest.LoaderApi > ToolHost.Api)
                {
                    Show("Version " + latest.Version + " needs a new copy of Vsgn.CAD.bundle.\n\n"
                        + "Download Vsgn.CAD.zip from github.com/t2narch-hub/Vsgn.CAD/releases, close AutoCAD and replace the folder.",
                        MessageBoxImage.Information);
                    return;
                }
                var answer = MessageBox.Show(
                    "Installed: " + (current?.ToString() ?? "none") + "\nAvailable: " + latest.Version
                    + "\n\nWhat's new: " + latest.Notes + "\n\nUpdate now?",
                    Title, MessageBoxButton.YesNo, MessageBoxImage.Question);
                if (answer != MessageBoxResult.Yes) return;

                Mouse.OverrideCursor = Cursors.Wait;
                try { Swap(new InstalledTools(Store.Download(latest), latest.Version)); }
                finally { Mouse.OverrideCursor = null; }
                RefreshRibbon(true);
                Show("Updated to version " + latest.Version + ". No restart needed.", MessageBoxImage.Information);
            }
            catch (System.Exception ex)
            {
                Show("The update did not finish. Your current tools still work.\n\n" + Reason(ex), MessageBoxImage.Warning);
            }
        }

        private static void Swap(InstalledTools tools)
        {
            var next = new ToolHost(tools); // Throws before the old tools are touched
            var old = _host;
            old?.Unregister();
            try
            {
                next.Register();
                _host = next;
            }
            catch
            {
                try { next.Unregister(); }
                finally { old?.Register(); }
                throw;
            }
        }

        private static ToolHost Start(InstalledTools tools)
        {
            var host = new ToolHost(tools);
            try { host.Register(); }
            catch { host.Unregister(); throw; }
            return host;
        }

        private static void RefreshRibbon(bool rebuild)
        {
            _rebuild |= rebuild;
            AcadApp.Idle -= OnIdle;
            AcadApp.Idle += OnIdle;
        }

        private static void OnIdle(object? sender, EventArgs e)
        {
            var ribbon = ComponentManager.Ribbon;
            if (ribbon == null) return; // Not built yet: try again on the next idle
            AcadApp.Idle -= OnIdle;
            try
            {
                var old = ribbon.FindTab(TabId);
                if (old != null && !_rebuild) return;
                _rebuild = false;
                var wasActive = old?.IsActive == true;
                var tab = BuildTab();
                if (old != null) ribbon.Tabs.Remove(old);
                ribbon.Tabs.Add(tab);
                if (wasActive) tab.IsActive = true;
            }
            catch (System.Exception ex)
            {
                Write("Vsgn.CAD could not create the ribbon tab: " + Reason(ex));
            }
        }

        private static RibbonTab BuildTab()
        {
            var tab = new RibbonTab { Title = "Vsgn.CAD", Id = TabId };
            _host?.AddPanels(tab);

            var source = new RibbonPanelSource { Title = "About" };
            source.Items.Add(new RibbonButton
            {
                Id = "VSGN_" + UpdateCommand,
                Text = "Update",
                ShowText = true,
                ShowImage = true,
                Size = RibbonItemSize.Large,
                Orientation = System.Windows.Controls.Orientation.Vertical,
                LargeImage = UpdateIcon.Create(32),
                Image = UpdateIcon.Create(16),
                CommandHandler = new UpdateHandler(),
                ToolTip = new RibbonToolTip
                {
                    Title = "Update",
                    Content = "Checks GitHub for a newer version of the tools and installs it without restarting AutoCAD.",
                    ExpandedContent = "Installed version: " + (_host?.Tools.Version.ToString() ?? "none"),
                    Command = UpdateCommand,
                    IsHelpEnabled = false
                }
            });
            tab.Panels.Add(new RibbonPanel { Source = source });
            return tab;
        }

        private sealed class UpdateHandler : ICommand
        {
            public event EventHandler? CanExecuteChanged { add { } remove { } }
            public bool CanExecute(object? parameter) => true;

            public void Execute(object? parameter)
            {
                var doc = AcadApp.DocumentManager.MdiActiveDocument;
                if (doc == null) return; // Start tab
                var cancel = string.IsNullOrEmpty(doc.CommandInProgress) ? "" : "\x03\x03";
                doc.SendStringToExecute(cancel + "_" + UpdateCommand + " ", true, false, true);
            }
        }

        private static string Reason(System.Exception ex)
        {
            while (ex.InnerException != null) ex = ex.InnerException;
            return ex.Message;
        }

        private static void Show(string text, MessageBoxImage image) =>
            MessageBox.Show(text, Title, MessageBoxButton.OK, image);

        private static void Write(string text) =>
            AcadApp.DocumentManager.MdiActiveDocument?.Editor.WriteMessage("\n" + text + "\n");
    }
}
