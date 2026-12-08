using UnityEngine;

namespace MidnightLighthouse
{
    /// <summary>Spins the transform about a local axis at a constant rate.</summary>
    public sealed class Rotator : MonoBehaviour
    {
        [SerializeField] private Vector3 localAxis = Vector3.up;
        [SerializeField] private float degreesPerSecond = 20f;

        private void Update()
        {
            if (localAxis.sqrMagnitude < 1e-6f) return;
            transform.Rotate(localAxis.normalized, degreesPerSecond * Time.deltaTime, Space.Self);
        }
    }
}
