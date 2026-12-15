using UnityEngine;

namespace Imperium.Campaign
{
    /// <summary>A province's town on the map: its sprite (inside a camera-facing billboard) and its owner's banner.</summary>
    public class ProvinceView : MonoBehaviour
    {
        const float HoverScale = 1.08f;
        const float SelectedScale = 1.18f;
        const float ScaleSpeed = 3f;

        public ProvinceState Province { get; private set; }

        /// <summary>Just above the town sprite, where the HUD puts the province's name tag.</summary>
        public Vector3 LabelAnchor => transform.position + billboard.up * (labelHeight * scale);

        Transform billboard;
        Renderer banner;
        float labelHeight;
        float scale = 1f;
        float targetScale = 1f;

        public void Init(ProvinceState province, Transform billboardRoot, Renderer bannerRenderer, float labelAnchorHeight)
        {
            Province = province;
            billboard = billboardRoot;
            banner = bannerRenderer;
            labelHeight = labelAnchorHeight;
        }

        public void SetHighlight(bool hovered, bool selected) =>
            targetScale = selected ? SelectedScale : hovered ? HoverScale : 1f;

        public void SetBanner(Material material)
        {
            if (banner != null && banner.sharedMaterial != material) banner.sharedMaterial = material;
        }

        void Update()
        {
            if (Mathf.Approximately(scale, targetScale)) return;
            scale = Mathf.MoveTowards(scale, targetScale, ScaleSpeed * Time.deltaTime);
            billboard.localScale = Vector3.one * scale;
        }
    }
}
