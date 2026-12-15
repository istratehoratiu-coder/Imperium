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
            bool modal = hud != null && hud.IsModalOpen;
            HandleKeyboard(Keyboard.current, modal);
            HandleMouse(Mouse.current, modal);
        }

        void HandleKeyboard(Keyboard kb, bool modal)
        {
            if (kb == null) return;

            if (modal)
            {
                // Only the dialog's own keys work while it is open.
                if (kb.escapeKey.wasPressedThisFrame) hud.CancelModal();
                if (kb.enterKey.wasPressedThisFrame || kb.numpadEnterKey.wasPressedThisFrame) hud.ConfirmModal();
                if (kb.qKey.wasPressedThisFrame) hud.QuickResolveModal();
                return;
            }

            var move = Vector2.zero;
            if (kb.wKey.isPressed || kb.upArrowKey.isPressed) move.y += 1f;
            if (kb.sKey.isPressed || kb.downArrowKey.isPressed) move.y -= 1f;
            if (kb.dKey.isPressed || kb.rightArrowKey.isPressed) move.x += 1f;
            if (kb.aKey.isPressed || kb.leftArrowKey.isPressed) move.x -= 1f;
            if (move != Vector2.zero) cameraController.Pan(move.normalized, Time.unscaledDeltaTime);

            // Esc steps back one level: open panel -> selected army -> selected province.
            if (kb.escapeKey.wasPressedThisFrame && (hud == null || !hud.TryCloseActionPanel()))
            {
                if (manager.SelectedArmy != null) manager.SelectArmy(null);
                else manager.Select(null);
            }

            if (hud != null && kb.bKey.wasPressedThisFrame) hud.OpenBuildPanel();
            if (hud != null && kb.rKey.wasPressedThisFrame) hud.OpenRecruitPanel();

            if (kb.enterKey.wasPressedThisFrame || kb.numpadEnterKey.wasPressedThisFrame) manager.EndTurn();

            if (kb.fKey.wasPressedThisFrame)
            {
                var view = mapView.GetView(manager.Selected);
                if (view != null) cameraController.FocusOn(view.transform.position);
            }
        }

        void HandleMouse(Mouse mouse, bool modal)
        {
            if (mouse == null) return;

            Vector2 screenPos = mouse.position.ReadValue();
            bool overUI = modal || (hud != null && hud.IsPointerOverUI(screenPos));

            if (!modal && (mouse.rightButton.isPressed || mouse.middleButton.isPressed))
                cameraController.DragPan(mouse.delta.ReadValue());

            if (!overUI)
            {
                float scroll = mouse.scroll.ReadValue().y;
                if (scroll != 0f) cameraController.Zoom(Mathf.Sign(scroll));
            }

            ArmyView army = null;
            ProvinceView province = null;
            if (!overUI) Raycast(screenPos, out army, out province);
            mapView.SetHovered(province != null ? province.Province : null);

            if (!overUI && mouse.leftButton.wasPressedThisFrame)
                HandleClick(army != null ? army.Army : null, province != null ? province.Province : null);
        }

        /// <summary>
        /// With one of your armies selected, clicking a neighbouring province (or an enemy army in it) moves / attacks.
        /// Otherwise a click on an army selects it, and a click on a province selects the province.
        /// </summary>
        void HandleClick(ArmyState clickedArmy, ProvinceState clickedProvince)
        {
            bool clickedOwnArmy = clickedArmy != null && manager.IsPlayerArmy(clickedArmy);
            if (manager.IsPlayerArmy(manager.SelectedArmy) && clickedProvince != null && !clickedOwnArmy
                && manager.CanMoveSelectedTo(clickedProvince) == null)
            {
                manager.MoveSelectedArmy(clickedProvince);
                return;
            }

            if (clickedArmy != null) manager.SelectArmy(clickedArmy);
            else manager.Select(clickedProvince); // clicking the sea deselects
        }

        void Raycast(Vector2 screenPos, out ArmyView army, out ProvinceView province)
        {
            army = null;
            province = null;
            var ray = worldCamera.ScreenPointToRay(screenPos);
            // Sprites (armies, towns) first, then the painted region under the cursor.
            if (Physics.Raycast(ray, out var hit, 2000f))
            {
                army = hit.collider.GetComponentInParent<ArmyView>();
                province = hit.collider.GetComponentInParent<ProvinceView>();
                if (army != null || province != null) return;
            }
            province = mapView.GetView(mapView.ProvinceAt(ray));
        }
    }
}
