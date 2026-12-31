using System;
using System.IO;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using VsgnCad;
using VsgnCad.Loader;

// Prints every icon as a base64 PNG, for the Tools/Icons folder
internal static class Program
{
    [STAThread]
    private static void Main()
    {
        foreach (var light in new[] { false, true })
            foreach (var scale in new[] { 1.0, 1.25, 1.5, 2.0 })
                foreach (var size in new[] { 32, 16 })
                {
                    var icons = new Icons(scale, light);
                    var tag = (light ? "light" : "dark") + "_" + (int)(scale * 100) + "_" + size;
                    Print("pdf_" + tag, icons.Pdf(size));
                    Print("units_" + tag, icons.Units(size));
                    Print("scale_" + tag, icons.Scale(size));
                    Print("dim_" + tag, icons.Dim(size));
                    Print("solids_" + tag, icons.RemoveSolids(size));
                    Print("reload_" + tag, ReloadIcon.Create(size, scale));
                }
    }

    private static void Print(string name, ImageSource image)
    {
        var encoder = new PngBitmapEncoder();
        encoder.Frames.Add(BitmapFrame.Create((BitmapSource)image));
        using var stream = new MemoryStream();
        encoder.Save(stream);
        Console.WriteLine("ICON " + name + " " + Convert.ToBase64String(stream.ToArray()));
    }
}
