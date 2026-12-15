using System.Collections.Generic;
using System.Linq;
using Imperium.Campaign;
using Imperium.Data;
using UnityEngine;

namespace Imperium.Battle
{
    /// <summary>A volley of missiles in flight, for the renderer.</summary>
    public struct Volley
    {
        public Vector2 From;
        public Vector2 To;
        public float Time;
        public int Count;
    }

    /// <summary>
    /// The battle rules, as plain C#. Runs in fixed steps; knows nothing about rendering or input.
    /// Side 0 is always the player and deploys at the bottom (negative z), facing +z.
    /// </summary>
    public class BattleSimulation
    {
        // ---- tuning ----------------------------------------------------------------
        public const float FieldHalfWidth = 110f;
        public const float FieldHalfDepth = 90f;
        public const float DeployFront = 40f;    // deployment zone: |z| between DeployFront and DeployBack
        public const float DeployBack = 82f;
        public const float DeployHalfWidth = 100f;
        public const float CommandRadius = 45f;
        public const float TimeLimit = 900f;     // seconds of battle; then the defender holds the field

        const float SpeedScale = 1.6f;
        const float RangeScale = 4f;
        const float MeleeRate = 0.6f;            // damage per front-rank fighter per second, scaled by att/(att+def)
        const float RangedRate = 0.7f;           // damage per shooter per volley
        const float VolleyCooldown = 4f;
        const int StartingAmmo = 12;
        const float ChargeDuration = 3f;
        const float RoutAtStrength = 0.12f;

        // Pace and stamina
        public const float MinStaminaToRun = 15f;
        const float RunMultiplier = 1.7f;
        const float ChargeDistance = 30f;        // attackers break into a run this close to their target
        const float RunDrain = 3.2f;             // stamina per second while running
        const float MeleeDrain = 1.2f;
        const float WalkRecovery = 0.4f;
        const float RestRecovery = 2f;

        public readonly List<BattleSide> Sides = new List<BattleSide>();
        public readonly List<BattleUnit> Units = new List<BattleUnit>();
        public readonly List<Volley> Volleys = new List<Volley>();
        public readonly List<string> Log = new List<string>();
        public string Location;
        public float Time { get; private set; }
        public bool IsOver { get; private set; }
        public BattleSide Winner { get; private set; }
        public bool PlayerRetreated { get; private set; }

        public BattleSide Player => Sides[0];
        public BattleSide Enemy => Sides[1];

        readonly BattleAI enemyAI;
        int nextId = 1;

        public BattleSimulation(BattleRequest request)
        {
            Location = request.Location;

            // Player always side 0 (bottom). If neither side is the player (shouldn't happen), the attacker takes that slot.
            bool attackerIsPlayer = request.Attacker.IsPlayer || !request.Defender.IsPlayer;
            var bottom = attackerIsPlayer ? request.Attacker : request.Defender;
            var top = attackerIsPlayer ? request.Defender : request.Attacker;

            Sides.Add(CreateSide(0, bottom, attackerIsPlayer, Vector2.up, -FieldHalfDepth - 5f));
            Sides.Add(CreateSide(1, top, !attackerIsPlayer, Vector2.down, FieldHalfDepth + 5f));

            var defender = Sides.First(s => !s.IsAttacker);
            if (request.DefenderHomeBonus) defender.DefenseMultiplier = 1.1f;

            foreach (var side in Sides) AutoDeploy(side);
            enemyAI = new BattleAI(this, Enemy);
            enemyAI.AssignInitialOrders();
            AssignDefaultOrders(Player);
        }

        BattleSide CreateSide(int index, BattleSideRequest r, bool isAttacker, Vector2 forward, float edgeZ)
        {
            var side = new BattleSide
            {
                Index = index,
                Name = CampaignManager.OwnerName(r.Faction),
                Color = CampaignManager.OwnerColor(r.Faction),
                IsPlayer = index == 0,
                IsAttacker = isAttacker,
                Forward = forward,
                EdgeZ = edgeZ,
            };

            foreach (var source in r.Units.Where(u => u != null && u.Men > 0))
                AddUnit(side, CreateUnit(side, source));

            side.General = CreateGeneral(side, r.GeneralName);
            AddUnit(side, side.General);
            return side;
        }

        void AddUnit(BattleSide side, BattleUnit unit)
        {
            side.Units.Add(unit);
            Units.Add(unit);
        }

        BattleUnit CreateUnit(BattleSide side, UnitState source)
        {
            var d = source.Definition;
            var u = new BattleUnit
            {
                Id = nextId++,
                Side = side,
                Source = source,
                Definition = d,
                Name = d.displayName,
                Class = d.unitClass,
                MaxMen = d.men,
                StartMen = source.Men,
                Men = source.Men,
                HealthPerMan = d.healthPerMan,
                Attack = d.attack,
                Defense = d.defense,
                BaseMorale = d.morale,
                Morale = d.morale,
                Speed = d.speed * SpeedScale,
                Range = d.range * RangeScale,
                Ammo = d.range > 0f ? StartingAmmo : 0,
                Forward = side.Forward,
            };
            SetFormation(u);
            return u;
        }

        BattleUnit CreateGeneral(BattleSide side, string generalName)
        {
            var u = new BattleUnit
            {
                Id = nextId++,
                Side = side,
                IsGeneral = true,
                Name = string.IsNullOrEmpty(generalName) ? "General" : generalName,
                Class = UnitClass.Cavalry,
                MaxMen = 30,
                StartMen = 30,
                Men = 30,
                HealthPerMan = 16f,
                Attack = 14,
                Defense = 14,
                BaseMorale = 95,
                Morale = 95,
                Speed = 4.5f * SpeedScale,
                Forward = side.Forward,
                Order = BattleOrder.Hold,
            };
            SetFormation(u);
            return u;
        }

        static void SetFormation(BattleUnit u)
        {
            if (u.IsCavalry)
            {
                u.Spacing = 2.0f;
                u.Files = Mathf.Clamp(Mathf.RoundToInt(Mathf.Sqrt(u.MaxMen * 2.5f)), 6, 16);
            }
            else
            {
                u.Spacing = 1.1f;
                u.Files = Mathf.Clamp(Mathf.RoundToInt(Mathf.Sqrt(u.MaxMen * 3f)), 8, 26);
            }
        }

        // ------------------------------------------------------------------ deployment

        public static float SideSign(BattleSide side) => side.Index == 0 ? -1f : 1f;

        /// <summary>Default layout: missile troops in front, infantry in one or two lines, cavalry on the wings, general behind.</summary>
        void AutoDeploy(BattleSide side)
        {
            float s = SideSign(side);
            var units = side.Units.Where(u => !u.IsGeneral).ToList();
            var missile = units.Where(u => u.Class == UnitClass.Missile).ToList();
            var cavalry = units.Where(u => u.Class == UnitClass.Cavalry).ToList();
            var infantry = units.Except(missile).Except(cavalry)
                .OrderBy(u => u.Class == UnitClass.HeavyInfantry ? 1 : 0).ToList();

            // Split infantry into two lines if one would be too wide.
            var line1 = new List<BattleUnit>();
            var line2 = new List<BattleUnit>();
            float width = 0f;
            foreach (var u in infantry)
            {
                float w = u.HalfWidth * 2f + 4f;
                if (width + w > 150f) line2.Add(u);
                else { line1.Add(u); width += w; }
            }

            PlaceLine(missile, s * (DeployFront + 4f));
            float line1Z = s * (DeployFront + 16f);
            float line1Width = PlaceLine(line1, line1Z);
            PlaceLine(line2, s * (DeployFront + 30f));

            // Cavalry alternates left and right wings beside the main line.
            float left = -line1Width * 0.5f - 6f, right = line1Width * 0.5f + 6f;
            for (int i = 0; i < cavalry.Count; i++)
            {
                var u = cavalry[i];
                if (i % 2 == 0) { u.Position = new Vector2(Mathf.Max(-DeployHalfWidth + u.HalfWidth, left - u.HalfWidth), line1Z); left -= u.HalfWidth * 2f + 4f; }
                else { u.Position = new Vector2(Mathf.Min(DeployHalfWidth - u.HalfWidth, right + u.HalfWidth), line1Z); right += u.HalfWidth * 2f + 4f; }
            }

            side.General.Position = new Vector2(0f, s * (DeployBack - 8f));
            foreach (var u in side.Units)
            {
                u.Position = ClampToDeployZone(side, u, u.Position);
                u.MovePoint = u.Position;
            }
        }

        static float PlaceLine(List<BattleUnit> line, float z)
        {
            const float gap = 4f;
            float total = line.Sum(u => u.HalfWidth * 2f) + gap * Mathf.Max(0, line.Count - 1);
            float x = -total * 0.5f;
            // Centre the line, placing units from the middle outwards would be nicer; left-to-right is fine for now.
            foreach (var u in line)
            {
                u.Position = new Vector2(x + u.HalfWidth, z);
                x += u.HalfWidth * 2f + gap;
            }
            return total;
        }

        public static Vector2 ClampToDeployZone(BattleSide side, BattleUnit u, Vector2 p)
        {
            float s = SideSign(side);
            float zMin = Mathf.Min(s * DeployFront, s * DeployBack) + u.HalfDepth;
            float zMax = Mathf.Max(s * DeployFront, s * DeployBack) - u.HalfDepth;
            return new Vector2(
                Mathf.Clamp(p.x, -DeployHalfWidth + u.HalfWidth, DeployHalfWidth - u.HalfWidth),
                Mathf.Clamp(p.y, zMin, zMax));
        }

        public static BattleOrder DefaultOrder(BattleUnit u, bool attacker) => u.IsGeneral ? BattleOrder.Hold
            : u.Class == UnitClass.Missile ? BattleOrder.Skirmish
            : u.Class == UnitClass.Cavalry ? BattleOrder.Flank
            : attacker ? BattleOrder.Attack : BattleOrder.Hold;

        void AssignDefaultOrders(BattleSide side)
        {
            foreach (var u in side.Units) u.Order = DefaultOrder(u, side.IsAttacker);
        }

        // ------------------------------------------------------------------ commands

        /// <summary>Can the player give this unit a new order right now? (Always true for the general while he lives.)</summary>
        public bool IsCommandable(BattleUnit u) =>
            u != null && u.Side == Player && u.IsFighting && Player.GeneralAlive && (u.IsGeneral || u.InCommandRange);

        public void SetOrder(BattleUnit u, BattleOrder order, BattleUnit target = null)
        {
            u.Order = order;
            u.OrderTarget = target;
            u.Path.Clear();
            u.FlankDone = false;
            u.FlankSign = 0;
            u.FlankTarget = null;
            if (order == BattleOrder.Hold) u.MovePoint = u.Position;
        }

        public void MoveTo(BattleUnit u, Vector2 point)
        {
            SetOrder(u, BattleOrder.MoveTo);
            u.MovePoint = ClampToField(point);
        }

        /// <summary>Move along a drawn path (at least one point). The unit holds at the last point.</summary>
        public void MoveAlong(BattleUnit u, IList<Vector2> path)
        {
            SetOrder(u, BattleOrder.MoveTo);
            foreach (var p in path) u.Path.Add(ClampToField(p));
            u.MovePoint = u.Path[u.Path.Count - 1];
        }

        /// <summary>The player gives up: every unit routs and the battle ends as a defeat.</summary>
        public void Retreat()
        {
            if (IsOver) return;
            foreach (var u in Player.Units.Where(u => u.IsFighting)) u.Status = UnitStatus.Routing;
            PlayerRetreated = true;
            End(Enemy);
        }

        // ------------------------------------------------------------------ simulation step

        public void Tick(float dt)
        {
            if (IsOver) return;
            Time += dt;

            UpdateCommandRanges();
            enemyAI.Update(dt);

            foreach (var u in Units)
                if (u.IsActive) UpdateUnit(u, dt);

            foreach (var u in Units)
                if (u.IsFighting && u.MeleeOpponent != null) ApplyMelee(u, dt);

            foreach (var u in Units)
                if (u.IsFighting) UpdateShooting(u, dt);

            UpdateMorale(dt);
            Separate(dt);
            Volleys.RemoveAll(v => Time - v.Time > 2f);

            if (Player.Defeated) End(Enemy);
            else if (Enemy.Defeated) End(Player);
            else if (Time >= TimeLimit) End(Sides.First(s => !s.IsAttacker));
        }

        void End(BattleSide winner)
        {
            IsOver = true;
            Winner = winner;
        }

        void UpdateCommandRanges()
        {
            foreach (var u in Units)
            {
                var g = u.Side.General;
                bool alive = u.Side.GeneralAlive;
                u.NearGeneral = alive && !u.IsGeneral && Vector2.Distance(u.Position, g.Position) <= CommandRadius;
                u.InCommandRange = u.IsGeneral ? alive : u.NearGeneral;
            }
        }

        void UpdateUnit(BattleUnit u, float dt)
        {
            u.ChargeTime = Mathf.Max(0f, u.ChargeTime - dt);
            u.RecentMovement *= Mathf.Exp(-dt);

            if (u.Status == UnitStatus.Routing)
            {
                var flee = new Vector2(u.Position.x, u.Side.EdgeZ);
                u.IsRunningNow = true; // panic: runs regardless of fatigue
                Step(u, flee, dt, RunMultiplier * 0.9f, faceMovement: true);
                UpdateStamina(u, dt, moved: true);
                if (Mathf.Abs(u.Position.y) >= FieldHalfDepth) u.Status = UnitStatus.Fled;
                return;
            }

            // Keep fighting the current opponent while still in contact; otherwise look for a new one.
            if (u.MeleeOpponent != null && (!u.MeleeOpponent.IsFighting || !Overlaps(u, u.MeleeOpponent, 1.5f)))
                u.MeleeOpponent = null;
            if (u.MeleeOpponent == null)
            {
                var contact = FindContact(u);
                if (contact != null) EnterMelee(u, contact);
            }
            if (u.MeleeOpponent != null)
            {
                u.Status = UnitStatus.Melee;
                u.IsRunningNow = false;
                u.Stamina = Mathf.Max(0f, u.Stamina - MeleeDrain * dt);
                Face(u, u.MeleeOpponent.Position - u.Position, dt);
                return;
            }

            Vector2? destination = null;
            float speedFactor = 1f;
            bool charge = false; // close enough to the target to break into a run
            bool faceMovement = true;
            BattleUnit faceTarget = null;

            switch (u.Order)
            {
                case BattleOrder.Attack:
                {
                    var t = ValidTarget(u.OrderTarget) ?? NearestEnemy(u);
                    if (t == null) break;
                    float dist = Vector2.Distance(u.Position, t.Position);
                    if (u.CanShoot && dist <= u.Range * 0.85f) { faceTarget = t; break; }
                    destination = t.Position;
                    charge = dist < ChargeDistance + t.HalfDepth;
                    break;
                }
                case BattleOrder.Flank:
                {
                    var t = ValidTarget(u.OrderTarget) ?? NearestEnemy(u);
                    if (t == null) break;
                    if (t != u.FlankTarget) { u.FlankTarget = t; u.FlankDone = false; u.FlankSign = 0; }
                    if (!u.FlankDone)
                    {
                        if (u.FlankSign == 0) u.FlankSign = Vector2.Dot(u.Position - t.Position, t.Right) >= 0f ? 1 : -1;
                        var flankPoint = t.Position + t.Right * (u.FlankSign * (t.HalfWidth + u.HalfWidth + 14f)) - t.Forward * (t.HalfDepth + 6f);
                        flankPoint = ClampToField(flankPoint);
                        if (Vector2.Distance(u.Position, flankPoint) < 6f || (t.Status == UnitStatus.Melee && Vector2.Distance(u.Position, t.Position) < 30f))
                            u.FlankDone = true;
                        else destination = flankPoint;
                    }
                    if (u.FlankDone)
                    {
                        destination = t.Position;
                        charge = Vector2.Distance(u.Position, t.Position) < ChargeDistance + t.HalfDepth;
                    }
                    break;
                }
                case BattleOrder.Skirmish:
                {
                    var e = NearestEnemy(u);
                    if (e == null) break;
                    float d = Vector2.Distance(u.Position, e.Position);
                    bool shooter = u.CanShoot;
                    float tooClose = shooter ? u.Range * 0.55f : 30f;
                    float tooFar = shooter ? u.Range * 0.9f : 45f;
                    if (d < tooClose)
                    {
                        // Fall back, facing the enemy, towards our own side.
                        var away = (u.Position - e.Position).normalized + new Vector2(0f, SideSign(u.Side)) * 0.5f;
                        destination = ClampToField(u.Position + away.normalized * 10f);
                        charge = true; // skirmishers run to keep their distance
                        faceMovement = false;
                        faceTarget = e;
                    }
                    else if (d > tooFar) destination = e.Position;
                    else faceTarget = e;
                    break;
                }
                case BattleOrder.MoveTo:
                    while (u.Path.Count > 1 && Vector2.Distance(u.Position, u.Path[0]) < 2f) u.Path.RemoveAt(0);
                    if (Vector2.Distance(u.Position, u.MovePoint) < 1.5f) { u.Order = BattleOrder.Hold; u.Path.Clear(); }
                    else destination = u.Path.Count > 0 ? u.Path[0] : u.MovePoint;
                    break;
                case BattleOrder.Hold:
                    if (Vector2.Distance(u.Position, u.MovePoint) > 2f) destination = u.MovePoint;
                    else faceTarget = NearestEnemy(u, 70f);
                    break;
            }

            if (destination.HasValue)
            {
                // Run when ordered to, or for the final charge; never when exhausted.
                u.IsRunningNow = (u.Running || charge) && u.CanRun;
                if (u.IsRunningNow) speedFactor *= RunMultiplier;
                else if (u.Stamina < 30f) speedFactor *= 0.85f;
                if (!faceMovement && faceTarget != null) Face(u, faceTarget.Position - u.Position, dt);
                Step(u, destination.Value, dt, speedFactor, faceMovement);
                u.Status = UnitStatus.Moving;
                UpdateStamina(u, dt, moved: true);
            }
            else
            {
                u.IsRunningNow = false;
                if (faceTarget != null) Face(u, faceTarget.Position - u.Position, dt);
                u.Status = UnitStatus.Ready;
                UpdateStamina(u, dt, moved: false);
            }
        }

        void UpdateStamina(BattleUnit u, float dt, bool moved)
        {
            float change = u.IsRunningNow ? -RunDrain : moved ? WalkRecovery : RestRecovery;
            u.Stamina = Mathf.Clamp(u.Stamina + change * dt, 0f, 100f);
        }

        void Step(BattleUnit u, Vector2 destination, float dt, float speedFactor, bool faceMovement)
        {
            var delta = destination - u.Position;
            float dist = delta.magnitude;
            if (dist < 0.05f) return;
            float step = Mathf.Min(dist, u.Speed * speedFactor * dt);
            u.Position = ClampToField(u.Position + delta / dist * step);
            u.RecentMovement += step;
            if (faceMovement) Face(u, delta, dt);
        }

        static void Face(BattleUnit u, Vector2 direction, float dt)
        {
            if (direction.sqrMagnitude < 0.001f) return;
            var from = new Vector3(u.Forward.x, 0f, u.Forward.y);
            var to = new Vector3(direction.x, 0f, direction.y).normalized;
            var r = Vector3.RotateTowards(from, to, Mathf.Deg2Rad * 120f * dt, 0f);
            u.Forward = new Vector2(r.x, r.z).normalized;
        }

        void EnterMelee(BattleUnit u, BattleUnit enemy)
        {
            u.MeleeOpponent = enemy;
            if (u.IsRunningNow) u.ChargeTime = ChargeDuration; // came in running: charge bonus
            if (enemy.MeleeOpponent == null) enemy.MeleeOpponent = u;
        }

        BattleUnit FindContact(BattleUnit u)
        {
            BattleUnit best = null;
            float bestDist = float.MaxValue;
            foreach (var e in Units)
            {
                if (e.Side == u.Side || !e.IsFighting) continue;
                if (!Overlaps(u, e, 0.8f)) continue;
                float d = (e.Position - u.Position).sqrMagnitude;
                if (d < bestDist) { bestDist = d; best = e; }
            }
            return best;
        }

        // ------------------------------------------------------------------ combat

        void ApplyMelee(BattleUnit a, float dt)
        {
            var o = a.MeleeOpponent;
            int fighters = Mathf.Min(a.Men, a.Files * (a.IsCavalry ? 1 : 2));
            float charge = a.ChargeTime > 0f ? (a.IsCavalry ? 10f : 4f) : 0f;
            float att = (a.Attack + a.BonusAgainst(o) + charge) * a.FatigueFactor;
            float def = o.Defense * o.Side.DefenseMultiplier * o.FatigueFactor
                        * (o.Order == BattleOrder.Hold && o.RecentMovement < 1f ? 1.2f : 1f);

            // Hits on the flank or rear hurt more and shake morale.
            var dirFromTarget = (a.Position - o.Position).normalized;
            float facing = Vector2.Dot(o.Forward, dirFromTarget);
            float angle = facing > 0.5f ? 1f : facing > -0.5f ? 1.6f : 2.2f;

            float damage = fighters * MeleeRate * att / (att + def) * angle * dt;
            Damage(o, damage);
            if (angle > 1f) o.Morale -= (angle > 2f ? 6f : 3f) * dt;
        }

        void UpdateShooting(BattleUnit u, float dt)
        {
            if (!u.CanShoot || u.MeleeOpponent != null) return;
            u.FireCooldown -= dt;
            if (u.FireCooldown > 0f) return;

            var target = ValidTarget(u.OrderTarget);
            if (target == null || Vector2.Distance(u.Position, target.Position) > u.Range || EngagedWithFriend(target, u.Side))
                target = NearestEnemy(u, u.Range, skipEngaged: true);
            if (target == null) return;

            u.FireCooldown = VolleyCooldown;
            u.Ammo--;
            float att = u.Attack + u.BonusAgainst(target);
            float def = target.Defense * 0.6f * target.Side.DefenseMultiplier;
            Damage(target, u.Men * RangedRate * att / (att + def));
            Volleys.Add(new Volley { From = u.Position, To = target.Position, Time = Time, Count = Mathf.Clamp(u.Men / 6, 4, 20) });
        }

        bool EngagedWithFriend(BattleUnit enemy, BattleSide friends) =>
            enemy.MeleeOpponent != null && enemy.MeleeOpponent.Side == friends;

        void Damage(BattleUnit u, float hp)
        {
            u.LastHitTime = Time;
            u.DamageTaken += hp;
            int kills = Mathf.FloorToInt(u.DamageTaken / u.HealthPerMan);
            if (kills <= 0) return;

            kills = Mathf.Min(kills, u.Men);
            u.Men -= kills;
            u.DamageTaken -= kills * u.HealthPerMan;
            u.Morale -= kills / (float)u.MaxMen * 100f * 0.9f * (u.NearGeneral ? 0.75f : 1f);

            if (u.Men <= 0)
            {
                u.Men = 0;
                u.Status = UnitStatus.Dead;
                Disengage(u);
                if (u.IsGeneral) OnGeneralDied(u.Side);
            }
        }

        void OnGeneralDied(BattleSide side)
        {
            side.GeneralDied = true;
            Log.Add($"Generalul {side.General.Name} a căzut!");
            foreach (var u in side.Units) u.Morale -= 25f;
        }

        void UpdateMorale(float dt)
        {
            foreach (var u in Units)
            {
                if (!u.IsFighting) continue;

                bool calm = u.MeleeOpponent == null && Time - u.LastHitTime > 4f;
                if (calm)
                {
                    float cap = u.BaseMorale + (u.NearGeneral ? 10f : 0f);
                    u.Morale = Mathf.Min(cap, u.Morale + (1f + (u.NearGeneral ? 1.5f : 0f)) * dt);
                }

                if (u.Morale <= 0f || u.Men <= u.MaxMen * RoutAtStrength) Rout(u);
            }
        }

        void Rout(BattleUnit u)
        {
            u.Status = UnitStatus.Routing;
            u.Morale = 0f;
            Disengage(u);
            if (u.IsGeneral) Log.Add($"Generalul {u.Name} fuge de pe câmp!");

            // Panic spreads to friends nearby.
            foreach (var f in u.Side.Units)
                if (f != u && f.IsFighting && Vector2.Distance(f.Position, u.Position) < 45f)
                    f.Morale -= 8f;
        }

        void Disengage(BattleUnit u)
        {
            u.MeleeOpponent = null;
            foreach (var other in Units)
                if (other.MeleeOpponent == u) other.MeleeOpponent = null;
        }

        /// <summary>Gently pushes apart friendly units that overlap, so formations don't merge.</summary>
        void Separate(float dt)
        {
            for (int i = 0; i < Units.Count; i++)
            {
                var a = Units[i];
                if (!a.IsFighting) continue;
                for (int j = i + 1; j < Units.Count; j++)
                {
                    var b = Units[j];
                    if (!b.IsFighting || a.Side != b.Side || !Overlaps(a, b, 0f)) continue;
                    var push = a.Position - b.Position;
                    if (push.sqrMagnitude < 0.01f) push = Vector2.right;
                    push = push.normalized * 3f * dt;
                    if (a.MeleeOpponent == null) a.Position += push;
                    if (b.MeleeOpponent == null) b.Position -= push;
                }
            }
        }

        // ------------------------------------------------------------------ queries

        BattleUnit ValidTarget(BattleUnit t) => t != null && t.IsFighting ? t : null;

        public BattleUnit NearestEnemy(BattleUnit u, float maxDistance = float.MaxValue, bool skipEngaged = false)
        {
            BattleUnit best = null;
            float bestDist = maxDistance * maxDistance;
            foreach (var e in Units)
            {
                if (e.Side == u.Side || !e.IsFighting) continue;
                if (skipEngaged && EngagedWithFriend(e, u.Side)) continue;
                float d = (e.Position - u.Position).sqrMagnitude;
                if (d < bestDist) { bestDist = d; best = e; }
            }
            return best;
        }

        /// <summary>Unit whose formation contains the point (with some margin), closest first.</summary>
        public BattleUnit UnitAt(Vector2 point, float margin = 1.5f)
        {
            BattleUnit best = null;
            float bestDist = float.MaxValue;
            foreach (var u in Units)
            {
                if (!u.IsActive) continue;
                var local = point - u.Position;
                float x = Vector2.Dot(local, u.Right), z = Vector2.Dot(local, u.Forward);
                if (Mathf.Abs(x) > u.HalfWidth + margin || Mathf.Abs(z) > u.HalfDepth + margin) continue;
                float d = local.sqrMagnitude;
                if (d < bestDist) { bestDist = d; best = u; }
            }
            return best;
        }

        /// <summary>Do the two formations (as oriented rectangles grown by margin) overlap? Separating-axis test.</summary>
        public static bool Overlaps(BattleUnit a, BattleUnit b, float margin)
        {
            var d = b.Position - a.Position;
            return !Separated(a, b, d, a.Right, margin) && !Separated(a, b, d, a.Forward, margin)
                && !Separated(a, b, d, b.Right, margin) && !Separated(a, b, d, b.Forward, margin);
        }

        static bool Separated(BattleUnit a, BattleUnit b, Vector2 d, Vector2 axis, float margin) =>
            Mathf.Abs(Vector2.Dot(d, axis)) > Extent(a, axis) + Extent(b, axis) + margin;

        static float Extent(BattleUnit u, Vector2 axis) =>
            Mathf.Abs(Vector2.Dot(u.Right, axis)) * u.HalfWidth + Mathf.Abs(Vector2.Dot(u.Forward, axis)) * u.HalfDepth;

        static Vector2 ClampToField(Vector2 p) =>
            new Vector2(Mathf.Clamp(p.x, -FieldHalfWidth, FieldHalfWidth), Mathf.Clamp(p.y, -FieldHalfDepth - 10f, FieldHalfDepth + 10f));

        // ------------------------------------------------------------------ result

        public BattleOutcome BuildOutcome()
        {
            var attacker = Sides.First(s => s.IsAttacker);
            var outcome = new BattleOutcome
            {
                AttackerWon = Winner == attacker,
                PlayerRetreated = PlayerRetreated,
            };
            foreach (var u in Units)
            {
                if (u.Source == null) continue;
                int men = u.Status == UnitStatus.Dead ? 0 : u.Men;
                if (PlayerRetreated && u.Side == Player) men = Mathf.RoundToInt(men * 0.9f); // cost of breaking off
                outcome.Survivors[u.Source] = men;
            }
            return outcome;
        }
    }
}
