using System;
using System.IO;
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
        private const string ReloadCommand = "VSGNRELOAD";
        private const string Title = "Vsgn.CAD Reload";
#if NET10_0_OR_GREATER
        private const string Year = "2027";
#else
        private const string Year = "2025";
#endif
        // This DLL is in Vsgn.CAD.bundle\Contents\<year>
        private static readonly ToolStore Store = new ToolStore(
            Path.Combine(Path.GetDirectoryName(typeof(LoaderApp).Assembly.Location)!, "..", ".."), Year);
        private static ToolHost? _host;
        private static bool _rebuild;

        public void Initialize()
        {
            try
            {
                var tools = Store.Prepare();
                Swap(tools);
                Store.CleanCache(tools);
            }
            catch (System.Exception ex)
            {
                Write("Vsgn.CAD tools could not be loaded: " + Reason(ex));
            }

            AcadApp.Idle += OnIdle;
            // Switching workspace rebuilds the ribbon and drops custom tabs
            AcadApp.SystemVariableChanged += (s, e) =>
            {
                if (string.Equals(e.Name, "WSCURRENT", StringComparison.OrdinalIgnoreCase)) RefreshRibbon(false);
            };
        }

        public void Terminate() { }

        [CommandMethod(ReloadCommand, CommandFlags.Session)]
        public static void Reload()
        {
            try
            {
                if (_host != null && Store.SourceHash() == _host.Tools.Hash)
                {
                    Show("No new file found. Version " + _host.Tools.Version.ToString(3) + " is already loaded.\n\n"
                        + "To update, replace this file and click Reload again:\n" + Store.Source, MessageBoxImage.Information);
                    return;
                }
                var before = _host?.Tools.Version.ToString(3) ?? "none";
                Swap(Store.Prepare());
                RefreshRibbon(true);
                Show("Tools reloaded: " + before + " -> " + _host!.Tools.Version.ToString(3), MessageBoxImage.Information);
            }
            catch (System.Exception ex)
            {
                Show("The tools were not reloaded. " + (_host != null ? "The previous version still works." : "")
                    + "\n\n" + Reason(ex), MessageBoxImage.Warning);
            }
        }

        private static void Swap(ToolFile tools)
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

            var scale = System.Windows.Media.VisualTreeHelper.GetDpi(ComponentManager.Ribbon).DpiScaleX;
            var source = new RibbonPanelSource { Title = "About" };
            source.Items.Add(new RibbonButton
            {
                Id = "VSGN_" + ReloadCommand,
                Text = "Reload",
                ShowText = true,
                ShowImage = true,
                Size = RibbonItemSize.Large,
                Orientation = System.Windows.Controls.Orientation.Vertical,
                LargeImage = ReloadIcon.Create(32, scale),
                Image = ReloadIcon.Create(16, scale),
                CommandHandler = new ReloadHandler(),
                ToolTip = new RibbonToolTip
                {
                    Title = "Reload",
                    Content = "Loads the Tools file again after you replace it. No restart needed.",
                    ExpandedContent = "Loaded version: " + (_host?.Tools.Version.ToString(3) ?? "none"),
                    Command = ReloadCommand,
                    IsHelpEnabled = false
                }
            });
            tab.Panels.Add(new RibbonPanel { Source = source });
            return tab;
        }

        private sealed class ReloadHandler : ICommand
        {
            public event EventHandler? CanExecuteChanged { add { } remove { } }
            public bool CanExecute(object? parameter) => true;

            public void Execute(object? parameter)
            {
                var doc = AcadApp.DocumentManager.MdiActiveDocument;
                if (doc == null) return; // Start tab
                var cancel = string.IsNullOrEmpty(doc.CommandInProgress) ? "" : "\x03\x03";
                doc.SendStringToExecute(cancel + "_" + ReloadCommand + " ", true, false, true);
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
