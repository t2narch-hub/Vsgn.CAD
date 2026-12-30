using System;
using System.Windows;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace VsgnCad
{
    /// <summary>
    /// Draws on a 32x32 grid and snaps straight edges to whole screen pixels, which keeps icons sharp
    /// at every size and Windows display scale.
    /// </summary>
    internal sealed class IconCanvas
    {
        private readonly DrawingContext _dc;
        private readonly double _k; // Screen pixels per grid unit

        private IconCanvas(DrawingContext dc, double k) { _dc = dc; _k = k; }

        /// <param name="size">32 or 16</param>
        /// <param name="scale">Windows display scale, 1.0 = 100%</param>
        public static ImageSource Render(int size, double scale, Action<IconCanvas> draw)
        {
            var pixels = (int)Math.Round(size * scale);
            var visual = new DrawingVisual();
            using (var dc = visual.RenderOpen())
            {
                dc.PushTransform(new ScaleTransform(1 / scale, 1 / scale));
                draw(new IconCanvas(dc, pixels / 32.0));
                dc.Pop();
            }
            var bmp = new RenderTargetBitmap(pixels, pixels, 96 * scale, 96 * scale, PixelFormats.Pbgra32);
            bmp.Render(visual);
            bmp.Freeze();
            return bmp;
        }

        public static Color Rgb(uint rgb) => Color.FromRgb((byte)(rgb >> 16), (byte)(rgb >> 8), (byte)rgb);
        public static Color Fade(Color c, double opacity) => Color.FromArgb((byte)(255 * opacity), c.R, c.G, c.B);

        private double Width(double w) => Math.Max(1, Math.Round(w * _k));

        /// <summary>Pixel position of the centre of a line that is w pixels wide.</summary>
        private double Snap(double v, double w) => Math.Round(v * _k - w / 2) + w / 2;

        public void Fill(Color c, double x1, double y1, double x2, double y2) =>
            _dc.DrawRectangle(new SolidColorBrush(c), null, new Rect(
                new Point(Math.Round(x1 * _k), Math.Round(y1 * _k)), new Point(Math.Round(x2 * _k), Math.Round(y2 * _k))));

        public void Box(Color stroke, double w, double x1, double y1, double x2, double y2, Color? fill = null)
        {
            var p = Width(w);
            _dc.DrawRectangle(fill == null ? null : new SolidColorBrush(fill.Value), new Pen(new SolidColorBrush(stroke), p),
                new Rect(new Point(Snap(x1, p), Snap(y1, p)), new Point(Snap(x2, p), Snap(y2, p))));
        }

        /// <summary>Horizontal or vertical line with square ends.</summary>
        public void Line(Color c, double w, double x1, double y1, double x2, double y2)
        {
            var p = Width(w);
            var a = new Point(Snap(x1, p), Snap(y1, p));
            var b = new Point(Snap(x2, p), Snap(y2, p));
            _dc.DrawRectangle(new SolidColorBrush(c), null,
                new Rect(new Point(a.X - p / 2, a.Y - p / 2), new Point(b.X + p / 2, b.Y + p / 2)));
        }

        /// <summary>Dashed horizontal or vertical line. Dashes start and end on both corners.</summary>
        public void Dashes(Color c, double w, double x1, double y1, double x2, double y2, int count)
        {
            var p = Width(w);
            var horizontal = y1 == y2;
            var start = Snap(horizontal ? x1 : y1, p) - p / 2;
            var end = Snap(horizontal ? x2 : y2, p) + p / 2;
            var across = Snap(horizontal ? y1 : x1, p) - p / 2;
            // count dashes and count-1 gaps, a gap being 2/3 of a dash
            var unit = (end - start) / (count + (count - 1) * 2.0 / 3.0);
            for (var i = 0; i < count; i++)
            {
                var from = Math.Round(start + i * unit * 5 / 3);
                var to = i == count - 1 ? end : Math.Round(start + i * unit * 5 / 3 + unit);
                _dc.DrawRectangle(new SolidColorBrush(c), null, horizontal
                    ? new Rect(from, across, to - from, p) : new Rect(across, from, p, to - from));
            }
        }

        /// <summary>Ring centred on a point where lines of width lineWidth meet.</summary>
        public void Ring(Color c, double w, double x, double y, double radius, double lineWidth)
        {
            var p = Width(lineWidth);
            _dc.DrawEllipse(null, new Pen(new SolidColorBrush(c), Math.Max(1, w * _k)),
                new Point(Snap(x, p), Snap(y, p)), radius * _k, radius * _k);
        }

        /// <summary>Everything drawn by the action stays outside the given discs.</summary>
        public void Outside(double lineWidth, double radius, Point[] centers, Action draw)
        {
            var p = Width(lineWidth);
            Geometry area = new RectangleGeometry(new Rect(-1, -1, 34 * _k, 34 * _k));
            foreach (var c in centers)
                area = Geometry.Combine(area, new EllipseGeometry(new Point(Snap(c.X, p), Snap(c.Y, p)), radius * _k, radius * _k),
                    GeometryCombineMode.Exclude, null);
            _dc.PushClip(area);
            draw();
            _dc.Pop();
        }

        /// <summary>Free path in grid units, for diagonals and curves.</summary>
        public void Path(string data, Color? stroke, double w, Color? fill = null)
        {
            var geometry = Geometry.Parse(data).Clone();
            geometry.Transform = new ScaleTransform(_k, _k);
            var pen = stroke == null ? null : new Pen(new SolidColorBrush(stroke.Value), Math.Max(1, w * _k))
            {
                StartLineCap = PenLineCap.Flat, EndLineCap = PenLineCap.Flat, LineJoin = PenLineJoin.Miter
            };
            _dc.DrawGeometry(fill == null ? null : new SolidColorBrush(fill.Value), pen, geometry);
        }
    }
}
