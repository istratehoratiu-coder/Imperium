using Imperium.UI;
using UnityEngine;
using UnityEngine.InputSystem;

namespace Imperium.Campaign
{
    /// <summary>Reads mouse and keyboard on the campaign map and turns them into camera moves and commands.</summary>
    public class CampaignInputController : MonoBehaviour
    {
        [SerializeField] CampaignManager manager;
        [SerializeField] CampaignMapView mapView;
        [SerializeField] CampaignCameraController cameraController;
        [SerializeField] CampaignHUD hud;
        [SerializeField] Camera worldCamera;

        void Update()
        {
            HandleKeyboard(Keyboard.current);
            HandleMouse(Mouse.current);
        }

        void HandleKeyboard(Keyboard kb)
        {
            if (kb == null) return;

            var move = Vector2.zero;
            if (kb.wKey.isPressed || kb.upArrowKey.isPressed) move.y += 1f;
            if (kb.sKey.isPressed || kb.downArrowKey.isPressed) move.y -= 1f;
            if (kb.dKey.isPressed || kb.rightArrowKey.isPressed) move.x += 1f;
            if (kb.aKey.isPressed || kb.leftArrowKey.isPressed) move.x -= 1f;
            if (move != Vector2.zero) cameraController.Pan(move.normalized, Time.unscaledDeltaTime);

            // Esc closes the build/recruit panel first, then clears the selection.
            if (kb.escapeKey.wasPressedThisFrame && (hud == null || !hud.TryCloseActionPanel()))
                manager.Select(null);

            if (hud != null && kb.bKey.wasPressedThisFrame) hud.OpenBuildPanel();
            if (hud != null && kb.rKey.wasPressedThisFrame) hud.OpenRecruitPanel();

            if (kb.enterKey.wasPressedThisFrame || kb.numpadEnterKey.wasPressedThisFrame) manager.EndTurn();

            if (kb.fKey.wasPressedThisFrame)
            {
                var view = mapView.GetView(manager.Selected);
                if (view != null) cameraController.FocusOn(view.transform.position);
            }
        }

        void HandleMouse(Mouse mouse)
        {
            if (mouse == null) return;

            Vector2 screenPos = mouse.position.ReadValue();
            bool overUI = hud != null && hud.IsPointerOverUI(screenPos);

            if (mouse.rightButton.isPressed || mouse.middleButton.isPressed)
                cameraController.DragPan(mouse.delta.ReadValue());

            if (!overUI)
            {
                float scroll = mouse.scroll.ReadValue().y;
                if (scroll != 0f) cameraController.Zoom(Mathf.Sign(scroll));
            }

            ProvinceState pointed = overUI ? null : RaycastProvince(screenPos);
            mapView.SetHovered(pointed);

            if (!overUI && mouse.leftButton.wasPressedThisFrame)
                manager.Select(pointed); // clicking the sea deselects
        }

        ProvinceState RaycastProvince(Vector2 screenPos)
        {
            var ray = worldCamera.ScreenPointToRay(screenPos);
            if (!Physics.Raycast(ray, out var hit, 500f)) return null;
            var view = hit.collider.GetComponentInParent<ProvinceView>();
            return view != null ? view.Province : null;
        }
    }
}
