using UnityEngine;

namespace Imperium.Campaign
{
    /// <summary>Marker on an army figure so clicks can find the army. Shows a ring when selected.</summary>
    public class ArmyView : MonoBehaviour
    {
        public ArmyState Army { get; private set; }

        GameObject selectionRing;

        public void Init(ArmyState army, GameObject ring)
        {
            Army = army;
            selectionRing = ring;
            SetSelected(false);
        }

        public void SetSelected(bool selected)
        {
            if (selectionRing != null) selectionRing.SetActive(selected);
        }
    }
}
