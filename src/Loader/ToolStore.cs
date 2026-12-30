using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Reflection;
using System.Security.Cryptography;
using System.Text.Json;
using System.Threading.Tasks;

namespace VsgnCad.Loader
{
    internal sealed record InstalledTools(string Path, Version Version);
    internal sealed record LatestTools(Version Version, int LoaderApi, string Notes, string File, string Sha256);

    /// <summary>Keeps the Tools DLLs inside the bundle folder and fetches new ones from GitHub Releases.</summary>
    internal sealed class ToolStore
    {
        public const string DllName = "Vsgn.CAD.Tools.dll";
        private const string BaseUrl = "https://github.com/t2narch-hub/Vsgn.CAD/releases/latest/download/";
#if NET10_0_OR_GREATER
        private const string Platform = "2027";
#else
        private const string Platform = "2025";
#endif
        private readonly string _root;
        private string Updates => Path.Combine(_root, "Updates");

        public ToolStore(string root) { _root = Path.GetFullPath(root); } // Same separators everywhere, so paths compare equal

        /// <summary>The bundled copy plus downloaded updates, newest first.</summary>
        public List<InstalledTools> Installed()
        {
            var paths = new List<string> { Path.Combine(_root, "Tools", DllName) };
            if (Directory.Exists(Updates))
                paths.AddRange(Directory.GetDirectories(Updates).Select(d => Path.Combine(d, DllName)));

            var result = new List<InstalledTools>();
            foreach (var path in paths.Where(File.Exists))
            {
                try { result.Add(new InstalledTools(path, Normalize(AssemblyName.GetAssemblyName(path).Version!))); }
                catch (Exception e) when (e is BadImageFormatException || e is IOException) { }
            }
            return result.OrderByDescending(t => t.Version).ToList();
        }

        public LatestTools GetLatest()
        {
            using var json = JsonDocument.Parse(Fetch("latest.json"));
            var root = json.RootElement;
            var file = root.GetProperty("files").GetProperty(Platform);
            return new LatestTools(
                Normalize(Version.Parse(root.GetProperty("version").GetString()!)),
                root.GetProperty("loaderApi").GetInt32(),
                root.GetProperty("notes").GetString() ?? "",
                file.GetProperty("name").GetString()!,
                file.GetProperty("sha256").GetString()!);
        }

        /// <summary>Saves the update in its own folder, so the DLL in use is never overwritten.</summary>
        public string Download(LatestTools latest)
        {
            var target = Path.Combine(Updates, latest.Version.ToString(3), DllName);
            if (File.Exists(target) && Matches(File.ReadAllBytes(target), latest)) return target;

            var bytes = Fetch(latest.File);
            if (!Matches(bytes, latest))
                throw new InvalidDataException("The downloaded file is incomplete or was changed. Please try again.");
            Directory.CreateDirectory(Path.GetDirectoryName(target)!);
            var temp = target + ".part";
            File.WriteAllBytes(temp, bytes);
            File.Move(temp, target, true);
            return target;
        }

        public void RemoveOldUpdates(string keepPath)
        {
            if (!Directory.Exists(Updates)) return;
            var keep = Path.GetDirectoryName(keepPath);
            foreach (var dir in Directory.GetDirectories(Updates))
            {
                if (string.Equals(dir, keep, StringComparison.OrdinalIgnoreCase)) continue;
                try { Directory.Delete(dir, true); }
                catch (Exception e) when (e is IOException || e is UnauthorizedAccessException) { } // In use by another AutoCAD
            }
        }

        private static bool Matches(byte[] bytes, LatestTools latest) =>
            string.Equals(Convert.ToHexString(SHA256.HashData(bytes)), latest.Sha256, StringComparison.OrdinalIgnoreCase);

        private static Version Normalize(Version v) => new Version(v.Major, v.Minor, Math.Max(v.Build, 0));

        private static byte[] Fetch(string file)
        {
            using var handler = new HttpClientHandler { DefaultProxyCredentials = CredentialCache.DefaultCredentials };
            using var client = new HttpClient(handler) { Timeout = TimeSpan.FromSeconds(20) };
            // Off the UI thread, so waiting here cannot deadlock
            return Task.Run(() => client.GetByteArrayAsync(BaseUrl + file)).GetAwaiter().GetResult();
        }
    }
}
