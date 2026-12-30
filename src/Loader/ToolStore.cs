using System;
using System.IO;
using System.Reflection;
using System.Security.Cryptography;

namespace VsgnCad.Loader
{
    internal sealed record ToolFile(string Path, Version Version, string Hash);

    /// <summary>
    /// Finds the Tools DLL in the bundle. AutoCAD locks the file it loads, so a copy in the Cache folder
    /// is loaded and the original can be replaced at any time. Nothing here uses the network.
    /// </summary>
    internal sealed class ToolStore
    {
        public const string DllName = "Vsgn.CAD.Tools.dll";
        private readonly string _cache;

        /// <summary>The file to replace when there is a new version.</summary>
        public string Source { get; }

        /// <param name="bundle">Path of Vsgn.CAD.bundle</param>
        /// <param name="year">2025 or 2027</param>
        public ToolStore(string bundle, string year)
        {
            bundle = Path.GetFullPath(bundle); // Same separators everywhere, so paths compare equal
            Source = Path.Combine(bundle, "Tools", year, DllName);
            _cache = Path.Combine(bundle, "Cache", year);
        }

        public string SourceHash()
        {
            using var stream = File.OpenRead(Source);
            return Convert.ToHexString(SHA256.HashData(stream));
        }

        /// <summary>Copies the current Tools DLL to its own cache folder and returns the copy.</summary>
        public ToolFile Prepare()
        {
            var hash = SourceHash();
            var target = Path.Combine(_cache, hash.Substring(0, 16), DllName);
            if (!File.Exists(target))
            {
                Directory.CreateDirectory(Path.GetDirectoryName(target)!);
                var temp = target + "." + Environment.ProcessId + ".part";
                File.Copy(Source, temp, true);
                File.Move(temp, target, true);
            }
            return new ToolFile(target, AssemblyName.GetAssemblyName(target).Version!, hash);
        }

        public void CleanCache(ToolFile keep)
        {
            if (!Directory.Exists(_cache)) return;
            var keepDir = Path.GetDirectoryName(keep.Path);
            foreach (var dir in Directory.GetDirectories(_cache))
            {
                if (string.Equals(dir, keepDir, StringComparison.OrdinalIgnoreCase)) continue;
                try { Directory.Delete(dir, true); }
                catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { } // In use by another AutoCAD
            }
        }
    }
}
