using System.Windows.Media;

namespace VsgnCad.Loader
{
    internal static class ReloadIcon
    {
        // Two arrows chasing each other in a circle
        public static ImageSource Create(int size, double scale) => IconCanvas.Render(size, scale, c =>
        {
            var blue = IconCanvas.Rgb(0x4DB2F7);
            c.Path("M5.5,15 A10.5,10.5 0 0 1 23.5,8.6 M26.5,17 A10.5,10.5 0 0 1 8.5,23.4", blue, 2.6);
            c.Path("M28,3 V13 H18 Z M4,29 V19 H14 Z", null, 0, blue);
        });
    }
}
