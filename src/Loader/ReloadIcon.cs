using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace VsgnCad.Loader
{
    internal static class ReloadIcon
    {
        // Two arrows chasing each other in a circle, on a 32x32 grid
        private const string Data = "M5,14 A11.5,11.5 0 0 1 26,10 M26,3.5 V10 H19.5 M27,18 A11.5,11.5 0 0 1 6,22 M6,28.5 V22 H12.5";

        public static ImageSource Create(int size)
        {
            var visual = new DrawingVisual();
            using (var dc = visual.RenderOpen())
            {
                dc.PushTransform(new ScaleTransform(size / 32.0, size / 32.0));
                var pen = new Pen(new SolidColorBrush(Color.FromRgb(0x3D, 0xA5, 0xF4)), 2.5)
                {
                    StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round
                };
                dc.DrawGeometry(null, pen, Geometry.Parse(Data));
                dc.Pop();
            }
            var bmp = new RenderTargetBitmap(size * 2, size * 2, 192, 192, PixelFormats.Pbgra32);
            bmp.Render(visual);
            bmp.Freeze();
            return bmp;
        }
    }
}
