using System;
using System.Linq;
using System.Reflection;
using System.Runtime.Loader;
using Autodesk.Windows;

namespace VsgnCad.Loader
{
    /// <summary>
    /// One loaded version of the Tools DLL. The contract is the public static class VsgnCad.Plugin
    /// with Register(), Unregister() and AddPanels(RibbonTab).
    /// </summary>
    internal sealed class ToolHost
    {
        /// <summary>Raise together with loaderApi in build.yml when the contract changes.</summary>
        public const int Api = 1;

        private readonly Action _register, _unregister;
        private readonly Action<RibbonTab> _addPanels;

        public InstalledTools Tools { get; }

        public ToolHost(InstalledTools tools)
        {
            Tools = tools;
            var type = new ToolContext().LoadFromAssemblyPath(tools.Path).GetType("VsgnCad.Plugin", true)!;
            _register = type.GetMethod("Register")!.CreateDelegate<Action>();
            _unregister = type.GetMethod("Unregister")!.CreateDelegate<Action>();
            _addPanels = type.GetMethod("AddPanels")!.CreateDelegate<Action<RibbonTab>>();
        }

        public void Register() => _register();
        public void Unregister() => _unregister();
        public void AddPanels(RibbonTab tab) => _addPanels(tab);

        /// <summary>A separate context lets a new version load beside the old one.</summary>
        private sealed class ToolContext : AssemblyLoadContext
        {
            public ToolContext() : base("Vsgn.CAD.Tools") { }

            // Use the AutoCAD assemblies that are already loaded
            protected override Assembly? Load(AssemblyName name) =>
                AppDomain.CurrentDomain.GetAssemblies().FirstOrDefault(a =>
                    GetLoadContext(a) == Default && a.GetName().Name == name.Name);
        }
    }
}
