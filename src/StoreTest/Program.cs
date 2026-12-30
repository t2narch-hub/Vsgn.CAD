using System;
using System.IO;
using System.Linq;
using System.Runtime.Loader;
using VsgnCad.Loader;

// Args: DLL of version A, DLL of version B, empty work folder
void Check(bool ok, string what)
{
    Console.WriteLine((ok ? "ok    " : "FAIL  ") + what);
    if (!ok) Environment.Exit(1);
}

var store = new ToolStore(args[2], "2025");
Directory.CreateDirectory(Path.GetDirectoryName(store.Source)!);
File.Copy(args[0], store.Source, true);

var a = store.Prepare();
var loadedA = new AssemblyLoadContext("A").LoadFromAssemblyPath(a.Path);
Check(loadedA.GetName().Version == a.Version, "version A loaded: " + a.Version);
Check(store.SourceHash() == a.Hash, "unchanged file is recognised");

File.Copy(args[1], store.Source, true);
Check(true, "source can be overwritten while version A is loaded");
Check(store.SourceHash() != a.Hash, "new file is detected");

var b = store.Prepare();
var loadedB = new AssemblyLoadContext("B").LoadFromAssemblyPath(b.Path);
Check(loadedB.GetName().Version == b.Version && b.Version != a.Version, "version B loaded beside A: " + b.Version);

store.CleanCache(b);
Check(File.Exists(a.Path) && File.Exists(b.Path), "cleanup skips files in use");
var spare = Path.Combine(Path.GetDirectoryName(Path.GetDirectoryName(b.Path))!, "old");
Directory.CreateDirectory(spare);
store.CleanCache(b);
Check(!Directory.Exists(spare) && File.Exists(b.Path), "cleanup removes unused copies only");
