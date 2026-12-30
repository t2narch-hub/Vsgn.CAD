using System.Linq;
using Autodesk.AutoCAD.DatabaseServices;

namespace VsgnCad
{
    internal sealed class Unit
    {
        public string Name { get; }
        public UnitsValue Value { get; }
        public double Millimeters { get; }
        public bool IsMetric { get; }

        private Unit(string name, UnitsValue value, double mm, bool metric)
        {
            Name = name; Value = value; Millimeters = mm; IsMetric = metric;
        }

        public override string ToString() => Name;

        public static readonly Unit[] All =
        {
            new Unit("Millimeters", UnitsValue.Millimeters, 1.0, true),
            new Unit("Centimeters", UnitsValue.Centimeters, 10.0, true),
            new Unit("Meters", UnitsValue.Meters, 1000.0, true),
            new Unit("Inches", UnitsValue.Inches, 25.4, false),
            new Unit("Feet", UnitsValue.Feet, 304.8, false)
        };

        public static Unit? Find(UnitsValue value) => All.FirstOrDefault(u => u.Value == value);
    }
}
