using UnityEngine;

namespace Imperium.Campaign
{
    /// <summary>
    /// Angled strategy camera that orbits a focus point on the ground.
    /// It does not read input itself: CampaignInputController calls Pan / DragPan / Zoom / FocusOn.
    /// </summary>
    public class CampaignCameraController : MonoBehaviour
    {
        [SerializeField] float pitch = 55f;
        [SerializeField] float yaw = 0f;

        [Header("Zoom")]
        [SerializeField] float distance = 30f;
        [SerializeField] float minDistance = 12f;
        [SerializeField] float maxDistance = 55f;
        [SerializeField] float zoomStep = 4f;

        [Header("Movement")]
        [Tooltip("Keyboard pan speed at the default distance (world units / second).")]
        [SerializeField] float panSpeed = 20f;
        [Tooltip("World units moved per pixel of mouse drag, per unit of distance.")]
        [SerializeField] float dragSpeed = 0.0016f;
        [SerializeField] float smoothing = 10f;

        Vector3 focus;
        Vector3 targetFocus;
        float currentDistance;
        Camera cam;
        bool orthographic;
        Bounds bounds;
        bool hasBounds;

        Quaternion GroundRotation => Quaternion.Euler(0f, yaw, 0f);

        void Awake()
        {
            currentDistance = distance;
            Apply();
        }

        /// <summary>
        /// Switches to an orthographic view at a fixed angle (the "2D seen at an angle" board look).
        /// Zoom values are orthographic sizes (half the visible height, in world units).
        /// </summary>
        public void ConfigureOrthographic(float pitchDegrees, float minSize, float maxSize, float size)
        {
            cam = GetComponent<Camera>();
            if (cam == null) return;
            orthographic = true;
            cam.orthographic = true;
            cam.nearClipPlane = 1f;
            cam.farClipPlane = 1000f;
            pitch = pitchDegrees;
            minDistance = minSize * 2f;
            maxDistance = maxSize * 2f;
            distance = currentDistance = Mathf.Clamp(size * 2f, minDistance, maxDistance);
            Apply();
        }

        public void SetBounds(Bounds worldBounds)
        {
            bounds = worldBounds;
            hasBounds = true;
            targetFocus = Clamp(targetFocus);
        }

        /// <summary>Move the focus in screen-aligned directions (x = right, y = forward).</summary>
        public void Pan(Vector2 direction, float deltaTime)
        {
            var move = GroundRotation * new Vector3(direction.x, 0f, direction.y);
            targetFocus = Clamp(targetFocus + move * (panSpeed * (distance / 30f) * deltaTime));
        }

        /// <summary>"Grab the map" panning from a mouse delta in pixels.</summary>
        public void DragPan(Vector2 pixelDelta)
        {
            Vector3 move;
            if (orthographic)
            {
                // Exactly follow the cursor: world units per pixel, stretched along z by the tilt.
                float perPixel = 2f * cam.orthographicSize / Screen.height;
                move = GroundRotation * new Vector3(pixelDelta.x * perPixel, 0f, pixelDelta.y * perPixel / Mathf.Sin(pitch * Mathf.Deg2Rad));
            }
            else move = GroundRotation * new Vector3(pixelDelta.x, 0f, pixelDelta.y) * (dragSpeed * distance);
            targetFocus = Clamp(targetFocus - move);
            focus = targetFocus; // dragging feels best without lag
        }

        public void Zoom(float steps)
        {
            // Proportional steps feel the same zoomed in or out.
            float step = orthographic ? distance * 0.15f : zoomStep;
            distance = Mathf.Clamp(distance - steps * step, minDistance, maxDistance);
        }

        public void FocusOn(Vector3 worldPoint, bool instant = false)
        {
            targetFocus = Clamp(new Vector3(worldPoint.x, 0f, worldPoint.z));
            if (instant)
            {
                focus = targetFocus;
                currentDistance = distance;
                Apply();
            }
        }

        void LateUpdate()
        {
            float t = 1f - Mathf.Exp(-smoothing * Time.unscaledDeltaTime);
            focus = Vector3.Lerp(focus, targetFocus, t);
            currentDistance = Mathf.Lerp(currentDistance, distance, t);
            Apply();
        }

        void Apply()
        {
            var rotation = Quaternion.Euler(pitch, yaw, 0f);
            if (orthographic)
            {
                cam.orthographicSize = currentDistance * 0.5f;
                transform.SetPositionAndRotation(focus - rotation * Vector3.forward * 300f, rotation);
                return;
            }
            transform.SetPositionAndRotation(focus - rotation * Vector3.forward * currentDistance, rotation);
        }

        Vector3 Clamp(Vector3 p)
        {
            if (!hasBounds) return p;
            return new Vector3(
                Mathf.Clamp(p.x, bounds.min.x, bounds.max.x),
                0f,
                Mathf.Clamp(p.z, bounds.min.z, bounds.max.z));
        }
    }
}
