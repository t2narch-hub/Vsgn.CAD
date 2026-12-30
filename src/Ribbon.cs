using System;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Autodesk.AutoCAD.Runtime;
using Autodesk.Windows;
using AcadApp = Autodesk.AutoCAD.ApplicationServices.Application;

[assembly: ExtensionApplication(typeof(VsgnCad.RibbonLoader))]
[assembly: CommandClass(typeof(VsgnCad.Commands))]

namespace VsgnCad
{
    public class RibbonLoader : IExtensionApplication
    {
        private const string TabId = "VSGN_CAD_TAB";

        public void Initialize()
        {
            AcadApp.Idle += OnIdle;
            // Switching workspace rebuilds the ribbon and drops custom tabs
            AcadApp.SystemVariableChanged += (s, e) =>
            {
                if (string.Equals(e.Name, "WSCURRENT", StringComparison.OrdinalIgnoreCase))
                {
                    AcadApp.Idle -= OnIdle;
                    AcadApp.Idle += OnIdle;
                }
            };
        }

        public void Terminate() { }

        private static void OnIdle(object? sender, EventArgs e)
        {
            var ribbon = ComponentManager.Ribbon;
            if (ribbon == null) return; // Not built yet: try again on the next idle
            AcadApp.Idle -= OnIdle;
            try
            {
                if (ribbon.FindTab(TabId) == null) ribbon.Tabs.Add(BuildTab());
            }
            catch (System.Exception ex)
            {
                AcadApp.DocumentManager.MdiActiveDocument?.Editor
                    .WriteMessage("\nVsgn.CAD: could not create the ribbon tab. " + ex.Message + "\n");
            }
        }

        private static RibbonTab BuildTab()
        {
            var source = new RibbonPanelSource { Title = "Units & Scale" };
            source.Items.Add(Button("Drawing\nUnits", "Drawing Units", Commands.UnitsCommand,
                "Changes the units of the current drawing.",
                "Choose millimeters, centimeters, meters, inches or feet. Model space objects can be rescaled to match the new unit.",
                Icons.Units(32), Icons.Units(16)));
            source.Items.Add(Button("Scale by\n2 Points", "Scale by 2 Points", Commands.ScaleCommand,
                "Scales objects so that a picked distance matches an exact value.",
                "Select objects, pick two points, then enter the correct distance. The first point stays in place.",
                Icons.Scale(32), Icons.Scale(16)));

            var tab = new RibbonTab { Title = "Vsgn.CAD", Id = TabId };
            tab.Panels.Add(new RibbonPanel { Source = source });

            var cleanup = new RibbonPanelSource { Title = "Cleanup" };
            cleanup.Items.Add(Button("Remove\nSolids", "Remove Solids", Commands.RemoveSolidsCommand,
                "Finds and deletes solid hatches in the current drawing.",
                "Shows how many solid hatches are in model space, layouts and block definitions, then deletes the ones you choose.",
                Icons.RemoveSolids(32), Icons.RemoveSolids(16)));
            tab.Panels.Add(new RibbonPanel { Source = cleanup });
            return tab;
        }

        private static RibbonButton Button(string text, string title, string command,
            string summary, string details, ImageSource large, ImageSource small)
        {
            return new RibbonButton
            {
                Id = "VSGN_" + command,
                Text = text,
                ShowText = true,
                ShowImage = true,
                Size = RibbonItemSize.Large,
                Orientation = Orientation.Vertical,
                LargeImage = large,
                Image = small,
                CommandHandler = new RunCommand(command),
                ToolTip = new RibbonToolTip
                {
                    Title = title,
                    Content = summary,
                    ExpandedContent = details,
                    Command = command,
                    IsHelpEnabled = false
                }
            };
        }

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
                var cancel = string.IsNullOrEmpty(doc.CommandInProgress) ? "" : "\x03\x03";
                doc.SendStringToExecute(cancel + "_" + _command + " ", true, false, true);
            }
        }
    }
}
