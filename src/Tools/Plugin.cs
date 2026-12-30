using System;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Autodesk.AutoCAD.Runtime;
using Autodesk.Windows;
using AcadApp = Autodesk.AutoCAD.ApplicationServices.Application;
using AcadUtils = Autodesk.AutoCAD.Internal.Utils;

namespace VsgnCad
{
    /// <summary>
    /// Entry point called by the loader. Commands are added here by hand instead of with [CommandMethod],
    /// so that they can be removed again when a new version replaces this one.
    /// </summary>
    public static class Plugin
    {
        private const string Group = "VSGN_CAD";

        private static readonly (string Name, CommandFlags Flags, Action<Commands> Run)[] All =
        {
            (Commands.UnitsCommand, CommandFlags.Modal, c => c.QuickUnits()),
            (Commands.ScaleCommand, CommandFlags.UsePickSet | CommandFlags.Redraw, c => c.ScaleByTwoPoints()),
            (Commands.RemoveSolidsCommand, CommandFlags.Modal, c => c.RemoveSolids())
        };

        public static void Register()
        {
            foreach (var command in All)
            {
                var run = command.Run;
                AcadUtils.AddCommand(Group, command.Name, command.Name, command.Flags, () => run(new Commands()));
            }
        }

        public static void Unregister()
        {
            foreach (var command in All) AcadUtils.RemoveCommand(Group, command.Name);
        }

        public static void AddPanels(RibbonTab tab)
        {
            var scale = VisualTreeHelper.GetDpi(ComponentManager.Ribbon).DpiScaleX;
            var light = Convert.ToInt32(AcadApp.GetSystemVariable("COLORTHEME")) == 1;
            var icons = new Icons(scale, light);
            AddPanel(tab, "Units & Scale",
                Button("Drawing\nUnits", "Drawing Units", Commands.UnitsCommand,
                    "Changes the units of the current drawing.",
                    "Choose millimeters, centimeters, meters, inches or feet. Model space objects can be rescaled to match the new unit.",
                    icons.Units(32), icons.Units(16)),
                Button("Scale by\n2 Points", "Scale by 2 Points", Commands.ScaleCommand,
                    "Scales objects so that a picked distance matches an exact value.",
                    "Select objects, pick two points, then enter the correct distance. The first point stays in place.",
                    icons.Scale(32), icons.Scale(16)));
            AddPanel(tab, "Cleanup",
                Button("Remove\nSolids", "Remove Solids", Commands.RemoveSolidsCommand,
                    "Finds and deletes solid hatches in the current drawing.",
                    "Shows how many solid hatches are in model space, layouts and block definitions, then deletes the ones you choose.",
                    icons.RemoveSolids(32), icons.RemoveSolids(16)));
        }

        private static void AddPanel(RibbonTab tab, string title, params RibbonButton[] buttons)
        {
            var source = new RibbonPanelSource { Title = title };
            foreach (var button in buttons) source.Items.Add(button);
            tab.Panels.Add(new RibbonPanel { Source = source });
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
