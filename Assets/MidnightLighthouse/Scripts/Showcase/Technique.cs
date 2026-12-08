namespace MidnightLighthouse
{
    /// <summary>The rendering techniques the showcase can switch on and off, in key order 1..8.</summary>
    public enum Technique
    {
        PostProcessing,
        BakedLightmaps,
        LightProbes,
        ReflectionProbes,
        RealtimeLights,
        Particles,
        Fog,
        LightBeams
    }
}
