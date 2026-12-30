using System.Windows;
using System.Windows.Controls;
using Autodesk.AutoCAD.DatabaseServices;

namespace VsgnCad
{
    internal sealed class UnitsDialog : Window
    {
        private readonly ComboBox _from = new ComboBox { ItemsSource = Unit.All, Margin = new Thickness(0, 4, 0, 12) };
        private readonly ComboBox _to = new ComboBox { ItemsSource = Unit.All, Margin = new Thickness(0, 4, 0, 12) };
        private readonly CheckBox _scale = new CheckBox { Content = "Scale model space objects to the new unit" };

        public Unit? From => _from.SelectedItem as Unit;
        public Unit? To => _to.SelectedItem as Unit;
        public bool ScaleObjects => _scale.IsChecked == true;

        public UnitsDialog(UnitsValue current, bool inModelTab)
        {
            Title = "Drawing Units";
            Width = 340;
            SizeToContent = SizeToContent.Height;
            ResizeMode = ResizeMode.NoResize;
            ShowInTaskbar = false;
            WindowStartupLocation = WindowStartupLocation.CenterOwner;

            var known = Unit.Find(current);
            _from.SelectedItem = known;
            _to.SelectedItem = known ?? Unit.All[0];
            // The source unit is only a question when the drawing does not state one we know
            _from.IsEnabled = known == null;
            _scale.IsEnabled = inModelTab;

            var panel = new StackPanel { Margin = new Thickness(16) };
            panel.Children.Add(new TextBlock
            {
                Text = known != null ? "Current unit"
                     : current == UnitsValue.Undefined ? "Current unit (not set - choose what it was drawn in)"
                     : "Current unit (" + current + " - choose what it was drawn in)",
                TextWrapping = TextWrapping.Wrap
            });
            panel.Children.Add(_from);
            panel.Children.Add(new TextBlock { Text = "New unit" });
            panel.Children.Add(_to);
            panel.Children.Add(_scale);
            panel.Children.Add(new TextBlock
            {
                Text = inModelTab
                    ? "Leave unchecked to change the unit setting only."
                    : "Switch to the Model tab to scale objects.",
                Opacity = 0.7,
                TextWrapping = TextWrapping.Wrap,
                Margin = new Thickness(20, 4, 0, 0)
            });

            var ok = new Button { Content = "OK", Width = 80, IsDefault = true, Margin = new Thickness(0, 0, 8, 0) };
            var cancel = new Button { Content = "Cancel", Width = 80, IsCancel = true };
            ok.Click += (s, e) =>
            {
                if (ScaleObjects && From == null)
                {
                    MessageBox.Show(this, "Choose the current unit before scaling.", Title,
                        MessageBoxButton.OK, MessageBoxImage.Information);
                    return;
                }
                DialogResult = true;
            };
            var buttons = new StackPanel
            {
                Orientation = Orientation.Horizontal,
                HorizontalAlignment = HorizontalAlignment.Right,
                Margin = new Thickness(0, 16, 0, 0)
            };
            buttons.Children.Add(ok);
            buttons.Children.Add(cancel);
            panel.Children.Add(buttons);
            Content = panel;
        }
    }
}
