using UnityEngine;

namespace Imperium.Campaign
{
    /// <summary>Placeholder pixel-art sprites for the campaign map: towns, capitals and banners. Replace with real art later.</summary>
    public static class MapSprites
    {
        static readonly Color Stone = new Color(0.78f, 0.74f, 0.66f);
        static readonly Color StoneDark = new Color(0.58f, 0.54f, 0.48f);
        static readonly Color Roof = new Color(0.72f, 0.33f, 0.2f);
        static readonly Color RoofDark = new Color(0.55f, 0.24f, 0.14f);
        static readonly Color Marble = new Color(0.95f, 0.93f, 0.88f);
        static readonly Color Gate = new Color(0.25f, 0.18f, 0.12f);
        static readonly Color Wood = new Color(0.45f, 0.3f, 0.16f);
        static readonly Color Outline = new Color(0.12f, 0.09f, 0.07f);

        /// <summary>Walled town; capitals are bigger and have a temple.</summary>
        public static Texture2D Town(bool capital)
        {
            int w = capital ? 64 : 48, h = capital ? 52 : 40;
            var c = new PixelCanvas(w, h);
            int wallTop = capital ? 18 : 15;

            // Houses peeking over the wall
            int houses = capital ? 6 : 4;
            for (int i = 0; i < houses; i++)
            {
                int x = 6 + i * ((w - 12) / houses);
                int top = wallTop + 6 + (i % 2) * 3;
                c.Rect(x, wallTop - 2, 8, top - wallTop + 2, Stone);
                c.Roof(x - 1, x + 8, top, x + 4, top + 4, i % 2 == 0 ? Roof : RoofDark);
            }

            if (capital)
            {
                // Temple: steps, columns, pediment
                int tx = w / 2 - 12;
                c.Rect(tx - 2, wallTop + 2, 28, 3, Marble);
                for (int col = 0; col < 6; col++) c.Rect(tx + col * 4 + 1, wallTop + 5, 2, 12, Marble);
                c.Rect(tx - 1, wallTop + 17, 26, 2, Marble);
                c.Roof(tx - 2, tx + 25, wallTop + 19, tx + 12, wallTop + 26, Marble);
            }

            // Wall with crenellations, towers, gate
            c.Rect(2, 2, w - 4, wallTop - 2, Stone);
            for (int x = 2; x < w - 2; x += 4) c.Rect(x, wallTop, 2, 2, Stone);
            c.Rect(2, 2, w - 4, 2, StoneDark);
            int towerW = capital ? 10 : 8;
            foreach (int tx in new[] { 0, w - towerW, capital ? w / 2 - towerW / 2 : -100 })
            {
                if (tx < 0) continue;
                c.Rect(tx, 2, towerW, wallTop + 6, StoneDark);
                for (int x = tx; x < tx + towerW; x += 3) c.Rect(x, wallTop + 8, 2, 2, StoneDark);
            }
            c.Rect(w / 2 - 3, 2, 6, 8, Gate);
            c.Ellipse(w / 2, 10, 3, 2, Gate);

            c.AddOutline(Outline);
            return c.ToTexture(capital ? "Capital" : "Town");
        }

        /// <summary>White banner on a pole; tint the material with the owner's colour (the pole is tinted too, slightly).</summary>
        public static Texture2D Banner()
        {
            var c = new PixelCanvas(16, 28);
            c.Rect(1, 0, 2, 28, Wood);
            for (int x = 3; x < 15; x++)
            {
                int sag = Mathf.RoundToInt(Mathf.Sin(x * 0.6f) * 1.2f);
                c.Rect(x, 15 + sag, 1, 11, Color.white);
            }
            c.AddOutline(Outline);
            return c.ToTexture("Banner");
        }
    }
}
