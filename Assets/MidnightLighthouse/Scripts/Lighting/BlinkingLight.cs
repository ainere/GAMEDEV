using UnityEngine;

namespace MidnightLighthouse
{
    /// <summary>Periodic soft blink for a marker buoy: emission and an optional light fade together.</summary>
    public sealed class BlinkingLight : MonoBehaviour
    {
        [SerializeField] private Renderer[] emissiveRenderers;
        [SerializeField] private Light optionalLight;
        [SerializeField, ColorUsage(false, true)] private Color emissionColor = new Color(6f, 0.4f, 0.3f);
        [SerializeField] private float periodSeconds = 3f;
        [SerializeField] private float litFraction = 0.25f;
        [SerializeField] private float fadeSeconds = 0.15f;

        private MaterialPropertyBlock block;
        private float baseIntensity;
        private float level;
        private float timeOffset;

        private void Awake()
        {
            block = new MaterialPropertyBlock();
            if (optionalLight != null) baseIntensity = optionalLight.intensity;
            timeOffset = UnityEngine.Random.value * Mathf.Max(0.01f, periodSeconds);
            Apply(0f);
        }

        private void OnDisable()
        {
            if (emissiveRenderers != null)
                foreach (Renderer r in emissiveRenderers)
                    if (r != null) r.SetPropertyBlock(null);
            if (optionalLight != null) optionalLight.intensity = baseIntensity;
        }

        private void Update()
        {
            float period = Mathf.Max(0.01f, periodSeconds);
            float phase = Mathf.Repeat(Time.time + timeOffset, period) / period;
            float target = phase < Mathf.Clamp01(litFraction) ? 1f : 0f;
            float step = fadeSeconds > 0.0001f ? Time.deltaTime / fadeSeconds : 1f;
            level = Mathf.MoveTowards(level, target, step);
            Apply(level);
        }

        private void Apply(float value)
        {
            if (optionalLight != null)
            {
                // Only the intensity is animated. The enabled flag belongs to the realtime lights toggle, which
                // would otherwise be undone on the next blink.
                optionalLight.intensity = baseIntensity * value;
            }
            if (emissiveRenderers == null) return;
            Color c = emissionColor * value;
            c.a = 1f;
            foreach (Renderer r in emissiveRenderers)
            {
                if (r == null) continue;
                r.GetPropertyBlock(block);
                block.SetColor(ShaderIds.EmissionColor, c);
                r.SetPropertyBlock(block);
            }
        }
    }
}
