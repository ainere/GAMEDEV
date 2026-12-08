using UnityEngine;

namespace MidnightLighthouse
{
    /// <summary>Floats an object (buoy, boat) with phase-shifted heave, roll and pitch around its starting pose.</summary>
    public sealed class Bobber : MonoBehaviour
    {
        [SerializeField] private float heaveAmplitude = 0.12f;
        [SerializeField] private float heavePeriod = 3.2f;
        [SerializeField] private float rollDegrees = 4f;
        [SerializeField] private float pitchDegrees = 2.5f;
        [SerializeField] private float phaseOffset = 0f; // radians
        [SerializeField] private bool randomizePhase = true;

        private Vector3 basePosition;
        private Quaternion baseRotation;
        private float phase;

        private void Awake()
        {
            basePosition = transform.localPosition;
            baseRotation = transform.localRotation;
            phase = phaseOffset + (randomizePhase ? UnityEngine.Random.value * Mathf.PI * 2f : 0f);
        }

        private void OnDisable()
        {
            transform.localPosition = basePosition;
            transform.localRotation = baseRotation;
        }

        private void Update()
        {
            float angle = Time.time * Mathf.PI * 2f / Mathf.Max(0.01f, heavePeriod) + phase;
            transform.localPosition = basePosition + Vector3.up * (Mathf.Sin(angle) * heaveAmplitude);
            float roll = Mathf.Sin(angle * 0.83f + 1.1f) * rollDegrees;
            float pitch = Mathf.Sin(angle * 1.17f + 2.3f) * pitchDegrees;
            transform.localRotation = baseRotation * Quaternion.Euler(pitch, 0f, roll);
        }
    }
}
