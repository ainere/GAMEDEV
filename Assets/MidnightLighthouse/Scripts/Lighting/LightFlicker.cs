using UnityEngine;

namespace MidnightLighthouse
{
    /// <summary>Perlin-noise flicker of light intensity and renderer emission around their starting values.</summary>
    public sealed class LightFlicker : MonoBehaviour
    {
        [SerializeField] private Light[] lights;
        [SerializeField] private Renderer[] emissiveRenderers;
        [SerializeField] private float amplitude = 0.12f;
        [SerializeField] private float speed = 3f;
        [SerializeField] private bool randomizePhase = true;

        private float[] baseIntensity;
        private Color[] baseEmission;
        private bool[] hasEmission;
        private float[] lightPhase;
        private float[] rendererPhase;
        private MaterialPropertyBlock block;

        private void Awake()
        {
            block = new MaterialPropertyBlock();
            int lightCount = lights != null ? lights.Length : 0;
            int rendererCount = emissiveRenderers != null ? emissiveRenderers.Length : 0;
            baseIntensity = new float[lightCount];
            lightPhase = new float[lightCount];
            baseEmission = new Color[rendererCount];
            hasEmission = new bool[rendererCount];
            rendererPhase = new float[rendererCount];

            for (int i = 0; i < lightCount; i++)
            {
                if (lights[i] != null) baseIntensity[i] = lights[i].intensity;
                lightPhase[i] = randomizePhase ? UnityEngine.Random.value * 100f : i * 7.31f;
            }
            for (int i = 0; i < rendererCount; i++)
            {
                Renderer r = emissiveRenderers[i];
                if (r != null && r.sharedMaterial != null && r.sharedMaterial.HasProperty(ShaderIds.EmissionColor))
                {
                    baseEmission[i] = r.sharedMaterial.GetColor(ShaderIds.EmissionColor);
                    hasEmission[i] = true;
                }
                rendererPhase[i] = randomizePhase ? UnityEngine.Random.value * 100f : i * 5.17f + 3.3f;
            }
        }

        private void OnDisable()
        {
            if (baseIntensity == null) return;
            for (int i = 0; i < baseIntensity.Length; i++)
                if (lights[i] != null) lights[i].intensity = baseIntensity[i];
            for (int i = 0; i < hasEmission.Length; i++)
                if (emissiveRenderers[i] != null) emissiveRenderers[i].SetPropertyBlock(null);
        }

        private void Update()
        {
            float t = Time.time * speed;
            for (int i = 0; i < baseIntensity.Length; i++)
            {
                if (lights[i] == null) continue;
                lights[i].intensity = baseIntensity[i] * Factor(t + lightPhase[i], i);
            }
            for (int i = 0; i < hasEmission.Length; i++)
            {
                Renderer r = emissiveRenderers[i];
                if (r == null || !hasEmission[i]) continue;
                Color c = baseEmission[i] * Factor(t + rendererPhase[i], i + 31);
                c.a = baseEmission[i].a;
                r.GetPropertyBlock(block);
                block.SetColor(ShaderIds.EmissionColor, c);
                r.SetPropertyBlock(block);
            }
        }

        private float Factor(float x, int row)
        {
            float n = Mathf.PerlinNoise(x, row * 17.3f) * 2f - 1f;
            return Mathf.Max(0f, 1f + n * amplitude);
        }
    }
}
