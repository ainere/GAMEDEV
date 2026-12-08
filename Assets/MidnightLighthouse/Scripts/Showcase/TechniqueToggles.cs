using System.Collections.Generic;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.Rendering;
using UnityEngine.Rendering.Universal;

namespace MidnightLighthouse
{
    /// <summary>Keys 1..8 switch individual rendering techniques on and off; 0 restores everything.</summary>
    public sealed class TechniqueToggles : MonoBehaviour
    {
        [SerializeField] private Camera targetCamera;
        [SerializeField] private Light[] realtimeLights;
        [SerializeField] private GameObject[] particleRoots;
        [SerializeField] private GameObject[] lightBeams;

        private static readonly Key[] Keys =
        {
            Key.Digit1, Key.Digit2, Key.Digit3, Key.Digit4, Key.Digit5, Key.Digit6, Key.Digit7, Key.Digit8
        };
        private static readonly LightmapData[] NoLightmaps = new LightmapData[0];

        private readonly TechniqueState state = new TechniqueState();
        private UniversalAdditionalCameraData cameraData;
        private LightmapData[] cachedLightmaps;
        private LightProbes cachedLightProbes;
        private ReflectionProbe[] reflectionProbes;
        private bool cachedFog;

        /// <summary>When false the number keys are ignored.</summary>
        public bool InputEnabled { get; set; } = true;
        public event System.Action<Technique, bool> Changed;

        private void Awake()
        {
            if (targetCamera != null) cameraData = targetCamera.GetUniversalAdditionalCameraData();
            cachedLightmaps = LightmapSettings.lightmaps;
            cachedLightProbes = LightmapSettings.lightProbes;
            reflectionProbes = UnityEngine.Object.FindObjectsByType<ReflectionProbe>();
            cachedFog = RenderSettings.fog;
        }

        public bool IsOn(Technique technique)
        {
            return state.IsOn(technique);
        }

        public void Toggle(Technique technique)
        {
            Set(technique, !state.IsOn(technique));
        }

        public void Set(Technique technique, bool on)
        {
            if (!state.Set(technique, on)) return;
            Apply(technique, on);
            if (Changed != null) Changed(technique, on);
        }

        public void ResetAll()
        {
            IReadOnlyList<Technique> changed = state.ResetAll();
            for (int i = 0; i < changed.Count; i++)
            {
                Apply(changed[i], true);
                if (Changed != null) Changed(changed[i], true);
            }
        }

        private void OnDestroy()
        {
            foreach (Technique technique in state.ResetAll()) Apply(technique, true);
        }

        private void Update()
        {
            if (!InputEnabled || !GameInput.GameplayActive) return;
            if (GameInput.KeyPressed(Key.Digit0)) { ResetAll(); return; }
            for (int i = 0; i < Keys.Length; i++)
                if (GameInput.KeyPressed(Keys[i])) { Toggle((Technique)i); return; }
        }

        private void Apply(Technique technique, bool on)
        {
            switch (technique)
            {
                case Technique.PostProcessing:
                    if (cameraData != null) cameraData.renderPostProcessing = on;
                    break;
                case Technique.BakedLightmaps:
                    if (cachedLightmaps != null && cachedLightmaps.Length > 0)
                        LightmapSettings.lightmaps = on ? cachedLightmaps : NoLightmaps;
                    break;
                case Technique.LightProbes:
                    if (cachedLightProbes != null) LightmapSettings.lightProbes = on ? cachedLightProbes : null;
                    break;
                case Technique.ReflectionProbes:
                    foreach (ReflectionProbe probe in reflectionProbes)
                        if (probe != null) probe.enabled = on;
                    break;
                case Technique.RealtimeLights:
                    if (realtimeLights != null)
                        foreach (Light l in realtimeLights)
                            if (l != null) l.enabled = on;
                    break;
                case Technique.Particles:
                    SetActive(particleRoots, on);
                    break;
                case Technique.Fog:
                    RenderSettings.fog = on && cachedFog;
                    break;
                case Technique.LightBeams:
                    SetActive(lightBeams, on);
                    break;
            }
        }

        private static void SetActive(GameObject[] objects, bool on)
        {
            if (objects == null) return;
            foreach (GameObject go in objects)
                if (go != null) go.SetActive(on);
        }
    }
}
