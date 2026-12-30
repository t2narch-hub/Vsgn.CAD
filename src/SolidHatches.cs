using System;
using System.Collections.Generic;
using System.Linq;
using Autodesk.AutoCAD.DatabaseServices;
using Autodesk.AutoCAD.Runtime;

namespace VsgnCad
{
    internal enum HatchPlace { Model, Layout, Block }

    internal readonly record struct SolidHatch(ObjectId Id, HatchPlace Place, bool Locked);

    internal static class SolidHatches
    {
        /// <summary>Finds solid-fill hatches in model space, layouts and block definitions. Xrefs are left alone.</summary>
        public static List<SolidHatch> Find(Database db)
        {
            var found = new List<SolidHatch>();
            var hatchClass = RXObject.GetClass(typeof(Hatch));
            using (var tr = db.TransactionManager.StartTransaction())
            {
                var modelId = SymbolUtilityServices.GetBlockModelSpaceId(db);
                var table = (BlockTable)tr.GetObject(db.BlockTableId, OpenMode.ForRead);
                foreach (ObjectId blockId in table)
                {
                    var block = (BlockTableRecord)tr.GetObject(blockId, OpenMode.ForRead);
                    if (block.IsFromExternalReference || block.IsDependent) continue;
                    // Graphics that AutoCAD generates for dimensions and tables
                    if (block.Name.StartsWith("*D", StringComparison.OrdinalIgnoreCase) ||
                        block.Name.StartsWith("*T", StringComparison.OrdinalIgnoreCase)) continue;

                    var place = blockId == modelId ? HatchPlace.Model
                              : block.IsLayout ? HatchPlace.Layout
                              : HatchPlace.Block;
                    foreach (ObjectId id in block)
                    {
                        if (!id.ObjectClass.IsDerivedFrom(hatchClass)) continue;
                        var hatch = (Hatch)tr.GetObject(id, OpenMode.ForRead);
                        if (hatch.IsGradient || !hatch.IsSolidFill) continue;
                        var layer = (LayerTableRecord)tr.GetObject(hatch.LayerId, OpenMode.ForRead);
                        found.Add(new SolidHatch(id, place, layer.IsLocked));
                    }
                }
                tr.Commit();
            }
            return found;
        }

        public static void Erase(Database db, IEnumerable<SolidHatch> hatches)
        {
            using (var tr = db.TransactionManager.StartTransaction())
            {
                foreach (var hatch in hatches)
                    tr.GetObject(hatch.Id, OpenMode.ForWrite, false, true).Erase();
                tr.Commit();
            }
        }
    }
}
