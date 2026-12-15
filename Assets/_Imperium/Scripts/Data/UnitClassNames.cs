namespace Imperium.Data
{
    public static class UnitClassNames
    {
        public static string DisplayName(this UnitClass unitClass) => unitClass switch
        {
            UnitClass.LightInfantry => "Infanterie ușoară",
            UnitClass.HeavyInfantry => "Infanterie grea",
            UnitClass.Spearmen => "Lăncieri",
            UnitClass.Missile => "Trăgători",
            UnitClass.Cavalry => "Cavalerie",
            _ => unitClass.ToString(),
        };
    }
}
