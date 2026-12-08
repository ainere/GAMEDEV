using UnityEngine;

namespace MidnightLighthouse
{
    /// <summary>Swings an object (hanging lamp, sign) about a local axis, with gusts modulating the amplitude.</summary>
    public sealed class PendulumSwing : MonoBehaviour
    {
        [SerializeField] private Vector3 localAxis = Vector3.forward;
        [SerializeField] private float amplitudeDegrees = 6f;
        [SerializeField] private float periodSeconds = 2.8f;
        [SerializeField] private float phaseOffset = 0f; // radians
        [SerializeField] private bool randomizePhase = true;
        [SerializeField] private float gustAmount = 0.35f;

        private Quaternion baseRotation;
        private float phase;
        private float gustSeed;

        private void Awake()
        {
            baseRotation = transform.localRotation;
            phase = phaseOffset + (randomizePhase ? UnityEngine.Random.value * Mathf.PI * 2f : 0f);
            gustSeed = UnityEngine.Random.value * 100f;
        }

        private void OnDisable()
        {
            transform.localRotation = baseRotation;
        }

        private void Update()
        {
            if (localAxis.sqrMagnitude < 1e-6f) return;
            float t = Time.time;
            float gust = 1f + gustAmount * (Mathf.PerlinNoise(t * 0.15f + gustSeed, 0.5f) * 2f - 1f);
            float swing = Mathf.Sin(t * Mathf.PI * 2f / Mathf.Max(0.01f, periodSeconds) + phase);
            transform.localRotation = baseRotation * Quaternion.AngleAxis(amplitudeDegrees * Mathf.Max(0f, gust) * swing, localAxis.normalized);
        }
    }
}
