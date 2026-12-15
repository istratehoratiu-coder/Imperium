using System.Collections.Generic;
using Imperium.Data;
using UnityEngine;
using UnityEngine.Rendering;

namespace Imperium.Battle
{
    /// <summary>
    /// Draws the battle: ground, deployment zone, every soldier as a camera-facing sprite (GPU instancing,
    /// no GameObject per soldier), the fallen, missile volleys, move paths, the command radius and selection.
    ///
    /// Each soldier has his own position that walks towards his slot in the formation, so wheeling,
    /// routing and filling gaps look smooth instead of the whole block jumping.
    /// </summary>
    public class BattleRenderer : MonoBehaviour
    {
        [SerializeField] Color groundColor = new Color(0.42f, 0.5f, 0.3f);
        [SerializeField] Color deployZoneColor = new Color(0.5f, 0.62f, 0.36f);
        [SerializeField] Color commandRingColor = new Color(1f, 0.85f, 0.3f);
        [SerializeField] Color selectionColor = new Color(0.4f, 1f, 0.4f);
        [SerializeField] Color missileColor = new Color(0.2f, 0.15f, 0.1f);
        [SerializeField] Color walkPathColor = new Color(0.95f, 0.92f, 0.8f);
        [SerializeField] Color runPathColor = new Color(1f, 0.55f, 0.15f);

        const int Batch = 1023;
        const int MaxFallen = 6000;
        const float FootHeight = 1.8f;
        const float HorseHeight = 2.5f;

        BattleSimulation sim;
        BattleController controller;
        Material baseMaterial;
        Shader spriteShader;
        Mesh cube, ring, quad;
        Material ringMat, selectionMat, missileMat, zoneMat, walkPathMat, runPathMat;
        readonly List<Object> created = new List<Object>();
        readonly Matrix4x4[] buffer = new Matrix4x4[Batch];
        static readonly Bounds WorldBounds = new Bounds(Vector3.zero, new Vector3(500f, 100f, 500f));

        /// <summary>Visual state of one regiment's soldiers.</summary>
        class Formation
        {
            public Vector2[] Pos;
            public int Count;
            public Material Sprite, Fallen;
            public float Aspect;     // sprite width / height
            public float Height;
        }

        readonly Dictionary<BattleUnit, Formation> formations = new Dictionary<BattleUnit, Formation>();
        readonly Dictionary<Material, List<Matrix4x4>> fallen = new Dictionary<Material, List<Matrix4x4>>();
        int fallenCount;

        public void Init(BattleSimulation simulation, BattleController owner, Material material)
        {
            sim = simulation;
            controller = owner;
            baseMaterial = material;
            spriteShader = Shader.Find("Universal Render Pipeline/Unlit");
            if (spriteShader == null) spriteShader = material.shader;

            cube = PrimitiveMesh(PrimitiveType.Cube);
            quad = PrimitiveMesh(PrimitiveType.Quad);
            ring = BuildRing(0.92f, 1f, 64);
            created.Add(cube); created.Add(quad); created.Add(ring);

            ringMat = MakeMaterial(commandRingColor);
            selectionMat = MakeMaterial(selectionColor);
            missileMat = MakeMaterial(missileColor);
            zoneMat = MakeMaterial(deployZoneColor);
            walkPathMat = MakeMaterial(walkPathColor);
            runPathMat = MakeMaterial(runPathColor);

            var ground = GameObject.CreatePrimitive(PrimitiveType.Plane);
            ground.name = "Ground";
            ground.transform.SetParent(transform, false);
            ground.transform.localScale = new Vector3(40f, 1f, 40f);
            var groundRenderer = ground.GetComponent<Renderer>();
            groundRenderer.sharedMaterial = MakeMaterial(groundColor);
            groundRenderer.shadowCastingMode = ShadowCastingMode.Off;
            Destroy(ground.GetComponent<Collider>());

            BuildFormations();
        }

        void OnDestroy()
        {
            foreach (var o in created) if (o != null) Destroy(o);
        }

        // ------------------------------------------------------------------ setup

        void BuildFormations()
        {
            var sprites = new Dictionary<(int, UnitClass, bool), (Material sprite, Material fallen, float aspect)>();
            foreach (var u in sim.Units)
            {
                var key = (u.Side.Index, u.Class, u.IsGeneral);
                if (!sprites.TryGetValue(key, out var mats))
                {
                    var tex = SoldierSprites.Create(u.Class, u.Side.Color, u.IsGeneral);
                    created.Add(tex);
                    mats = (MakeSpriteMaterial(tex, Color.white), MakeSpriteMaterial(tex, new Color(0.45f, 0.42f, 0.4f)),
                        tex.width / (float)tex.height);
                    sprites[key] = mats;
                }

                var f = new Formation
                {
                    Pos = new Vector2[Mathf.Max(1, u.StartMen)],
                    Count = u.Men,
                    Sprite = mats.sprite,
                    Fallen = mats.fallen,
                    Aspect = mats.aspect,
                    Height = SoldierSprites.IsMounted(u.Class, u.IsGeneral) ? HorseHeight : FootHeight,
                };
                for (int i = 0; i < f.Count; i++) f.Pos[i] = Slot(u, i, f.Count);
                formations[u] = f;
            }
        }

        // ------------------------------------------------------------------ per frame

        void LateUpdate()
        {
            if (sim == null) return;
            var cam = controller.WorldCamera;
            float dt = controller.Phase == BattlePhase.Fight ? Time.deltaTime * controller.Speed : Time.deltaTime;
            bool snap = controller.Phase == BattlePhase.Deploy;

            // Sprites face the camera fully; their feet stay on the ground (pivot at the bottom edge).
            var camRot = Quaternion.LookRotation(cam.transform.forward, Vector3.up);
            var camRight = cam.transform.right;
            var spriteUp = camRot * Vector3.up;

            if (controller.Phase == BattlePhase.Deploy) DrawDeployZone();
            DrawFallen();

            foreach (var pair in formations)
            {
                var u = pair.Key;
                var f = pair.Value;
                UpdateFormation(u, f, dt, snap);
                if (u.IsActive) DrawFormation(u, f, camRot, camRight, spriteUp);
            }

            DrawVolleys();
            DrawPaths();
            DrawRings();
        }

        void UpdateFormation(BattleUnit u, Formation f, float dt, bool snap)
        {
            // Soldiers lost since last frame fall where they stand; a man from the back steps into the gap.
            int alive = u.IsActive ? u.Men : 0;
            while (f.Count > alive)
            {
                int front = Mathf.Min(f.Count, u.Files * 2);
                int victim = u.Status == UnitStatus.Routing || !u.IsActive ? f.Count - 1 : Random.Range(0, front);
                if (u.Status != UnitStatus.Fled) AddFallen(f, f.Pos[victim]);
                f.Pos[victim] = f.Pos[f.Count - 1];
                f.Count--;
            }
            if (!u.IsActive) return;

            float run = u.IsRunningNow ? 1.7f : 1f;
            float maxStep = u.Speed * run * 1.25f * dt;
            for (int i = 0; i < f.Count; i++)
            {
                var target = Slot(u, i, f.Count);
                if (snap) { f.Pos[i] = target; continue; }
                var d = target - f.Pos[i];
                float dist = d.magnitude;
                if (dist < 0.001f) continue;
                // Catch up faster when far behind (e.g. after a sharp turn), never teleport.
                float step = maxStep + dist * 1.5f * dt;
                f.Pos[i] = dist <= step ? target : f.Pos[i] + d / dist * step;
            }
        }

        /// <summary>Where soldier i of n stands: a slot in the ranks, or a loose crowd when routing.</summary>
        Vector2 Slot(BattleUnit u, int i, int n)
        {
            float h1 = Hash(u.Id * 7919 + i), h2 = Hash(u.Id * 104729 + i * 31);

            if (u.Status == UnitStatus.Routing)
            {
                // A loose crowd around the fleeing centre, each man keeping his own spot in it.
                float radius = Mathf.Sqrt(n) * u.Spacing * 0.9f;
                float angle = h1 * Mathf.PI * 2f;
                return u.Position + new Vector2(Mathf.Cos(angle), Mathf.Sin(angle)) * (Mathf.Sqrt(h2) * radius);
            }

            int files = u.Files;
            int ranks = Mathf.CeilToInt(n / (float)files);
            int file = i % files, rank = i / files;
            float x = (file - (files - 1) * 0.5f) * u.Spacing + (h1 - 0.5f) * u.Spacing * 0.3f;
            float z = ((ranks - 1) * 0.5f - rank) * u.Spacing + (h2 - 0.5f) * u.Spacing * 0.3f;
            if (u.Status == UnitStatus.Melee && rank < 2) z += Mathf.Sin(Time.time * 5f + i) * 0.25f;
            return u.Position + u.Right * x + u.Forward * z;
        }

        void DrawFormation(BattleUnit u, Formation f, Quaternion camRot, Vector3 camRight, Vector3 spriteUp)
        {
            // Sprites are drawn facing right; mirror them when the unit faces left on screen.
            var forward = new Vector3(u.Forward.x, 0f, u.Forward.y);
            float flip = Vector3.Dot(forward, camRight) < -0.05f ? -1f : 1f;
            var scale = new Vector3(f.Height * f.Aspect * flip, f.Height, 1f);
            bool moving = u.Status == UnitStatus.Moving || u.Status == UnitStatus.Routing;
            float t = Time.time * (u.IsRunningNow || u.Status == UnitStatus.Routing ? 13f : 8f);

            int n = 0;
            for (int i = 0; i < f.Count; i++)
            {
                float bob = moving ? Mathf.Abs(Mathf.Sin(t + Hash(u.Id * 31 + i) * 6f)) * 0.12f : 0f;
                var p = new Vector3(f.Pos[i].x, bob, f.Pos[i].y) + spriteUp * (f.Height * 0.5f);
                buffer[n++] = Matrix4x4.TRS(p, camRot, scale);
                if (n == Batch) { Render(f.Sprite, quad, n); n = 0; }
            }
            if (n > 0) Render(f.Sprite, quad, n);
        }

        void AddFallen(Formation f, Vector2 pos)
        {
            if (fallenCount >= MaxFallen) return;
            if (!fallen.TryGetValue(f.Fallen, out var list)) fallen[f.Fallen] = list = new List<Matrix4x4>();
            var rot = Quaternion.Euler(90f, Random.Range(0f, 360f), 0f);
            list.Add(Matrix4x4.TRS(new Vector3(pos.x, 0.05f, pos.y), rot, new Vector3(f.Height * f.Aspect, f.Height, 1f)));
            fallenCount++;
        }

        void DrawFallen()
        {
            foreach (var pair in fallen)
            {
                var list = pair.Value;
                for (int start = 0; start < list.Count; start += Batch)
                {
                    int n = Mathf.Min(Batch, list.Count - start);
                    list.CopyTo(start, buffer, 0, n);
                    Render(pair.Key, quad, n);
                }
            }
        }

        // ------------------------------------------------------------------ extras

        void DrawVolleys()
        {
            int n = 0;
            foreach (var v in sim.Volleys)
            {
                float k = (sim.Time - v.Time) / 1.2f;
                if (k < 0f || k > 1f) continue;
                var from = new Vector3(v.From.x, 0f, v.From.y);
                var to = new Vector3(v.To.x, 0f, v.To.y);
                var dir = (to - from).normalized;
                float length = Mathf.Max(1f, Vector3.Distance(from, to));
                float arc = Mathf.Min(18f, length * 0.25f);
                for (int i = 0; i < v.Count && n < Batch; i++)
                {
                    float spread = (Hash(i * 13 + (int)(v.Time * 10f)) - 0.5f) * 10f;
                    var side = Vector3.Cross(Vector3.up, dir) * spread;
                    var p = Vector3.Lerp(from, to, k) + side + Vector3.up * (1.5f + Mathf.Sin(k * Mathf.PI) * arc);
                    float slope = Mathf.Cos(k * Mathf.PI) * arc * Mathf.PI / length;
                    buffer[n++] = Matrix4x4.TRS(p, Quaternion.LookRotation(dir + Vector3.up * slope, Vector3.up), new Vector3(0.08f, 0.08f, 1.2f));
                }
            }
            if (n > 0) Render(missileMat, cube, n);
        }

        /// <summary>Drawn paths: the one being drawn now, and the remaining route of every player unit on the move.</summary>
        void DrawPaths()
        {
            var preview = controller.PathPreview;
            if (preview.Count > 1)
            {
                var mat = controller.PreviewRunning ? runPathMat : walkPathMat;
                DrawPolyline(preview, null, mat, 0.45f);
                DrawMarker(preview[preview.Count - 1], mat);
            }

            foreach (var u in sim.Player.Units)
            {
                if (!u.IsFighting || u.Order != BattleOrder.MoveTo) continue;
                var mat = u.Running ? runPathMat : walkPathMat;
                float width = u == controller.Selected ? 0.4f : 0.22f;
                DrawPolyline(u.Path.Count > 0 ? u.Path : null, u, mat, width);
                DrawMarker(u.MovePoint, mat);
            }
        }

        readonly List<Vector2> lineBuffer = new List<Vector2>();

        void DrawPolyline(List<Vector2> points, BattleUnit from, Material mat, float width)
        {
            lineBuffer.Clear();
            if (from != null) lineBuffer.Add(from.Position);
            if (points != null) lineBuffer.AddRange(points);
            else if (from != null) lineBuffer.Add(from.MovePoint);

            int n = 0;
            for (int i = 0; i + 1 < lineBuffer.Count && n < Batch; i++)
            {
                var a = new Vector3(lineBuffer[i].x, 0.08f, lineBuffer[i].y);
                var b = new Vector3(lineBuffer[i + 1].x, 0.08f, lineBuffer[i + 1].y);
                var d = b - a;
                float len = d.magnitude;
                if (len < 0.01f) continue;
                buffer[n++] = Matrix4x4.TRS((a + b) * 0.5f, Quaternion.LookRotation(d / len, Vector3.up), new Vector3(width, 0.04f, len + width));
            }
            if (n > 0) Render(mat, cube, n);
        }

        void DrawMarker(Vector2 p, Material mat)
        {
            var m = Matrix4x4.TRS(new Vector3(p.x, 0.09f, p.y), Quaternion.identity, Vector3.one * 2f);
            Graphics.RenderMesh(Params(mat), ring, 0, m);
        }

        void DrawRings()
        {
            var g = sim.Player.General;
            if (sim.Player.GeneralAlive)
            {
                var m = Matrix4x4.TRS(new Vector3(g.Position.x, 0.06f, g.Position.y), Quaternion.identity, Vector3.one * BattleSimulation.CommandRadius);
                Graphics.RenderMesh(Params(ringMat), ring, 0, m);
            }

            var s = controller.Selected;
            if (s != null && s.IsActive)
            {
                float r = Mathf.Max(s.HalfWidth, s.HalfDepth) + 2f;
                var m = Matrix4x4.TRS(new Vector3(s.Position.x, 0.07f, s.Position.y), Quaternion.identity, Vector3.one * r);
                Graphics.RenderMesh(Params(selectionMat), ring, 0, m);
            }
        }

        void DrawDeployZone()
        {
            float zMid = -(BattleSimulation.DeployFront + BattleSimulation.DeployBack) * 0.5f;
            float depth = BattleSimulation.DeployBack - BattleSimulation.DeployFront;
            var m = Matrix4x4.TRS(new Vector3(0f, 0.03f, zMid), Quaternion.Euler(90f, 0f, 0f),
                new Vector3(BattleSimulation.DeployHalfWidth * 2f, depth, 1f));
            Graphics.RenderMesh(Params(zoneMat), quad, 0, m);
        }

        // ------------------------------------------------------------------ helpers

        void Render(Material m, Mesh mesh, int count) => Graphics.RenderMeshInstanced(Params(m), mesh, 0, buffer, count);

        // No shadows: they cost more than everything else together, and flat sprites don't need them.
        static RenderParams Params(Material m) => new RenderParams(m)
        {
            worldBounds = WorldBounds,
            shadowCastingMode = ShadowCastingMode.Off,
            receiveShadows = false,
        };

        Material MakeMaterial(Color c)
        {
            var m = new Material(baseMaterial) { color = c, enableInstancing = true };
            created.Add(m);
            return m;
        }

        /// <summary>Unlit, alpha-clipped, double-sided (mirrored sprites have flipped winding).</summary>
        Material MakeSpriteMaterial(Texture2D tex, Color tint)
        {
            var m = new Material(spriteShader) { enableInstancing = true, name = tex.name };
            m.SetTexture("_BaseMap", tex);
            m.SetColor("_BaseColor", tint);
            m.SetFloat("_AlphaClip", 1f);
            m.SetFloat("_Cutoff", 0.5f);
            m.SetFloat("_Cull", (float)CullMode.Off);
            m.EnableKeyword("_ALPHATEST_ON");
            m.renderQueue = (int)RenderQueue.AlphaTest;
            created.Add(m);
            return m;
        }

        static Mesh PrimitiveMesh(PrimitiveType type)
        {
            var go = GameObject.CreatePrimitive(type);
            var mesh = Instantiate(go.GetComponent<MeshFilter>().sharedMesh);
            Destroy(go);
            return mesh;
        }

        /// <summary>Flat ring (annulus) of radius 1 in the XZ plane; scale it to the wanted radius.</summary>
        static Mesh BuildRing(float inner, float outer, int segments)
        {
            var verts = new Vector3[segments * 2];
            var normals = new Vector3[segments * 2];
            var tris = new int[segments * 12];
            for (int i = 0; i < segments; i++)
            {
                float a = i / (float)segments * Mathf.PI * 2f;
                var dir = new Vector3(Mathf.Cos(a), 0f, Mathf.Sin(a));
                verts[i * 2] = dir * inner;
                verts[i * 2 + 1] = dir * outer;
                normals[i * 2] = normals[i * 2 + 1] = Vector3.up;
                int n = (i + 1) % segments;
                int t = i * 12;
                // Both windings, so the ring is visible whichever way it faces.
                tris[t] = i * 2; tris[t + 1] = n * 2; tris[t + 2] = i * 2 + 1;
                tris[t + 3] = i * 2 + 1; tris[t + 4] = n * 2; tris[t + 5] = n * 2 + 1;
                tris[t + 6] = i * 2; tris[t + 7] = i * 2 + 1; tris[t + 8] = n * 2;
                tris[t + 9] = i * 2 + 1; tris[t + 10] = n * 2 + 1; tris[t + 11] = n * 2;
            }
            var mesh = new Mesh { name = "Ring", vertices = verts, normals = normals, triangles = tris };
            mesh.RecalculateBounds();
            return mesh;
        }

        static float Hash(int n)
        {
            unchecked
            {
                uint x = (uint)n;
                x ^= x >> 16; x *= 0x7feb352d; x ^= x >> 15; x *= 0x846ca68b; x ^= x >> 16;
                return (x & 0xFFFFFF) / (float)0x1000000;
            }
        }
    }
}
