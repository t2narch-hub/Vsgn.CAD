using System;
using System.IO;
using System.Linq;
using VsgnCad.Loader;

// Runs the loader's real download code against the published release.
// Args: expected version, folder that holds an older bundled Tools DLL
var expected = Version.Parse(args[0]);
var store = new ToolStore(args[1]);
void Check(bool ok, string what)
{
    Console.WriteLine((ok ? "ok    " : "FAIL  ") + what);
    if (!ok) Environment.Exit(1);
}

var before = store.Installed();
Check(before.Count == 1 && before[0].Version < expected, "only the older bundled version is installed");
var latest = store.GetLatest();
Check(latest.Version == expected, "manifest reports " + latest.Version);
var path = store.Download(latest);
Check(File.Exists(path), "downloaded and hash verified");
Check(store.Download(latest) == path, "second download reuses the file");
Check(store.Installed()[0].Path == path && store.Installed()[0].Version == expected, "new version is picked first");
var bad = latest with { Sha256 = new string('0', 64), Version = new Version(99, 0, 0) };
try { store.Download(bad); Check(false, "bad hash rejected"); }
catch (InvalidDataException) { Check(true, "bad hash rejected"); }
Check(store.Installed().All(t => t.Version <= expected), "rejected file was not kept");
store.RemoveOldUpdates(path);
Check(store.Installed().Count == 2, "current update and bundled copy are kept");
store.RemoveOldUpdates(before[0].Path);
Check(store.Installed().Count == 1, "unused update removed");
