using System.Collections.Generic;
using Imperium.Data;
using UnityEditor;
using UnityEngine;

namespace Imperium.EditorTools
{
    /// <summary>
    /// Creates (or refreshes) the starting set of factions, units and buildings.
    /// Safe to run again: existing assets are updated in place, so references to them stay valid.
    /// Menu: Imperium > Generate Default Data.
    /// </summary>
    public static class DefaultDataGenerator
    {
        const string Root = "Assets/_Imperium/Data";
        const string UnitsDir = Root + "/Units";
        const string BuildingsDir = Root + "/Buildings";
        const string FactionsDir = Root + "/Factions";

        [MenuItem("Imperium/Generate Default Data")]
        public static void Generate()
        {
            // ---------- Buildings ----------
            var farm = Building("Farm", "Ferma", "Cultivă grâne pentru a hrăni armatele.", 400, 2, food: 4);
            var granary = Building("Granary", "Grânar", "Depozite mari de grâne.", 800, 3, food: 6, requires: farm);
            var market = Building("Market", "Piață", "Negustorii aduc aur în provincie.", 500, 2, gold: 150);
            var forum = Building("Forum", "Forum", "Centrul comerțului și al politicii.", 1200, 4, gold: 350, requires: market);
            var barracks = Building("Barracks", "Barăci", "Antrenează infanterie grea și lăncieri.", 600, 2, slots: 1);
            var stables = Building("Stables", "Grajduri", "Cresc cai pentru cavalerie.", 800, 3, slots: 1);

            // ---------- Units ----------
            // Rome
            var velites   = Unit("Rome_Velites", "Velites", UnitClass.Missile, 250, 60, 80, 8, 6, 3, 45, 3.2f, 18f, null, "Tineri hărțuitori cu sulițe de aruncat.");
            var hastati   = Unit("Rome_Hastati", "Hastati", UnitClass.LightInfantry, 400, 90, 120, 10, 10, 9, 60, 2.4f, 0f, null, "Prima linie a legiunii.");
            var principes = Unit("Rome_Principes", "Principes", UnitClass.HeavyInfantry, 600, 130, 120, 12, 13, 12, 70, 2.2f, 0f, barracks, "Veterani bine echipați, a doua linie.");
            var triarii   = Unit("Rome_Triarii", "Triarii", UnitClass.Spearmen, 650, 140, 100, 12, 11, 15, 85, 2.0f, 0f, barracks, "Veteranii cu lănci, ultima linie a legiunii.");
            var equites   = Unit("Rome_Equites", "Equites", UnitClass.Cavalry, 700, 160, 60, 14, 12, 9, 65, 5.0f, 0f, stables, "Cavalerie romană de nobili.");

            // Carthage
            var slingers  = Unit("Carthage_BalearicSlingers", "Prăștieri baleari", UnitClass.Missile, 300, 70, 80, 8, 7, 3, 50, 3.0f, 22f, null, "Cei mai buni prăștieri ai lumii antice.");
            var iberians  = Unit("Carthage_IberianInfantry", "Infanterie iberică", UnitClass.LightInfantry, 380, 85, 120, 10, 11, 8, 60, 2.6f, 0f, null, "Mercenari iberici cu falcata.");
            var libyans   = Unit("Carthage_LibyanSpearmen", "Lăncieri libieni", UnitClass.Spearmen, 500, 110, 120, 11, 9, 13, 70, 2.1f, 0f, barracks, "Coloana vertebrală a armatei cartagineze.");
            var sacred    = Unit("Carthage_SacredBand", "Batalionul Sacru", UnitClass.HeavyInfantry, 800, 180, 100, 14, 14, 14, 90, 2.1f, 0f, barracks, "Elita cetățenilor Cartaginei.");
            var numidians = Unit("Carthage_NumidianCavalry", "Cavalerie numidă", UnitClass.Cavalry, 550, 120, 70, 10, 9, 6, 55, 6.0f, 0f, stables, "Călăreți ușori, foarte rapizi.");

            // Gauls
            var gSkirm    = Unit("Gauls_Skirmishers", "Hărțuitori gali", UnitClass.Missile, 220, 50, 90, 8, 6, 2, 40, 3.2f, 16f, null, "Tineri cu sulițe ușoare.");
            var warband   = Unit("Gauls_Warband", "Ceată de războinici", UnitClass.LightInfantry, 300, 60, 160, 9, 12, 5, 55, 2.8f, 0f, null, "Mulți, feroce, dar indisciplinați.");
            var gSpears   = Unit("Gauls_SpearWarriors", "Lăncieri gali", UnitClass.Spearmen, 380, 80, 140, 10, 9, 10, 60, 2.3f, 0f, barracks, "Războinici cu lănci și scuturi mari.");
            var chosen    = Unit("Gauls_ChosenSwordsmen", "Spadasini aleși", UnitClass.HeavyInfantry, 700, 150, 100, 13, 15, 11, 80, 2.4f, 0f, barracks, "Elita nobilimii galice.");
            var gNobles   = Unit("Gauls_NobleCavalry", "Cavalerie nobilă", UnitClass.Cavalry, 750, 170, 60, 14, 14, 10, 70, 4.8f, 0f, stables, "Nobili gali călare, șoc devastator.");

            // ---------- Factions ----------
            var rome = Faction("Rome", "Roma", "Republica disciplinată a legiunilor.", new Color(0.75f, 0.12f, 0.12f), 2000,
                new[] { velites, hastati, principes, triarii, equites },
                new[] { hastati, hastati, velites, principes },
                new[] { "Appius Claudius Caudex", "Manius Valerius Maximus", "Gaius Duilius", "Lucius Cornelius Scipio", "Marcus Atilius Regulus", "Aulus Atilius Calatinus" });
            var carthage = Faction("Carthage", "Cartagina", "Imperiu comercial bogat, armate de mercenari.", new Color(0.55f, 0.25f, 0.65f), 2500,
                new[] { slingers, iberians, libyans, sacred, numidians },
                new[] { iberians, libyans, slingers, numidians },
                new[] { "Hanno cel Mare", "Hamilcar Barca", "Hasdrubal", "Bomilcar", "Himilco", "Carthalo" });
            var gauls = Faction("Gauls", "Galii", "Triburi numeroase și feroce.", new Color(0.2f, 0.55f, 0.25f), 1500,
                new[] { gSkirm, warband, gSpears, chosen, gNobles },
                new[] { warband, warband, warband, gSkirm },
                new[] { "Aneroestes", "Concolitanus", "Britomartus", "Viridomarus", "Ducarius", "Cingetorix" });

            // ---------- Database ----------
            var db = LoadOrCreate<GameDatabase>(Root + "/GameDatabase.asset");
            db.factions = new List<FactionDefinition> { rome, carthage, gauls };
            db.units = new List<UnitDefinition> { velites, hastati, principes, triarii, equites, slingers, iberians, libyans, sacred, numidians, gSkirm, warband, gSpears, chosen, gNobles };
            db.buildings = new List<BuildingDefinition> { farm, granary, market, forum, barracks, stables };
            db.foodUpkeepPerUnit = 2;
            EditorUtility.SetDirty(db);

            AssetDatabase.SaveAssets();
            AssetDatabase.Refresh();
            Debug.Log($"[Imperium] Default data generated: {db.factions.Count} factions, {db.units.Count} units, {db.buildings.Count} buildings.");
        }

        // ------------------------------------------------------------------

        static BuildingDefinition Building(string file, string name, string desc, int cost, int turns,
            int gold = 0, int food = 0, int slots = 0, BuildingDefinition requires = null)
        {
            var b = LoadOrCreate<BuildingDefinition>($"{BuildingsDir}/{file}.asset");
            b.displayName = name;
            b.description = desc;
            b.cost = cost;
            b.buildTurns = turns;
            b.goldPerTurn = gold;
            b.foodPerTurn = food;
            b.recruitSlots = slots;
            b.requires = requires;
            EditorUtility.SetDirty(b);
            return b;
        }

        static UnitDefinition Unit(string file, string name, UnitClass cls, int cost, int upkeep, int men, int hp,
            int attack, int defense, int morale, float speed, float range, BuildingDefinition requires, string desc)
        {
            var u = LoadOrCreate<UnitDefinition>($"{UnitsDir}/{file}.asset");
            u.displayName = name;
            u.description = desc;
            u.unitClass = cls;
            u.recruitCost = cost;
            u.upkeepPerTurn = upkeep;
            u.men = men;
            u.healthPerMan = hp;
            u.attack = attack;
            u.defense = defense;
            u.morale = morale;
            u.speed = speed;
            u.range = range;
            u.requiredBuilding = requires;
            u.color = ClassColor(cls);
            u.bonuses = ClassBonuses(cls);
            EditorUtility.SetDirty(u);
            return u;
        }

        static FactionDefinition Faction(string file, string name, string desc, Color color, int gold,
            UnitDefinition[] roster, UnitDefinition[] startArmy, string[] generals)
        {
            var f = LoadOrCreate<FactionDefinition>($"{FactionsDir}/{file}.asset");
            f.displayName = name;
            f.description = desc;
            f.color = color;
            f.startingGold = gold;
            f.roster = new List<UnitDefinition>(roster);
            f.startingArmy = new List<UnitDefinition>(startArmy);
            f.generalNames = new List<string>(generals);
            EditorUtility.SetDirty(f);
            return f;
        }

        /// <summary>The rock-paper-scissors core: spears beat cavalry, cavalry beats missile & light infantry, etc.</summary>
        static List<ClassBonus> ClassBonuses(UnitClass cls)
        {
            var list = new List<ClassBonus>();
            switch (cls)
            {
                case UnitClass.Spearmen:
                    list.Add(new ClassBonus { against = UnitClass.Cavalry, attackBonus = 8 });
                    break;
                case UnitClass.Cavalry:
                    list.Add(new ClassBonus { against = UnitClass.Missile, attackBonus = 6 });
                    list.Add(new ClassBonus { against = UnitClass.LightInfantry, attackBonus = 3 });
                    break;
                case UnitClass.HeavyInfantry:
                    list.Add(new ClassBonus { against = UnitClass.Spearmen, attackBonus = 4 });
                    list.Add(new ClassBonus { against = UnitClass.LightInfantry, attackBonus = 2 });
                    break;
                case UnitClass.Missile:
                    list.Add(new ClassBonus { against = UnitClass.LightInfantry, attackBonus = 2 });
                    break;
            }
            return list;
        }

        static Color ClassColor(UnitClass cls) => cls switch
        {
            UnitClass.LightInfantry => new Color(0.85f, 0.75f, 0.55f),
            UnitClass.HeavyInfantry => new Color(0.6f, 0.6f, 0.65f),
            UnitClass.Spearmen => new Color(0.45f, 0.55f, 0.8f),
            UnitClass.Missile => new Color(0.55f, 0.8f, 0.45f),
            UnitClass.Cavalry => new Color(0.8f, 0.5f, 0.3f),
            _ => Color.white,
        };

        internal static T LoadOrCreate<T>(string path) where T : ScriptableObject
        {
            var asset = AssetDatabase.LoadAssetAtPath<T>(path);
            if (asset != null) return asset;

            EnsureFolder(System.IO.Path.GetDirectoryName(path)?.Replace('\\', '/'));
            asset = ScriptableObject.CreateInstance<T>();
            AssetDatabase.CreateAsset(asset, path);
            return asset;
        }

        /// <summary>Creates a folder (and its parents) through the AssetDatabase, e.g. "Assets/_Imperium/Data/Campaign".</summary>
        internal static void EnsureFolder(string folder)
        {
            if (string.IsNullOrEmpty(folder) || AssetDatabase.IsValidFolder(folder)) return;
            var parent = System.IO.Path.GetDirectoryName(folder)?.Replace('\\', '/');
            EnsureFolder(parent);
            AssetDatabase.CreateFolder(parent, System.IO.Path.GetFileName(folder));
        }
    }
}
