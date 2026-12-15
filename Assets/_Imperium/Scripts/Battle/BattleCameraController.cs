using UnityEngine;

namespace Imperium.Battle
{
    /// <summary>Free battle camera orbiting a ground focus point: pan, rotate, zoom. Input comes from BattleController.</summary>
    public class BattleCameraController : MonoBehaviour
    {
        [SerializeField] float pitch = 50f;
        [SerializeField] float yaw = 0f;
        [SerializeField] float distance = 90f;
        [SerializeField] float minDistance = 20f;
        [SerializeField] float maxDistance = 170f;
        [SerializeField] float zoomStep = 10f;
        [SerializeField] float panSpeed = 45f;
        [SerializeField] float rotateSpeed = 0.25f;
        [SerializeField] float dragSpeed = 0.0016f;
        [SerializeField] float smoothing = 10f;
        [SerializeField] Vector2 bounds = new Vector2(120f, 100f);

        Vector3 focus, targetFocus;
        float currentDistance, targetYaw;

        Quaternion GroundRotation => Quaternion.Euler(0f, yaw, 0f);

        void Awake()
        {
            currentDistance = distance;
            targetYaw = yaw;
            Apply();
        }

        public void FocusOn(Vector3 point, bool instant = false)
        {
            targetFocus = Clamp(new Vector3(point.x, 0f, point.z));
            if (!instant) return;
            focus = targetFocus;
            currentDistance = distance;
            Apply();
        }

        public void Pan(Vector2 direction, float dt)
        {
            var move = GroundRotation * new Vector3(direction.x, 0f, direction.y);
            targetFocus = Clamp(targetFocus + move * (panSpeed * (distance / 90f) * dt));
        }

        public void DragPan(Vector2 pixelDelta)
        {
            var move = GroundRotation * new Vector3(pixelDelta.x, 0f, pixelDelta.y);
            targetFocus = Clamp(targetFocus - move * (dragSpeed * distance));
            focus = targetFocus;
        }

        public void Rotate(float pixelDeltaX) => targetYaw += pixelDeltaX * rotateSpeed;
        public void RotateBy(float degrees) => targetYaw += degrees;
        public void Zoom(float steps) => distance = Mathf.Clamp(distance - steps * zoomStep, minDistance, maxDistance);

        void LateUpdate()
        {
            float t = 1f - Mathf.Exp(-smoothing * Time.unscaledDeltaTime);
            focus = Vector3.Lerp(focus, targetFocus, t);
            currentDistance = Mathf.Lerp(currentDistance, distance, t);
            yaw = Mathf.LerpAngle(yaw, targetYaw, t);
            Apply();
        }

        void Apply()
        {
            var rotation = Quaternion.Euler(pitch, yaw, 0f);
            transform.SetPositionAndRotation(focus - rotation * Vector3.forward * currentDistance, rotation);
        }

        Vector3 Clamp(Vector3 p) => new Vector3(Mathf.Clamp(p.x, -bounds.x, bounds.x), 0f, Mathf.Clamp(p.z, -bounds.y, bounds.y));
    }
}
