using System.Windows;
using System.Windows.Media;

namespace VsgnCad
{
    /// <summary>Original icons, drawn on a 32x32 grid.</summary>
    internal sealed class Icons
    {
        private static readonly Color Blue = IconCanvas.Rgb(0x4DB2F7);
        private static readonly Color Red = IconCanvas.Rgb(0xF2605C);
        private readonly double _scale;
        private readonly Color _main, _soft, _tick;

        public Icons(double scale, bool lightTheme)
        {
            _scale = scale;
            _main = IconCanvas.Rgb(lightTheme ? 0x3B4453u : 0xFFFFFFu);
            _soft = IconCanvas.Rgb(lightTheme ? 0x7B8794u : 0xAEB8C4u);
            _tick = IconCanvas.Rgb(lightTheme ? 0xFFFFFFu : 0x2F3744u);
        }

        // Sheet with a folded corner turning into line work
        public ImageSource Pdf(int size) => IconCanvas.Render(size, _scale, c =>
        {
            c.Path("M4,3 H14.5 L20,8.5 V26 H4 Z", _main, 1.8, IconCanvas.Fade(_main, 0.18));
            c.Fill(Red, 1, 11, 15, 18);
            c.Line(Blue, 2, 12, 23, 24, 23);
            c.Path("M23,17.5 L31,23 L23,28.5 Z", null, 0, Blue);
        });

        // Swap arrows above a ruler
        public ImageSource Units(int size) => IconCanvas.Render(size, _scale, c =>
        {
            c.Line(Blue, 2, 4, 6, 23, 6);
            c.Path("M22,1.5 L29,6 L22,10.5 Z", null, 0, Blue);
            c.Line(Blue, 2, 9, 14, 28, 14);
            c.Path("M10,9.5 L3,14 L10,18.5 Z", null, 0, Blue);
            c.Fill(_soft, 2, 20, 31, 30);
            for (var i = 0; i < 7; i++) c.Line(_tick, 1, 4.5 + i * 4, 20.5, 4.5 + i * 4, i % 2 == 0 ? 25.5 : 23.5);
        });

        // Small solid square growing into a dashed one, measured by two picked points
        public ImageSource Scale(int size) => IconCanvas.Render(size, _scale, c =>
        {
            const double l = 5, r = 27, t = 6, b = 28;
            var points = new[] { new Point(l, t), new Point(r, t) };
            c.Outside(2, 3, points, () =>
            {
                c.Dashes(_soft, 1, l, t, l, b, 5);
                c.Dashes(_soft, 1, r, t, r, b, 5);
                c.Dashes(_soft, 1, l, b, r, b, 5);
                c.Box(_main, 2, l, t, 17, 18, IconCanvas.Fade(_main, 0.18));
                c.Line(Blue, 2, l, t, r, t);
            });
            foreach (var p in points) c.Ring(Blue, 1.7, p.X, p.Y, 3, 2);
        });

        // Dimension with a large letter above the line
        public ImageSource Dim(int size) => IconCanvas.Render(size, _scale, c =>
        {
            c.Line(_soft, 1, 3.5, 15.5, 3.5, 29.5);
            c.Line(_soft, 1, 28.5, 15.5, 28.5, 29.5);
            c.Line(Blue, 2, 9, 24, 23, 24);
            c.Path("M4,24 L11,19.5 V28.5 Z M28,24 L21,19.5 V28.5 Z", null, 0, Blue);
            c.Path("M10,17 L16,3 L22,17 M12.4,12 H19.6", _main, 2.2);
        });

        // Solid fill with a delete cross
        public ImageSource RemoveSolids(int size) => IconCanvas.Render(size, _scale, c =>
        {
            c.Box(_main, 1, 3.5, 3.5, 22.5, 22.5, _soft);
            // Gap around the cross keeps it readable on the fill
            c.Path("M18,18 L29,29 M29,18 L18,29", _tick, 5.5);
            c.Path("M18.5,18.5 L28.5,28.5 M28.5,18.5 L18.5,28.5", Red, 3);
        });
    }
}
