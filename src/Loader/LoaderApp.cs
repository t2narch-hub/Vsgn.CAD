using System;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Autodesk.AutoCAD.ApplicationServices;
using Autodesk.AutoCAD.Runtime;
using Autodesk.Windows;
using AcadApp = Autodesk.AutoCAD.ApplicationServices.Application;

[assembly: ExtensionApplication(typeof(VsgnCad.Loader.LoaderApp))]
[assembly: CommandClass(typeof(VsgnCad.Loader.LoaderApp))]

namespace VsgnCad.Loader
{
    /// <summary>
    /// Builds the ribbon tab from the Tools folder and loads the script into every drawing.
    /// The tools themselves are scripts, so this DLL stays the same when they change.
    /// </summary>
    public class LoaderApp : IExtensionApplication
    {
        private const string TabId = "VSGN_CAD_TAB";
        private const string ReloadCommand = "VSGNRELOAD";
        private const string LoadedKey = "VSGN_CAD_TOOLS";

        // This DLL is in Vsgn.CAD.bundle\Contents
        private static readonly string ToolsFolder =
            Path.Combine(Path.GetDirectoryName(typeof(LoaderApp).Assembly.Location)!, "..", "Tools");
        private static ToolSet? _tools;
        private static bool _ribbonPending = true, _rebuild;

        public void Initialize()
        {
            try { _tools = new ToolSet(ToolsFolder); }
            catch (System.Exception ex) { Write("Vsgn.CAD tools could not be loaded: " + ex.Message); }

            AcadApp.Idle += OnIdle;
            AcadApp.DocumentManager.DocumentActivated += (s, e) => WakeUp();
            // Switching workspace rebuilds the ribbon and drops custom tabs
            AcadApp.SystemVariableChanged += (s, e) =>
            {
                if (!string.Equals(e.Name, "WSCURRENT", StringComparison.OrdinalIgnoreCase)) return;
                _ribbonPending = true;
                WakeUp();
            };
        }

        public void Terminate() { }

        [CommandMethod(ReloadCommand, CommandFlags.Session)]
        public static void Reload()
        {
            try
            {
                var before = _tools?.Version ?? "none";
                _tools = new ToolSet(ToolsFolder); // A new instance also makes every drawing load the script again
                _ribbonPending = _rebuild = true;
                WakeUp();
                Write("Vsgn.CAD tools reloaded: " + before + " -> " + _tools.Version);
            }
            catch (System.Exception ex)
            {
                MessageBox.Show("The tools were not reloaded.\n\n" + ex.Message, "Vsgn.CAD",
                    MessageBoxButton.OK, MessageBoxImage.Warning);
            }
        }

        private static void WakeUp()
        {
            AcadApp.Idle -= OnIdle;
            AcadApp.Idle += OnIdle;
        }

        private static void OnIdle(object? sender, EventArgs e)
        {
            try
            {
                if (_ribbonPending)
                {
                    if (ComponentManager.Ribbon == null) return; // Not built yet: try again on the next idle
                    _ribbonPending = false;
                    ShowTab(ComponentManager.Ribbon);
                }
                var doc = AcadApp.DocumentManager.MdiActiveDocument;
                if (doc != null && _tools != null && !IsLoaded(doc))
                {
                    if (!doc.Editor.IsQuiescent) return; // Busy: try again on the next idle
                    LoadScript(doc);
                }
                AcadApp.Idle -= OnIdle;
            }
            catch (System.Exception ex)
            {
                AcadApp.Idle -= OnIdle;
                Write("Vsgn.CAD: " + ex.Message);
            }
        }

        private static bool IsLoaded(Document doc) => ReferenceEquals(doc.UserData[LoadedKey], _tools);

        private static void LoadScript(Document doc)
        {
            doc.UserData[LoadedKey] = _tools;
            doc.SendStringToExecute(_tools!.LoadExpression, true, false, false);
        }

        private static void ShowTab(RibbonControl ribbon)
        {
            var old = ribbon.FindTab(TabId);
            if (old != null && !_rebuild) return;
            _rebuild = false;
            var wasActive = old?.IsActive == true;
            var tab = BuildTab(ribbon);
            if (old != null) ribbon.Tabs.Remove(old);
            ribbon.Tabs.Add(tab);
            if (wasActive) tab.IsActive = true;
        }

        private static RibbonTab BuildTab(RibbonControl ribbon)
        {
            var scale = VisualTreeHelper.GetDpi(ribbon).DpiScaleX;
            var light = Convert.ToInt32(AcadApp.GetSystemVariable("COLORTHEME")) == 1;
            var tab = new RibbonTab { Title = "Vsgn.CAD", Id = TabId };
            if (_tools != null)
            {
                foreach (var panel in _tools.Panels)
                {
                    var source = new RibbonPanelSource { Title = panel.Title };
                    foreach (var b in panel.Buttons)
                        source.Items.Add(Button(b, _tools.Icon(b.Icon, 32, light, scale), _tools.Icon(b.Icon, 16, light, scale)));
                    tab.Panels.Add(new RibbonPanel { Source = source });
                }
            }
            var about = new RibbonPanelSource { Title = "About" };
            about.Items.Add(Button(new ToolButton(ReloadCommand, "Reload", "Reload",
                "Loads the Tools folder again after you replace it. No restart needed.",
                "Tools version: " + (_tools?.Version ?? "none"), ""),
                ReloadIcon.Create(32, scale), ReloadIcon.Create(16, scale)));
            tab.Panels.Add(new RibbonPanel { Source = about });
            return tab;
        }

        private static RibbonButton Button(ToolButton b, ImageSource? large, ImageSource? small) => new RibbonButton
        {
            Id = "VSGN_" + b.Command,
            Text = b.Text,
            ShowText = true,
            ShowImage = true,
            Size = RibbonItemSize.Large,
            Orientation = Orientation.Vertical,
            LargeImage = large,
            Image = small,
            CommandHandler = new RunCommand(b.Command),
            ToolTip = new RibbonToolTip
            {
                Title = b.Title,
                Content = b.Summary,
                ExpandedContent = b.Details,
                Command = b.Command,
                IsHelpEnabled = false
            }
        };

        private sealed class RunCommand : ICommand
        {
            private readonly string _command;
            public RunCommand(string command) { _command = command; }

            public event EventHandler? CanExecuteChanged { add { } remove { } }
            public bool CanExecute(object? parameter) => true;

            public void Execute(object? parameter)
            {
                var doc = AcadApp.DocumentManager.MdiActiveDocument;
                if (doc == null) return; // Start tab
                // Cancel only when a command is running, so a selection made beforehand is kept
                if (!string.IsNullOrEmpty(doc.CommandInProgress)) doc.SendStringToExecute("\x03\x03", true, false, false);
                if (_tools != null && !IsLoaded(doc)) LoadScript(doc);
                doc.SendStringToExecute(_command + " ", true, false, true);
            }
        }

        private static void Write(string text) =>
            AcadApp.DocumentManager.MdiActiveDocument?.Editor.WriteMessage("\n" + text + "\n");
    }
}
