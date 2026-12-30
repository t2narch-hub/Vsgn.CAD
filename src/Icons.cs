using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace VsgnCad
{
    /// <summary>Vector icons on a 32x32 grid, readable on the dark and light themes.</summary>
    internal static class Icons
    {
        private static readonly Color Gray = Color.FromRgb(0x9A, 0xA5, 0xB1);
        private static readonly Color Blue = Color.FromRgb(0x3D, 0xA5, 0xF4);

        // Ruler with a pair of swap arrows
        private const string UnitsGray = "M3,18 H29 V28 H3 Z M8,18 V22 M13,18 V24 M18,18 V22 M23,18 V24";
        private const string UnitsBlue = "M5,6 H26 M22,2.5 L26,6 L22,9.5 M27,12.5 H6 M10,9 L6,12.5 L10,16";
        // Object, two pick points and the measured line
        private const string ScaleGray = "M4,14 H18 V28 H4 Z";
        private const string ScaleBlue = "M4,14 L27,5 M1.5,14 A2.5,2.5 0 1 0 6.5,14 A2.5,2.5 0 1 0 1.5,14 Z "
                                       + "M24.5,5 A2.5,2.5 0 1 0 29.5,5 A2.5,2.5 0 1 0 24.5,5 Z M21,21 L28,28 M28,22.5 V28 H22.5";

        public static ImageSource Units(int size) => Render(size, UnitsGray, UnitsBlue);
        public static ImageSource Scale(int size) => Render(size, ScaleGray, ScaleBlue);

        private static ImageSource Render(int size, string gray, string blue)
        {
            var visual = new DrawingVisual();
            using (var dc = visual.RenderOpen())
            {
                dc.PushTransform(new ScaleTransform(size / 32.0, size / 32.0));
                Stroke(dc, gray, Gray);
                Stroke(dc, blue, Blue);
                dc.Pop();
            }
            // Twice the pixels at 192 dpi keeps the icon sharp on high-dpi screens
            var bmp = new RenderTargetBitmap(size * 2, size * 2, 192, 192, PixelFormats.Pbgra32);
            bmp.Render(visual);
            bmp.Freeze();
            return bmp;
        }

        private static void Stroke(DrawingContext dc, string path, Color color)
        {
            var pen = new Pen(new SolidColorBrush(color), 2)
            {
                StartLineCap = PenLineCap.Round,
                EndLineCap = PenLineCap.Round,
                LineJoin = PenLineJoin.Round
            };
            dc.DrawGeometry(null, pen, Geometry.Parse(path));
        }
    }
}
