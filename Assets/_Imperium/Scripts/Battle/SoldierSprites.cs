using Imperium.Data;
using UnityEngine;

namespace Imperium.Battle
{
    /// <summary>
    /// Placeholder pixel-art soldier sprites, drawn in code: one texture per unit class and faction colour.
    /// Swap for real art later by replacing Create() with textures loaded from assets.
    /// </summary>
    public static class SoldierSprites
    {
        public const int FootWidth = 32, FootHeight = 48;
        public const int HorseWidth = 56, HorseHeight = 48;

        static readonly Color Skin = new Color(0.86f, 0.66f, 0.5f);
        static readonly Color Metal = new Color(0.72f, 0.72f, 0.76f);
        static readonly Color DarkMetal = new Color(0.45f, 0.45f, 0.5f);
        static readonly Color Wood = new Color(0.5f, 0.34f, 0.18f);
        static readonly Color Leather = new Color(0.36f, 0.24f, 0.14f);
        static readonly Color Horse = new Color(0.48f, 0.32f, 0.2f);
        static readonly Color HorseDark = new Color(0.3f, 0.2f, 0.12f);
        static readonly Color Gold = new Color(0.95f, 0.78f, 0.28f);
        static readonly Color Crimson = new Color(0.7f, 0.12f, 0.12f);
        static readonly Color Outline = new Color(0.1f, 0.08f, 0.06f);

        public static bool IsMounted(UnitClass cls, bool general) => general || cls == UnitClass.Cavalry;

        public static Texture2D Create(UnitClass cls, Color faction, bool general)
        {
            bool mounted = IsMounted(cls, general);
            var c = new PixelCanvas(mounted ? HorseWidth : FootWidth, mounted ? HorseHeight : FootHeight);
            var tunic = general ? Gold : faction;
            var shield = Color.Lerp(faction, Color.black, 0.25f);

            if (mounted) DrawRider(c, tunic, general);
            else DrawFootSoldier(c, cls, tunic, shield);

            c.AddOutline(Outline);
            return c.ToTexture($"Soldier_{cls}{(general ? "_General" : "")}");
        }

        static void DrawFootSoldier(PixelCanvas c, UnitClass cls, Color tunic, Color shield)
        {
            bool heavy = cls == UnitClass.HeavyInfantry;
            bool missile = cls == UnitClass.Missile;

            // Weapon behind the body for spearmen (long spear) and missile troops (javelins).
            if (cls == UnitClass.Spearmen)
            {
                c.Rect(23, 4, 2, 42, Wood);
                c.Rect(22, 43, 4, 4, Metal);
            }
            if (missile)
            {
                c.Line(6, 12, 20, 44, Wood);
                c.Line(8, 11, 22, 43, Wood);
            }

            // Legs, sandals
            c.Rect(12, 2, 3, 10, Skin);
            c.Rect(17, 2, 3, 10, Skin);
            c.Rect(11, 1, 4, 2, Leather);
            c.Rect(17, 1, 4, 2, Leather);

            // Body
            c.Rect(11, 11, 10, 13, tunic);
            if (heavy) c.Rect(11, 16, 10, 8, DarkMetal); // mail
            c.Rect(11, 15, 10, 2, Leather);              // belt
            c.Rect(9, 14, 2, 9, Skin);                   // arms
            c.Rect(21, 14, 2, 9, Skin);

            // Head and helmet
            c.Circle(16, 29, 4, Skin);
            if (!missile)
            {
                c.Rect(12, 30, 9, 4, heavy ? Metal : DarkMetal);
                if (heavy) c.Rect(14, 34, 5, 3, Crimson); // crest
            }

            // Shield on the left arm (none for missile troops).
            if (heavy) { c.Rect(4, 8, 10, 18, shield); c.Rect(8, 8, 2, 18, Metal); c.Circle(9, 17, 2, Metal); }
            else if (cls == UnitClass.Spearmen || cls == UnitClass.LightInfantry) { c.Circle(9, 18, 6, shield); c.Circle(9, 18, 2, Metal); }

            // Short sword for line infantry.
            if (cls == UnitClass.LightInfantry || heavy) c.Rect(23, 12, 2, 10, Metal);
            if (missile) c.Rect(22, 16, 4, 3, Leather); // sling pouch
        }

        static void DrawRider(PixelCanvas c, Color tunic, bool general)
        {
            // Horse: body, neck, head, legs, tail (facing right).
            c.Ellipse(26, 17, 15, 6, Horse);
            c.Line(36, 20, 44, 30, Horse);
            c.Line(37, 19, 45, 29, Horse);
            c.Line(38, 19, 46, 29, Horse);
            c.Rect(42, 27, 7, 4, Horse);
            c.Rect(46, 27, 3, 2, HorseDark);
            c.Rect(14, 2, 2, 11, HorseDark);
            c.Rect(19, 2, 2, 11, Horse);
            c.Rect(32, 2, 2, 11, HorseDark);
            c.Rect(37, 2, 2, 11, Horse);
            c.Rect(8, 12, 3, 9, HorseDark);
            c.Rect(20, 19, 10, 3, Crimson); // saddle cloth

            // Rider
            if (general) c.Rect(18, 22, 4, 12, Crimson); // cape
            c.Rect(22, 21, 7, 11, tunic);
            c.Rect(24, 16, 3, 6, Skin);                  // leg over the horse
            c.Circle(25, 35, 3, Skin);
            c.Rect(22, 36, 7, 3, general ? Gold : Metal);
            if (general) c.Rect(24, 39, 3, 4, Crimson);   // plume
            c.Line(30, 14, 40, 44, Wood);                // spear
            c.Rect(39, 42, 3, 4, Metal);
        }
    }
}
