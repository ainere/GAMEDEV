// MidnightLighthouse/NightSky
// Procedural night skybox for URP 17.6. Everything is derived from the view direction (no screen-space
// data), so it renders correctly into the environment cubemap used for baked ambient and reflections.
//
// Fog: deliberately NOT applied. The skybox sits at the far plane, so MixFog would paint it a flat fog
// colour, and the cubemap bake for ambient/reflections would inherit that. The horizon glow band does
// the job of blending sky into the hazy sea line instead.
Shader "MidnightLighthouse/NightSky"
{
    Properties
    {
        [Header(Gradient)]
        _ZenithColor ("Zenith Color", Color) = (0.010, 0.022, 0.060, 1)
        _HorizonColor ("Horizon Color", Color) = (0.060, 0.110, 0.180, 1)
        _GroundColor ("Ground Color", Color) = (0.012, 0.020, 0.030, 1)
        _HorizonSharpness ("Horizon Sharpness", Range(0.5, 20)) = 5
        _HorizonGlowColor ("Horizon Glow Color", Color) = (0.13, 0.20, 0.28, 1)

        [Header(Stars)]
        _StarDensity ("Star Density (cells per cube face)", Range(20, 600)) = 260
        _StarBrightness ("Star Brightness", Range(0, 8)) = 2.2
        _TwinkleSpeed ("Twinkle Speed", Range(0, 10)) = 2.5

        [Header(Galaxy Band)]
        _GalaxyColor ("Galaxy Color", Color) = (0.42, 0.46, 0.62, 1)
        _GalaxyIntensity ("Galaxy Intensity", Range(0, 2)) = 0.18

        [Header(Moon)]
        _MoonDirection ("Moon Direction (world, towards moon)", Vector) = (-0.55, 0.32, 0.77, 0)
        [HDR] _MoonColor ("Moon Color", Color) = (1.75, 1.8, 1.95, 1)
        _MoonSize ("Moon Angular Radius (deg)", Range(0.1, 10)) = 1.6
        _MoonGlowColor ("Moon Glow Color", Color) = (0.22, 0.30, 0.42, 1)
        _MoonGlowSize ("Moon Glow Size (deg)", Range(1, 90)) = 14

        [Header(Clouds)]
        _CloudColor ("Cloud Color", Color) = (0.07, 0.09, 0.13, 1)
        _CloudCoverage ("Cloud Coverage", Range(0, 1)) = 0.42
        _CloudSharpness ("Cloud Sharpness", Range(0.5, 20)) = 3
        _CloudSpeed ("Cloud Speed (xy)", Vector) = (0.006, 0.0025, 0, 0)
        _CloudScale ("Cloud Scale", Range(0.05, 10)) = 1.3

        [Header(Output)]
        _Exposure ("Exposure", Range(0, 8)) = 1
    }

    SubShader
    {
        Tags
        {
            "RenderPipeline" = "UniversalPipeline"
            "Queue" = "Background"
            "RenderType" = "Background"
            "PreviewType" = "Skybox"
        }

        Pass
        {
            Name "NightSky"
            Cull Off
            ZWrite Off

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex SkyVertex
            #pragma fragment SkyFragment

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

            CBUFFER_START(UnityPerMaterial)
                half4 _ZenithColor;
                half4 _HorizonColor;
                half4 _GroundColor;
                float _HorizonSharpness;
                half4 _HorizonGlowColor;
                float _StarDensity;
                float _StarBrightness;
                float _TwinkleSpeed;
                half4 _GalaxyColor;
                float _GalaxyIntensity;
                float4 _MoonDirection;
                half4 _MoonColor;
                float _MoonSize;
                half4 _MoonGlowColor;
                float _MoonGlowSize;
                half4 _CloudColor;
                float _CloudCoverage;
                float _CloudSharpness;
                float4 _CloudSpeed;
                float _CloudScale;
                float _Exposure;
            CBUFFER_END

            struct Attributes
            {
                float4 positionOS : POSITION;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 direction  : TEXCOORD0;
                UNITY_VERTEX_OUTPUT_STEREO
            };

            static const float kMaxOutput = 8.0;

            Varyings SkyVertex(Attributes input)
            {
                Varyings output = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);
                output.positionCS = TransformObjectToHClip(input.positionOS.xyz);
                // Skybox mesh is centred on the camera; object-space position is the world view direction.
                output.direction = input.positionOS.xyz;
                return output;
            }

            // ---------------------------------------------------------------- hashing / noise

            float Hash13(float3 p)
            {
                p = frac(p * 0.1031);
                p += dot(p, p.zyx + 31.32);
                return frac((p.x + p.y) * p.z);
            }

            float3 Hash33(float3 p)
            {
                p = frac(p * float3(0.1031, 0.1030, 0.0973));
                p += dot(p, p.yxz + 33.33);
                return frac((p.xxy + p.yxx) * p.zyx);
            }

            float Hash12(float2 p)
            {
                float3 p3 = frac(float3(p.xyx) * 0.1031);
                p3 += dot(p3, p3.yzx + 33.33);
                return frac((p3.x + p3.y) * p3.z);
            }

            float ValueNoise2(float2 p)
            {
                float2 i = floor(p);
                float2 f = frac(p);
                float2 u = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(Hash12(i), Hash12(i + float2(1, 0)), u.x),
                            lerp(Hash12(i + float2(0, 1)), Hash12(i + float2(1, 1)), u.x), u.y);
            }

            float ValueNoise3(float3 p)
            {
                float3 i = floor(p);
                float3 f = frac(p);
                float3 u = f * f * (3.0 - 2.0 * f);
                float n000 = Hash13(i);
                float n100 = Hash13(i + float3(1, 0, 0));
                float n010 = Hash13(i + float3(0, 1, 0));
                float n110 = Hash13(i + float3(1, 1, 0));
                float n001 = Hash13(i + float3(0, 0, 1));
                float n101 = Hash13(i + float3(1, 0, 1));
                float n011 = Hash13(i + float3(0, 1, 1));
                float n111 = Hash13(i + float3(1, 1, 1));
                float x00 = lerp(n000, n100, u.x);
                float x10 = lerp(n010, n110, u.x);
                float x01 = lerp(n001, n101, u.x);
                float x11 = lerp(n011, n111, u.x);
                return lerp(lerp(x00, x10, u.y), lerp(x01, x11, u.y), u.z);
            }

            // ---------------------------------------------------------------- stars

            // Cube-face mapping with an atan warp so cells are close to equal-area (no pole pinching).
            // Returns face uv in [0,1] and a face id.
            float2 CubeFaceUV(float3 d, out float faceId)
            {
                float3 a = abs(d);
                float2 uv;
                if (a.x >= a.y && a.x >= a.z)
                {
                    uv = d.zy / a.x;
                    faceId = d.x > 0 ? 0 : 1;
                }
                else if (a.y >= a.z)
                {
                    uv = d.xz / a.y;
                    faceId = d.y > 0 ? 2 : 3;
                }
                else
                {
                    uv = d.xy / a.z;
                    faceId = d.z > 0 ? 4 : 5;
                }
                uv = atan(uv) * (4.0 / PI); // [-1,1], equalised
                return uv * 0.5 + 0.5;
            }

            // One star layer. Each cell holds at most one star, jittered inside the cell's middle
            // so it never crosses a cell edge (a single lookup is enough). The star's radius is
            // widened to at least the pixel footprint and its brightness scaled down to match, so it
            // stays a crisp point that does not shimmer as the camera turns, and so low-res cubemap
            // faces get a dim glow instead of fireflies.
            half3 StarLayer(float2 faceUV, float faceId, float cells, float footprint, float probability, float seed, float t)
            {
                float2 p = faceUV * cells;
                float2 cell = floor(p);
                float2 local = frac(p);
                float3 h = Hash33(float3(cell, faceId * 17.0 + seed));
                if (h.z > probability)
                    return 0;

                float2 center = 0.25 + 0.5 * Hash33(float3(cell.yx, faceId + seed * 3.1)).xy;
                float dist = length(local - center); // in cell units

                float brightness = pow(h.x, 5.0) * 0.9 + 0.1 * h.x; // many faint, few bright
                float radius = lerp(0.035, 0.09, h.x);
                float fp = footprint * cells * 0.75;
                float effRadius = max(radius, fp);
                float energy = (radius * radius) / (effRadius * effRadius);
                float shape = exp(-(dist * dist) / (effRadius * effRadius) * 2.5);

                float twinkle = 1.0 + 0.35 * sin(t * _TwinkleSpeed * (0.6 + h.y * 1.4) + h.y * 40.0);
                // Colour temperature: blue-white to warm, mostly neutral.
                half3 tint = lerp(half3(0.72, 0.82, 1.0), half3(1.0, 0.86, 0.68), (half)saturate(h.y * 1.4 - 0.2));
                return tint * (half)(brightness * shape * energy * twinkle);
            }

            // ---------------------------------------------------------------- fragment

            half4 SkyFragment(Varyings input) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);

                float3 dir = normalize(input.direction);
                float h = dir.y;
                float t = _Time.y;

                float3 moonDir = _MoonDirection.xyz;
                moonDir = dot(moonDir, moonDir) > 1e-6 ? normalize(moonDir) : float3(0, 0.3, 1);

                // --- gradient
                float k = max(_HorizonSharpness, 0.01);
                float up = (1.0 - exp(-saturate(h) * k)) / (1.0 - exp(-k));
                half3 sky = lerp(_HorizonColor.rgb, _ZenithColor.rgb, (half)up);
                float down = saturate(-h * k * 2.0);
                sky = lerp(sky, _GroundColor.rgb, (half)smoothstep(0.0, 1.0, down));

                // Horizon glow band, a little stronger under the moon's azimuth.
                float2 dirXZ = dir.xz / max(length(dir.xz), 1e-4);
                float2 moonXZ = moonDir.xz / max(length(moonDir.xz), 1e-4);
                float azimuthToMoon = saturate(dot(dirXZ, moonXZ) * 0.5 + 0.5);
                float glowBand = exp(-abs(h) * k * 3.0);
                sky += _HorizonGlowColor.rgb * (half)(glowBand * (0.6 + 0.8 * pow(azimuthToMoon, 4.0)));

                // --- moon geometry
                float cosToMoon = dot(dir, moonDir);
                float angle = acos(clamp(cosToMoon, -1.0, 1.0));
                float moonRadius = radians(max(_MoonSize, 0.01));
                float glowRadius = radians(max(_MoonGlowSize, 0.1));
                float aboveHorizon = smoothstep(-0.03, 0.02, h);

                float halo = 0.7 * exp(-angle / glowRadius) + 0.3 * exp(-angle / (moonRadius * 3.0));
                halo *= aboveHorizon;

                // --- clouds (dome projection, 3 octaves)
                float domeY = max(h, 0.0) + 0.12;
                float2 cloudUV = dir.xz / domeY * _CloudScale + t * _CloudSpeed.xy * 10.0;
                float n = ValueNoise2(cloudUV) * 0.55
                        + ValueNoise2(cloudUV * 2.17 + 13.1) * 0.30
                        + ValueNoise2(cloudUV * 4.73 + 41.7) * 0.15;
                float coverEdge = 1.0 - _CloudCoverage;
                float density = saturate((n - coverEdge) * max(_CloudSharpness, 0.01));
                density = density * density * (3.0 - 2.0 * density);
                density *= smoothstep(0.0, 0.18, h); // thin out towards the horizon
                // Silver lining: thin cloud edges catch the moonlight near the moon.
                float nearMoon = exp(-angle / (glowRadius * 0.9));
                float edge = saturate(density * (1.0 - density) * 4.0);
                half3 cloudLit = _CloudColor.rgb * (0.7h + 0.3h * (half)saturate(h * 2.0))
                               + _MoonGlowColor.rgb * (half)(nearMoon * (0.5 + 2.5 * edge))
                               + _MoonColor.rgb * (half)(nearMoon * nearMoon * edge * 0.25);

                // --- stars
                float faceId;
                float2 faceUV = CubeFaceUV(dir, faceId);
                float footprint = max(fwidth(faceUV.x), fwidth(faceUV.y));
                // Galaxy band: tilted great circle, two octaves of 3D noise along it.
                float3 galaxyNormal = normalize(float3(0.35, 0.55, -0.76));
                float bandDist = dot(dir, galaxyNormal);
                float band = exp(-(bandDist * bandDist) / (0.16 * 0.16));
                float gNoise = ValueNoise3(dir * 4.0) * 0.6 + ValueNoise3(dir * 11.0 + 7.3) * 0.4;
                float rift = 1.0 - 0.6 * exp(-(bandDist - 0.03) * (bandDist - 0.03) / (0.035 * 0.035)) * smoothstep(0.35, 0.7, gNoise);
                float galaxy = band * saturate(gNoise * 1.4 - 0.15) * rift;

                float cells = max(_StarDensity, 1.0);
                half3 stars = StarLayer(faceUV, faceId, cells, footprint, 0.20 + 0.25 * band, 0.0, t);
                stars += StarLayer(faceUV, faceId, cells * 2.3, footprint, 0.10 + 0.30 * band, 7.0, t) * 0.55h;
                float starMask = smoothstep(0.02, 0.28, h) * (1.0 - saturate(halo * 2.2)) * (1.0 - density);
                // Twinkle reads more strongly lower in the sky (more atmosphere).
                stars *= (half)(starMask * _StarBrightness);

                half3 color = sky;
                color += _GalaxyColor.rgb * (half)(galaxy * _GalaxyIntensity * smoothstep(0.0, 0.25, h) * (1.0 - density));
                color += stars;

                // --- moon disc: limb darkening + procedural mare
                float discAA = max(fwidth(angle), 1e-5);
                float disc = 1.0 - smoothstep(moonRadius - discAA, moonRadius + discAA, angle);
                if (disc > 0.0)
                {
                    float3 helper = abs(moonDir.y) < 0.99 ? float3(0, 1, 0) : float3(1, 0, 0);
                    float3 moonRight = normalize(cross(helper, moonDir));
                    float3 moonUp = cross(moonDir, moonRight);
                    float2 local = float2(dot(dir, moonRight), dot(dir, moonUp)) / sin(moonRadius);
                    float rho2 = saturate(dot(local, local));
                    float mu = sqrt(1.0 - rho2);
                    float limb = lerp(0.62, 1.0, mu);
                    float mare = ValueNoise2(local * 2.6 + 3.7) * 0.65 + ValueNoise2(local * 6.1 + 11.2) * 0.35;
                    float mareShade = lerp(1.0, 0.72, smoothstep(0.45, 0.75, mare));
                    half3 moon = _MoonColor.rgb * (half)(limb * mareShade);
                    color = lerp(color, moon, (half)(disc * aboveHorizon * (1.0 - density * 0.85)));
                }

                color += _MoonGlowColor.rgb * (half)(halo * (1.0 - density * 0.5));

                // --- composite clouds over everything but a part of the halo
                color = lerp(color, cloudLit, (half)(density * 0.92));

                color *= (half)_Exposure;
                color = min(color, kMaxOutput);
                return half4(color, 1.0h);
            }
            ENDHLSL
        }
    }

    FallBack Off
}
