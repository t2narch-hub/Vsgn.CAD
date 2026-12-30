using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Controls;

namespace VsgnCad
{
    internal sealed class RemoveSolidsDialog : Window
    {
        private readonly List<SolidHatch> _found;
        private readonly CheckBox _model, _layouts, _blocks, _locked;
        private readonly Button _delete = new Button { MinWidth = 100, Padding = new Thickness(8, 2, 8, 2), IsDefault = true, Margin = new Thickness(0, 0, 8, 0) };

        public RemoveSolidsDialog(List<SolidHatch> found)
        {
            _found = found;
            Title = "Remove Solids";
            Width = 360;
            SizeToContent = SizeToContent.Height;
            ResizeMode = ResizeMode.NoResize;
            ShowInTaskbar = false;
            WindowStartupLocation = WindowStartupLocation.CenterOwner;

            _model = Option("Model space", found.Count(h => h.Place == HatchPlace.Model), true);
            _layouts = Option("Layouts", found.Count(h => h.Place == HatchPlace.Layout), true);
            _blocks = Option("Block definitions", found.Count(h => h.Place == HatchPlace.Block), true);
            _locked = Option("Include locked layers", found.Count(h => h.Locked), false);
            _locked.Margin = new Thickness(0, 12, 0, 0);

            var panel = new StackPanel { Margin = new Thickness(16) };
            panel.Children.Add(new TextBlock
            {
                Text = found.Count + " solid hatch(es) found. Delete from:",
                Margin = new Thickness(0, 0, 0, 4)
            });
            foreach (var box in new[] { _model, _layouts, _blocks, _locked }) panel.Children.Add(box);
            panel.Children.Add(new TextBlock
            {
                Text = "Deleting from a block definition changes every insert of that block. "
                     + "Boundaries, pattern hatches, gradients and xrefs are not affected.",
                TextWrapping = TextWrapping.Wrap,
                Opacity = 0.7,
                Margin = new Thickness(0, 12, 0, 0)
            });

            _delete.Click += (s, e) => DialogResult = true;
            var buttons = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Right,
                Margin = new Thickness(0, 16, 0, 0)
            };
            buttons.Children.Add(_delete);
            buttons.Children.Add(new Button { Content = "Cancel", Width = 80, IsCancel = true });
            panel.Children.Add(buttons);
            Content = panel;
            UpdateCount();
        }

        public List<SolidHatch> Chosen => _found.Where(h =>
            (!h.Locked || _locked.IsChecked == true) &&
            (h.Place == HatchPlace.Model ? _model
             : h.Place == HatchPlace.Layout ? _layouts : _blocks).IsChecked == true).ToList();

        private CheckBox Option(string text, int count, bool check)
        {
            var box = new CheckBox
            {
                Content = text + " (" + count + ")",
                IsEnabled = count > 0,
                IsChecked = check && count > 0,
                Margin = new Thickness(0, 6, 0, 0)
            };
            box.Click += (s, e) => UpdateCount();
            return box;
        }

        private void UpdateCount()
        {
            var count = Chosen.Count;
            _delete.Content = "Delete " + count;
            _delete.IsEnabled = count > 0;
        }
    }
}
