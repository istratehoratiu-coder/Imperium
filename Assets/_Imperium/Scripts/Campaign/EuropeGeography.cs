using UnityEngine;

namespace Imperium.Campaign
{
    /// <summary>
    /// Simplified coastlines of Europe and the Mediterranean, as (longitude, latitude) polygons.
    /// Rough on purpose: good enough for a Risk-style board. The map covers 11°W–42°E, 29°N–57°N.
    /// </summary>
    public static class EuropeGeography
    {
        public const float LonMin = -11f, LonMax = 42f, LatMin = 29f, LatMax = 57f;
        /// <summary>East-west squeeze at ~43°N, so shapes aren't stretched (cos of the latitude).</summary>
        public const float XScale = 0.74f;

        public static float Width => (LonMax - LonMin) * XScale;
        public static float Height => LatMax - LatMin;

        /// <summary>Longitude/latitude to flat map units (x east, y north), origin at the south-west corner.</summary>
        public static Vector2 ToMap(Vector2 lonLat) => new Vector2((lonLat.x - LonMin) * XScale, lonLat.y - LatMin);

        /// <summary>
        /// Eurasia + Africa as one outline: Moroccan Atlantic coast, the African Mediterranean shore eastwards,
        /// the Levant, Anatolia, the Aegean, the Balkans, Italy, the western Mediterranean, Iberia, the Atlantic,
        /// the North Sea and the Baltic, then the map's top, right and bottom edges.
        /// The Dardanelles and the Bosporus are treated as land.
        /// </summary>
        public static readonly float[] Mainland =
        {
            -10.2f, 29.0f, -10.2f, 29.4f, -9.6f, 30.4f, -9.8f, 31.5f, -9.2f, 32.3f, -8.5f, 33.2f, -7.6f, 33.6f,
            -6.8f, 34.0f, -6.2f, 35.2f, -5.9f, 35.8f, -5.3f, 35.9f, -5.3f, 35.6f, -3.9f, 35.2f, -2.9f, 35.2f,
            -0.6f, 35.7f, 3.0f, 36.8f, 5.1f, 36.8f, 7.8f, 36.9f, 9.9f, 37.3f, 11.0f, 37.1f, 10.6f, 35.8f,
            10.8f, 34.7f, 10.1f, 33.9f, 11.0f, 33.8f, 13.2f, 32.9f, 15.1f, 32.4f, 16.6f, 31.2f, 19.0f, 30.3f,
            20.1f, 32.1f, 22.0f, 32.9f, 24.0f, 32.1f, 25.2f, 31.6f, 29.9f, 31.2f, 31.0f, 31.6f, 32.3f, 31.3f,
            33.8f, 31.1f, 34.4f, 31.5f, 34.8f, 32.1f, 35.0f, 32.8f, 35.5f, 33.9f, 35.8f, 34.4f, 35.8f, 35.5f,
            36.1f, 36.6f, 35.5f, 36.7f, 34.6f, 36.8f, 32.8f, 36.0f, 30.7f, 36.9f, 29.1f, 36.6f, 28.2f, 36.8f,
            27.4f, 37.0f, 27.2f, 37.8f, 26.8f, 38.4f, 26.7f, 39.3f, 26.4f, 40.1f, 26.2f, 40.6f, 25.9f, 40.8f,
            24.4f, 40.9f, 23.5f, 40.0f, 22.9f, 40.6f, 22.9f, 39.3f, 24.0f, 38.2f, 23.7f, 37.9f, 22.8f, 37.5f,
            23.2f, 36.4f, 22.5f, 36.7f, 22.5f, 36.4f, 22.1f, 37.0f, 21.7f, 36.9f, 21.7f, 38.2f, 20.7f, 39.0f,
            19.5f, 40.5f, 19.4f, 41.3f, 19.1f, 42.1f, 18.1f, 42.6f, 16.4f, 43.5f, 15.2f, 44.1f, 14.4f, 45.3f,
            13.8f, 44.9f, 13.7f, 45.6f, 12.3f, 45.4f, 12.3f, 44.4f, 13.5f, 43.6f, 14.2f, 42.5f, 16.1f, 41.9f,
            16.9f, 41.1f, 17.9f, 40.6f, 18.5f, 40.1f, 18.4f, 39.8f, 17.2f, 40.5f, 17.1f, 39.1f, 16.1f, 37.9f,
            15.6f, 38.1f, 15.9f, 38.7f, 16.0f, 39.4f, 14.8f, 40.7f, 14.2f, 40.8f, 13.6f, 41.2f, 12.6f, 41.4f,
            12.3f, 41.7f, 11.8f, 42.1f, 10.5f, 42.9f, 10.3f, 43.5f, 9.8f, 44.1f, 8.9f, 44.4f, 8.5f, 44.3f,
            7.3f, 43.7f, 5.9f, 43.1f, 5.4f, 43.3f, 4.6f, 43.4f, 3.9f, 43.5f, 3.0f, 43.2f, 3.0f, 42.6f,
            3.3f, 42.3f, 2.2f, 41.4f, 1.2f, 41.1f, 0.9f, 40.7f, -0.3f, 39.5f, 0.2f, 38.7f, -0.5f, 38.3f,
            -1.0f, 37.6f, -2.2f, 36.7f, -4.4f, 36.7f, -5.4f, 36.1f, -5.6f, 36.0f, -6.3f, 36.5f, -6.9f, 37.2f,
            -7.9f, 37.0f, -9.0f, 37.0f, -8.9f, 37.9f, -9.5f, 38.7f, -9.4f, 39.4f, -8.7f, 41.1f, -8.9f, 42.2f,
            -9.3f, 42.9f, -8.4f, 43.4f, -5.7f, 43.6f, -3.8f, 43.5f, -2.9f, 43.3f, -2.0f, 43.3f, -1.6f, 43.5f,
            -1.2f, 44.7f, -1.1f, 45.6f, -1.2f, 46.2f, -2.2f, 47.3f, -3.1f, 47.5f, -4.6f, 48.4f, -4.0f, 48.7f,
            -2.0f, 48.6f, -1.9f, 49.7f, -1.6f, 49.6f, -0.4f, 49.3f, 0.1f, 49.5f, 1.1f, 49.9f, 1.9f, 51.0f,
            2.4f, 51.0f, 2.9f, 51.2f, 3.6f, 51.5f, 4.1f, 52.0f, 4.8f, 52.9f, 6.8f, 53.4f, 8.7f, 53.9f,
            8.6f, 55.5f, 10.6f, 57.0f, 10.3f, 56.5f, 10.2f, 56.2f, 9.5f, 54.8f, 10.2f, 54.4f, 10.9f, 54.0f,
            12.1f, 54.2f, 13.6f, 54.6f, 14.3f, 53.9f, 15.6f, 54.2f, 18.7f, 54.4f, 20.5f, 54.9f, 21.1f, 55.7f,
            21.0f, 56.5f, 21.5f, 57.0f, 42.0f, 57.0f, 42.0f, 29.0f,
        };

        /// <summary>Water cut out of the mainland.</summary>
        public static readonly float[] BlackSea =
        {
            29.1f, 41.2f, 31.8f, 41.5f, 35.1f, 42.0f, 36.3f, 41.3f, 37.9f, 41.0f, 39.7f, 41.0f, 41.6f, 41.6f,
            41.7f, 42.1f, 41.0f, 43.0f, 39.7f, 43.6f, 37.8f, 44.7f, 36.5f, 45.3f, 35.4f, 45.0f, 34.2f, 44.5f,
            33.5f, 44.6f, 32.5f, 45.4f, 33.7f, 46.1f, 32.6f, 46.6f, 30.7f, 46.5f, 29.7f, 45.2f, 28.7f, 44.2f,
            27.9f, 43.2f, 27.5f, 42.5f, 28.0f, 41.9f,
        };

        public static readonly float[][] Islands =
        {
            // Great Britain (cut at the map's top edge)
            new[] { -5.7f, 50.1f, -4.1f, 50.3f, -2.5f, 50.6f, -1.4f, 50.8f, -0.1f, 50.8f, 1.4f, 51.1f, 1.0f, 51.5f,
                    1.3f, 51.9f, 1.75f, 52.5f, 1.0f, 52.95f, 0.3f, 52.9f, 0.2f, 53.5f, -0.1f, 53.6f, -0.4f, 54.3f,
                    -1.4f, 55.0f, -2.6f, 56.0f, -2.0f, 57.0f, -5.8f, 57.0f, -5.5f, 56.4f, -5.7f, 55.3f, -4.7f, 55.5f,
                    -5.0f, 54.9f, -3.5f, 54.9f, -3.5f, 54.4f, -3.0f, 53.4f, -4.5f, 53.3f, -4.7f, 52.8f, -4.1f, 52.4f,
                    -5.3f, 51.9f, -4.0f, 51.6f, -3.2f, 51.5f, -2.9f, 51.5f, -3.5f, 51.2f, -4.2f, 51.1f, -5.0f, 50.5f },
            // Ireland
            new[] { -6.0f, 55.2f, -5.7f, 54.6f, -6.1f, 53.3f, -6.4f, 52.3f, -8.3f, 51.8f, -9.8f, 51.5f, -10.3f, 52.1f,
                    -9.9f, 52.6f, -9.0f, 53.2f, -10.1f, 53.5f, -9.9f, 54.2f, -8.5f, 54.6f, -7.4f, 55.4f },
            // Corsica
            new[] { 9.4f, 43.0f, 9.6f, 42.6f, 9.4f, 41.4f, 9.1f, 41.4f, 8.6f, 41.9f, 8.7f, 42.6f },
            // Sardinia
            new[] { 9.2f, 41.2f, 9.8f, 40.9f, 9.7f, 40.0f, 9.6f, 39.1f, 9.0f, 39.1f, 8.4f, 38.9f, 8.4f, 39.4f,
                    8.5f, 40.3f, 8.2f, 40.6f, 8.4f, 40.9f },
            // Sicily
            new[] { 12.4f, 38.1f, 13.3f, 38.2f, 14.5f, 38.0f, 15.6f, 38.3f, 15.1f, 37.5f, 15.2f, 37.0f, 15.1f, 36.65f,
                    14.4f, 36.8f, 13.2f, 37.5f, 12.6f, 37.6f },
            // Crete
            new[] { 23.6f, 35.6f, 24.8f, 35.4f, 26.3f, 35.3f, 26.2f, 35.0f, 24.8f, 34.9f, 23.5f, 35.3f },
            // Cyprus
            new[] { 32.3f, 35.1f, 33.6f, 35.4f, 34.6f, 35.7f, 34.0f, 34.95f, 33.0f, 34.6f, 32.4f, 34.75f },
            // Mallorca
            new[] { 2.4f, 39.6f, 3.2f, 39.9f, 3.4f, 39.6f, 2.9f, 39.3f, 2.4f, 39.5f },
            // Southern Sweden (Scania), cut at the top edge
            new[] { 12.6f, 56.0f, 13.0f, 55.4f, 14.2f, 55.4f, 14.5f, 56.2f, 16.0f, 56.2f, 16.5f, 57.0f, 12.0f, 57.0f },
        };
    }
}
