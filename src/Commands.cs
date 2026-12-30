using System;
using System.Collections.Generic;
using Autodesk.AutoCAD.ApplicationServices;
using Autodesk.AutoCAD.DatabaseServices;
using Autodesk.AutoCAD.EditorInput;
using Autodesk.AutoCAD.Geometry;
using Autodesk.AutoCAD.Runtime;
using AcadApp = Autodesk.AutoCAD.ApplicationServices.Application;

namespace VsgnCad
{
    public class Commands
    {
        public const string UnitsCommand = "QUICKUNITS";
        public const string ScaleCommand = "SCALE2P";
        public const string RemoveSolidsCommand = "REMOVESOLIDS";

        [CommandMethod(UnitsCommand)]
        public void QuickUnits()
        {
            var doc = AcadApp.DocumentManager.MdiActiveDocument;
            var db = doc.Database;
            var ed = doc.Editor;

            var dialog = new UnitsDialog(db.Insunits, db.TileMode);
            if (AcadApp.ShowModalWindow(dialog) != true || dialog.To == null) return;
            var to = dialog.To;

            if (dialog.ScaleObjects && dialog.From != null)
            {
                var factor = dialog.From.Millimeters / to.Millimeters;
                if (Math.Abs(factor - 1.0) > 1e-12)
                {
                    var count = ScaleModelSpace(doc, factor);
                    ed.WriteMessage("\n{0} object(s) scaled by {1}. Check viewport scales and dimension text size.",
                        count, factor);
                }
            }

            db.Insunits = to.Value;
            // Feet-and-inches display (3, 4) only makes sense for inch drawings
            if (to.IsMetric && (db.Lunits == 3 || db.Lunits == 4))
            {
                db.Lunits = 2;
                ed.WriteMessage("\nLength display changed to Decimal.");
            }
            ed.WriteMessage("\nDrawing units: {0}\n", to.Name);
        }

        [CommandMethod(ScaleCommand, CommandFlags.UsePickSet | CommandFlags.Redraw)]
        public void ScaleByTwoPoints()
        {
            var doc = AcadApp.DocumentManager.MdiActiveDocument;
            var ed = doc.Editor;

            var selection = ed.GetSelection(new PromptSelectionOptions { MessageForAdding = "\nSelect objects to scale: " });
            if (selection.Status != PromptStatus.OK) return;
            var picked = selection.Value.GetObjectIds();
            var ids = OnUnlockedLayers(doc.Database, picked);
            if (ids.Length < picked.Length)
                ed.WriteMessage("\n{0} object(s) on locked layers ignored.", picked.Length - ids.Length);
            if (ids.Length == 0) return;

            var first = ed.GetPoint("\nSpecify first point (stays in place): ");
            if (first.Status != PromptStatus.OK) return;
            var second = ed.GetPoint(new PromptPointOptions("\nSpecify second point: ")
            {
                BasePoint = first.Value,
                UseBasePoint = true
            });
            if (second.Status != PromptStatus.OK) return;

            var current = first.Value.DistanceTo(second.Value);
            if (current < 1e-9)
            {
                ed.WriteMessage("\nThe two points are the same. Nothing was scaled.\n");
                return;
            }
            if (Math.Abs(first.Value.Z - second.Value.Z) > 1e-6)
                ed.WriteMessage("\nNote: the points have different Z values. The 3D distance is used.");

            var target = ed.GetDistance(new PromptDistanceOptions(
                "\nCurrent distance = " + Converter.DistanceToString(current) + ". Enter new distance: ")
            {
                AllowNegative = false,
                AllowZero = false,
                AllowNone = false
            });
            if (target.Status != PromptStatus.OK) return;

            var factor = target.Value / current;
            RunScale(ed, ids, first.Value, factor);
            ed.WriteMessage("\n{0} object(s) scaled: {1} -> {2} (factor {3})\n", ids.Length,
                Converter.DistanceToString(current), Converter.DistanceToString(target.Value), factor);
        }

        [CommandMethod(RemoveSolidsCommand)]
        public void RemoveSolids()
        {
            var doc = AcadApp.DocumentManager.MdiActiveDocument;
            var ed = doc.Editor;

            var found = SolidHatches.Find(doc.Database);
            if (found.Count == 0)
            {
                AcadApp.ShowAlertDialog("No solid hatches found in this drawing.");
                return;
            }
            var dialog = new RemoveSolidsDialog(found);
            if (AcadApp.ShowModalWindow(dialog) != true) return;

            var chosen = dialog.Chosen;
            SolidHatches.Erase(doc.Database, chosen);
            ed.Regen(); // Block inserts keep the old graphics until a regen
            ed.WriteMessage("\n{0} solid hatch(es) deleted, {1} kept.\n", chosen.Count, found.Count - chosen.Count);
        }

        // basePoint is in the current UCS, as the SCALE command expects
        private static void RunScale(Editor ed, ObjectId[] ids, Point3d basePoint, double factor)
        {
            ed.SetImpliedSelection(Array.Empty<ObjectId>());
            ed.Command("_.SCALE", SelectionSet.FromObjectIds(ids), "", "_non", basePoint, factor);
        }

        private static int ScaleModelSpace(Document doc, double factor)
        {
            var ed = doc.Editor;
            var saved = OpenLayers(doc.Database);
            try
            {
                if (saved.Count > 0) ed.Regen();
                var ids = new List<ObjectId>();
                using (var tr = doc.Database.TransactionManager.StartTransaction())
                {
                    var ms = (BlockTableRecord)tr.GetObject(
                        SymbolUtilityServices.GetBlockModelSpaceId(doc.Database), OpenMode.ForRead);
                    foreach (ObjectId id in ms) ids.Add(id);
                    tr.Commit();
                }
                if (ids.Count == 0) return 0;
                var origin = Point3d.Origin.TransformBy(ed.CurrentUserCoordinateSystem.Inverse());
                RunScale(ed, ids.ToArray(), origin, factor);
                return ids.Count;
            }
            finally
            {
                RestoreLayers(doc.Database, saved);
            }
        }

        private readonly record struct LayerState(ObjectId Id, bool Locked, bool Frozen, bool Off);

        /// <summary>Unlocks, thaws and turns on every layer; returns the ones that were changed.</summary>
        private static List<LayerState> OpenLayers(Database db)
        {
            var saved = new List<LayerState>();
            using (var tr = db.TransactionManager.StartTransaction())
            {
                var table = (LayerTable)tr.GetObject(db.LayerTableId, OpenMode.ForRead);
                foreach (ObjectId id in table)
                {
                    var layer = (LayerTableRecord)tr.GetObject(id, OpenMode.ForRead);
                    if (!layer.IsLocked && !layer.IsFrozen && !layer.IsOff) continue;
                    saved.Add(new LayerState(id, layer.IsLocked, layer.IsFrozen, layer.IsOff));
                    layer.UpgradeOpen();
                    layer.IsLocked = false;
                    if (layer.IsFrozen) layer.IsFrozen = false;
                    layer.IsOff = false;
                }
                tr.Commit();
            }
            return saved;
        }

        private static void RestoreLayers(Database db, List<LayerState> saved)
        {
            if (saved.Count == 0) return;
            using (var tr = db.TransactionManager.StartTransaction())
            {
                foreach (var state in saved)
                {
                    var layer = (LayerTableRecord)tr.GetObject(state.Id, OpenMode.ForWrite);
                    layer.IsOff = state.Off;
                    if (state.Frozen) layer.IsFrozen = true;
                    layer.IsLocked = state.Locked;
                }
                tr.Commit();
            }
        }

        private static ObjectId[] OnUnlockedLayers(Database db, ObjectId[] ids)
        {
            var result = new List<ObjectId>();
            using (var tr = db.TransactionManager.StartTransaction())
            {
                foreach (var id in ids)
                {
                    var entity = (Entity)tr.GetObject(id, OpenMode.ForRead);
                    var layer = (LayerTableRecord)tr.GetObject(entity.LayerId, OpenMode.ForRead);
                    if (!layer.IsLocked) result.Add(id);
                }
                tr.Commit();
            }
            return result.ToArray();
        }
    }
}
