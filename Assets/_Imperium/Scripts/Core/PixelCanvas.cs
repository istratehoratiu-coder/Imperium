using UnityEngine;

namespace Imperium
{
    /// <summary>Tiny pixel-art canvas for placeholder sprites drawn in code. Origin bottom-left, like Texture2D.</summary>
    public class PixelCanvas
    {
        public readonly int Width, Height;
        public readonly Color32[] Pixels;

        public PixelCanvas(int width, int height)
        {
            Width = width;
            Height = height;
            Pixels = new Color32[width * height]; // all transparent
        }

        public void Set(int x, int y, Color c)
        {
            if (x < 0 || y < 0 || x >= Width || y >= Height) return;
            Pixels[y * Width + x] = c;
        }

        public void Rect(int x, int y, int w, int h, Color c)
        {
            for (int j = y; j < y + h; j++)
                for (int i = x; i < x + w; i++) Set(i, j, c);
        }

        public void Circle(int cx, int cy, int r, Color c) => Ellipse(cx, cy, r, r, c);

        public void Ellipse(int cx, int cy, int rx, int ry, Color c)
        {
            for (int j = -ry; j <= ry; j++)
                for (int i = -rx; i <= rx; i++)
                    if (i * i / (float)(rx * rx) + j * j / (float)(ry * ry) <= 1.05f) Set(cx + i, cy + j, c);
        }

        /// <summary>Filled triangle pointing up: base from (x0, y) to (x1, y), apex at (apexX, apexY).</summary>
        public void Roof(int x0, int x1, int y, int apexX, int apexY, Color c)
        {
            for (int j = y; j <= apexY; j++)
            {
                float t = (j - y) / (float)Mathf.Max(1, apexY - y);
                int l = Mathf.RoundToInt(Mathf.Lerp(x0, apexX, t));
                int r = Mathf.RoundToInt(Mathf.Lerp(x1, apexX, t));
                for (int i = l; i <= r; i++) Set(i, j, c);
            }
        }

        public void Line(int x0, int y0, int x1, int y1, Color c)
        {
            int steps = Mathf.Max(Mathf.Abs(x1 - x0), Mathf.Abs(y1 - y0));
            for (int s = 0; s <= steps; s++)
            {
                float t = steps == 0 ? 0f : s / (float)steps;
                Set(Mathf.RoundToInt(Mathf.Lerp(x0, x1, t)), Mathf.RoundToInt(Mathf.Lerp(y0, y1, t)), c);
            }
        }

        /// <summary>Dark 1-pixel border around everything drawn, so sprites stay readable on any background.</summary>
        public void AddOutline(Color c)
        {
            var copy = (Color32[])Pixels.Clone();
            for (int y = 0; y < Height; y++)
                for (int x = 0; x < Width; x++)
                {
                    if (copy[y * Width + x].a != 0) continue;
                    if (Opaque(copy, x - 1, y) || Opaque(copy, x + 1, y) || Opaque(copy, x, y - 1) || Opaque(copy, x, y + 1))
                        Pixels[y * Width + x] = c;
                }
        }

        bool Opaque(Color32[] p, int x, int y) => x >= 0 && y >= 0 && x < Width && y < Height && p[y * Width + x].a != 0;

        public Texture2D ToTexture(string name)
        {
            var tex = new Texture2D(Width, Height, TextureFormat.RGBA32, false)
            {
                filterMode = FilterMode.Point,
                wrapMode = TextureWrapMode.Clamp,
                name = name,
            };
            tex.SetPixels32(Pixels);
            tex.Apply(false, true);
            return tex;
        }

        /// <summary>Unlit, alpha-clipped, double-sided material for a sprite texture (URP Unlit; falls back to the given shader).</summary>
        public static Material SpriteMaterial(Texture2D tex, Color tint, Shader fallback)
        {
            var shader = Shader.Find("Universal Render Pipeline/Unlit");
            if (shader == null) shader = fallback;
            var m = new Material(shader) { enableInstancing = true, name = tex != null ? tex.name : "Sprite" };
            if (tex != null) m.SetTexture("_BaseMap", tex);
            m.SetColor("_BaseColor", tint);
            if (tex != null)
            {
                m.SetFloat("_AlphaClip", 1f);
                m.SetFloat("_Cutoff", 0.5f);
                m.EnableKeyword("_ALPHATEST_ON");
                m.renderQueue = (int)UnityEngine.Rendering.RenderQueue.AlphaTest;
            }
            m.SetFloat("_Cull", (float)UnityEngine.Rendering.CullMode.Off);
            return m;
        }
    }
}
