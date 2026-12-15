using UnityEngine;

namespace Imperium.Campaign
{
    /// <summary>Visual for one province: a coloured land disc plus its settlement. Created by CampaignMapView.</summary>
    public class ProvinceView : MonoBehaviour
    {
        const float HoverLift = 0.1f;
        const float SelectedLift = 0.25f;
        const float LiftSpeed = 2f;

        public ProvinceState Province { get; private set; }
        public Vector3 LabelAnchor => transform.position + Vector3.up * labelHeight;

        Material landMaterial;
        Vector3 basePosition;
        float labelHeight;
        float lift;
        float targetLift;

        public void Init(ProvinceState province, Material land, float labelAnchorHeight)
        {
            Province = province;
            landMaterial = land;
            labelHeight = labelAnchorHeight;
            basePosition = transform.localPosition;
        }

        /// <param name="moveTint">When an army is selected: colour marking this province as a move / conquest / attack target.</param>
        public void SetVisualState(bool hovered, bool selected, bool neighborOfSelected, Color? moveTint = null)
        {
            Color c = CampaignManager.OwnerColor(Province.Owner);
            if (moveTint.HasValue) c = Color.Lerp(c, moveTint.Value, 0.55f);
            float tint = selected ? 0.45f : hovered ? 0.3f : neighborOfSelected ? 0.15f : 0f;
            landMaterial.color = Color.Lerp(c, Color.white, tint);
            targetLift = selected ? SelectedLift : hovered ? HoverLift : 0f;
        }

        void Update()
        {
            if (Mathf.Approximately(lift, targetLift)) return;
            lift = Mathf.MoveTowards(lift, targetLift, LiftSpeed * Time.deltaTime);
            transform.localPosition = basePosition + Vector3.up * lift;
        }

        void OnDestroy()
        {
            if (landMaterial != null) Destroy(landMaterial);
        }
    }
}
