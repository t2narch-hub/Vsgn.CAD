using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Xml.Linq;

namespace VsgnCad.Loader
{
    internal sealed record ToolButton(string Command, string Text, string Title, string Summary, string Details, string Icon);
    internal sealed record ToolPanel(string Title, List<ToolButton> Buttons);

    /// <summary>The contents of the Tools folder: Ribbon.xml, one AutoLISP file and icons.</summary>
    internal sealed class ToolSet
    {
        public string Folder { get; }
        public string Version { get; }
        public string Script { get; }
        public List<ToolPanel> Panels { get; }

        public ToolSet(string folder)
        {
            Folder = Path.GetFullPath(folder);
            var root = XDocument.Load(Path.Combine(Folder, "Ribbon.xml")).Root!;
            Version = Get(root, "version");
            Script = Path.Combine(Folder, Get(root, "script"));
            if (!File.Exists(Script)) throw new FileNotFoundException("File not found: " + Script);
            Panels = root.Elements("Panel").Select(p => new ToolPanel(Get(p, "title"),
                p.Elements("Button").Select(b => new ToolButton(Get(b, "command"), Get(b, "text").Replace("|", "\n"),
                    Get(b, "title"), Get(b, "summary"), Get(b, "details"), Get(b, "icon"))).ToList())).ToList();
        }

        /// <summary>Loads the script and tells it where its folder is.</summary>
        public string LoadExpression =>
            "(progn (setq *vsgn-dir* \"" + Lisp(Folder) + "/\") (load \"" + Lisp(Script) + "\") (princ)) ";

        /// <summary>Icon file for the size, theme and display scale. Null when there is none.</summary>
        public ImageSource? Icon(string name, int size, bool light, double scale)
        {
            var percent = (int)Math.Round(scale * 100);
            var options = new[] { 100, 125, 150, 200 };
            foreach (var p in options.OrderBy(o => o < percent).ThenBy(o => Math.Abs(o - percent)))
            {
                var file = Path.Combine(Folder, "Icons", $"{name}_{(light ? "light" : "dark")}_{p}_{size}.png");
                if (!File.Exists(file)) continue;
                using var stream = new MemoryStream(File.ReadAllBytes(file)); // Keeps the file replaceable
                BitmapSource image = BitmapFrame.Create(stream, BitmapCreateOptions.PreservePixelFormat, BitmapCacheOption.OnLoad);
                image = new FormatConvertedBitmap(image, PixelFormats.Pbgra32, null, 0);
                var stride = image.PixelWidth * 4;
                var pixels = new byte[stride * image.PixelHeight];
                image.CopyPixels(pixels, stride, 0);
                // Exact dpi, because the value stored in a PNG is rounded and would blur the icon
                var dpi = 96.0 * image.PixelWidth / size;
                var result = BitmapSource.Create(image.PixelWidth, image.PixelHeight, dpi, dpi,
                    PixelFormats.Pbgra32, null, pixels, stride);
                result.Freeze();
                return result;
            }
            return null;
        }

        private static string Get(XElement e, string name) =>
            (string?)e.Attribute(name) ?? throw new InvalidDataException("Ribbon.xml: <" + e.Name + "> has no " + name + ".");

        private static string Lisp(string path) => path.Replace('\\', '/');
    }
}
