using System.Collections.Generic;
using Imperium.Data;
using UnityEngine;
using UnityEngine.Rendering;

namespace Imperium.Battle
{
    /// <summary>
    /// Draws the battle: ground, deployment zone, every soldier (GPU instancing, no GameObjects per soldier),
    /// missile volleys, the general's command radius and the selection marker.
    /// </summary>
    public class BattleRenderer : MonoBehaviour
    {
        [SerializeField] Color groundColor = new Color(0.42f, 0.5f, 0.3f);
        [SerializeField] Color deployZoneColor = new Color(0.5f, 0.62f, 0.36f);
        [SerializeField] Color horseColor = new Color(0.4f, 0.28f, 0.18f);
        [SerializeField] Color generalColor = new Color(0.95f, 0.8f, 0.3f);
        [SerializeField] Color commandRingColor = new Color(1f, 0.85f, 0.3f);
        [SerializeField] Color selectionColor = new Color(0.4f, 1f, 0.4f);
        [SerializeField] Color missileColor = new Color(0.2f, 0.15f, 0.1f);

        const int MaxInstances = 1023;

        BattleSimulation sim;
        BattleController controller;
        Material baseMaterial;
        Mesh capsule, cube, ring, quad;
        Material horseMat, ringMat, selectionMat, missileMat, generalMat, zoneMat;
        readonly Dictionary<(int side, UnitClass cls), Material> bodyMats = new Dictionary<(int, UnitClass), Material>();
        readonly List<Material> created = new List<Material>();
        readonly Matrix4x4[] bodies = new Matrix4x4[MaxInstances];
        readonly Matrix4x4[] horses = new Matrix4x4[MaxInstances];
        readonly Matrix4x4[] missiles = new Matrix4x4[MaxInstances];
        GameObject ground;
        static readonly Bounds WorldBounds = new Bounds(Vector3.zero, new Vector3(500f, 100f, 500f));

        public void Init(BattleSimulation simulation, BattleController owner, Material material)
        {
            sim = simulation;
            controller = owner;
            baseMaterial = material;

            capsule = PrimitiveMesh(PrimitiveType.Capsule);
            cube = PrimitiveMesh(PrimitiveType.Cube);
            quad = PrimitiveMesh(PrimitiveType.Quad);
            ring = BuildRing(0.92f, 1f, 64);

            horseMat = MakeMaterial(horseColor);
            ringMat = MakeMaterial(commandRingColor);
            selectionMat = MakeMaterial(selectionColor);
            missileMat = MakeMaterial(missileColor);
            generalMat = MakeMaterial(generalColor);
            zoneMat = MakeMaterial(deployZoneColor);

            ground = GameObject.CreatePrimitive(PrimitiveType.Plane);
            ground.name = "Ground";
            ground.transform.SetParent(transform, false);
            ground.transform.localScale = new Vector3(40f, 1f, 40f);
            ground.GetComponent<Renderer>().sharedMaterial = MakeMaterial(groundColor);
            Destroy(ground.GetComponent<Collider>());
        }

        void OnDestroy()
        {
            foreach (var m in created) Destroy(m);
            foreach (var m in new[] { capsule, cube, quad, ring }) if (m != null) Destroy(m);
        }

        void LateUpdate()
        {
            if (sim == null) return;
            float t = Time.time;

            if (controller.Phase == BattlePhase.Deploy) DrawDeployZone();

            foreach (var u in sim.Units)
                if (u.IsActive) DrawUnit(u, t);

            DrawVolleys();
            DrawRings();
        }

        // ------------------------------------------------------------------ soldiers

        void DrawUnit(BattleUnit u, float t)
        {
            int men = Mathf.Min(u.Men, MaxInstances);
            if (men <= 0) return;

            var fwd = new Vector3(u.Forward.x, 0f, u.Forward.y);
            var right = new Vector3(u.Right.x, 0f, u.Right.y);
            var center = new Vector3(u.Position.x, 0f, u.Position.y);
            var rot = Quaternion.LookRotation(fwd, Vector3.up);
            int files = u.Files;
            int ranks = Mathf.CeilToInt(men / (float)files);
            bool routing = u.Status == UnitStatus.Routing;
            bool melee = u.Status == UnitStatus.Melee;
            bool moving = u.Status == UnitStatus.Moving || routing;

            for (int i = 0; i < men; i++)
            {
                int file = i % files, rank = i / files;
                float x = (file - (files - 1) * 0.5f) * u.Spacing;
                float z = ((ranks - 1) * 0.5f - rank) * u.Spacing;

                // Stable per-soldier randomness so the block doesn't look like a perfect grid.
                float h1 = Hash(u.Id * 7919 + i), h2 = Hash(u.Id * 104729 + i * 31);
                x += (h1 - 0.5f) * u.Spacing * 0.35f;
                z += (h2 - 0.5f) * u.Spacing * 0.35f;
                if (routing) { x *= 1.8f + h2; z *= 1.8f + h1; }
                if (melee && rank < 2) z += Mathf.Sin(t * 6f + i) * 0.25f;
                float bob = moving ? Mathf.Abs(Mathf.Sin(t * 8f + h1 * 6f)) * 0.12f : 0f;

                var p = center + right * x + fwd * z;
                if (u.IsCavalry)
                {
                    horses[i] = Matrix4x4.TRS(p + Vector3.up * (0.75f + bob), rot, new Vector3(0.55f, 0.8f, 1.7f));
                    bodies[i] = Matrix4x4.TRS(p + Vector3.up * (1.75f + bob), rot, new Vector3(0.42f, 0.45f, 0.42f));
                }
                else
                {
                    bodies[i] = Matrix4x4.TRS(p + Vector3.up * (0.85f + bob), rot, new Vector3(0.45f, 0.85f, 0.45f));
                }
            }

            var bodyMat = u.IsGeneral ? generalMat : BodyMaterial(u);
            Graphics.RenderMeshInstanced(Params(bodyMat), capsule, 0, bodies, men);
            if (u.IsCavalry) Graphics.RenderMeshInstanced(Params(horseMat), cube, 0, horses, men);
        }

        Material BodyMaterial(BattleUnit u)
        {
            var key = (u.Side.Index, u.Class);
            if (!bodyMats.TryGetValue(key, out var m))
            {
                // Same faction colour for the whole side, slightly tinted per class so unit types are readable.
                var tint = u.Class switch
                {
                    UnitClass.Missile => Color.white,
                    UnitClass.HeavyInfantry => new Color(0.25f, 0.25f, 0.3f),
                    UnitClass.Spearmen => new Color(0.3f, 0.4f, 0.8f),
                    UnitClass.Cavalry => new Color(0.9f, 0.7f, 0.4f),
                    _ => u.Side.Color,
                };
                bodyMats[key] = m = MakeMaterial(Color.Lerp(u.Side.Color, tint, 0.3f));
            }
            return m;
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
                float arc = Mathf.Min(18f, Vector3.Distance(from, to) * 0.25f);
                for (int i = 0; i < v.Count && n < MaxInstances; i++)
                {
                    float spread = (Hash(i * 13 + (int)(v.Time * 10f)) - 0.5f) * 10f;
                    var side = Vector3.Cross(Vector3.up, dir) * spread;
                    var p = Vector3.Lerp(from, to, k) + side + Vector3.up * (1.5f + Mathf.Sin(k * Mathf.PI) * arc);
                    float slope = Mathf.Cos(k * Mathf.PI) * arc * Mathf.PI / Mathf.Max(1f, Vector3.Distance(from, to));
                    var rot = Quaternion.LookRotation(dir + Vector3.up * slope, Vector3.up);
                    missiles[n++] = Matrix4x4.TRS(p, rot, new Vector3(0.08f, 0.08f, 1.2f));
                }
            }
            if (n > 0) Graphics.RenderMeshInstanced(Params(missileMat), cube, 0, missiles, n);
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

        static RenderParams Params(Material m) => new RenderParams(m)
        {
            worldBounds = WorldBounds,
            shadowCastingMode = ShadowCastingMode.On,
            receiveShadows = true,
        };

        Material MakeMaterial(Color c)
        {
            var m = new Material(baseMaterial) { color = c, enableInstancing = true };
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
