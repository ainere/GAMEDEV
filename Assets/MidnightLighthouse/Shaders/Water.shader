// MidnightLighthouse/Water
// Night ocean surface for URP 17.6 (Forward+). Hand-written HLSL, no Shader Graph.
//
// Blend decision: the shader samples _CameraOpaqueTexture for refraction and composes the full
// water colour itself (refracted scene + absorption + reflection + specular + foam), so the colour
// it outputs is effectively opaque. It still uses Blend SrcAlpha OneMinusSrcAlpha so alpha can fade
// to 0 over the last few centimetres where the surface meets geometry; this gives a soft contact
// line without a hard depth-test seam. Alpha is 1 everywhere else.
//
// Requirements on the URP asset: Depth Texture and Opaque Texture enabled (both are).
// The opaque texture is captured after opaques + skybox, so other transparents are not refracted.
Shader "MidnightLighthouse/Water"
{
    Properties
    {
        [Header(Gerstner Waves)]
        _WaveA ("Wave A (xy dir, z steepness, w wavelength m)", Vector) = (1, 0.35, 0.16, 24)
        _WaveB ("Wave B (xy dir, z steepness, w wavelength m)", Vector) = (0.65, 0.9, 0.13, 13)
        _WaveC ("Wave C (xy dir, z steepness, w wavelength m)", Vector) = (-0.3, 1, 0.09, 6.5)
        _WaveFadeStart ("Wave Fade Start (m from origin)", Float) = 80
        _WaveFadeEnd ("Wave Fade End (m from origin)", Float) = 260

        [Header(Detail Normals)]
        [NoScaleOffset][Normal] _NormalMap ("Normal Map", 2D) = "bump" {}
        _NormalTilingA ("Normal Tiling A (1/m)", Float) = 0.11
        _NormalTilingB ("Normal Tiling B (1/m)", Float) = 0.29
        _NormalSpeedA ("Normal Speed A (m/s)", Vector) = (0.035, 0.02, 0, 0)
        _NormalSpeedB ("Normal Speed B (m/s)", Vector) = (-0.025, 0.04, 0, 0)
        _NormalStrength ("Normal Strength", Range(0, 2)) = 0.7
        _NormalFadeDistance ("Normal Fade Distance (m)", Float) = 140
        _RippleStrength ("Procedural Ripple Strength", Range(0, 1)) = 0.35

        [Header(Water Colour)]
        _ShallowColor ("Shallow Color", Color) = (0.10, 0.27, 0.30, 1)
        _DeepColor ("Deep Color", Color) = (0.015, 0.045, 0.085, 1)
        _DepthFadeDistance ("Depth Fade Distance (m)", Float) = 4
        _RefractionStrength ("Refraction Strength", Range(0, 0.2)) = 0.035

        [Header(Reflection)]
        _FresnelPower ("Fresnel Power", Range(1, 10)) = 5
        _ReflectionStrength ("Reflection Strength", Range(0, 2)) = 1
        _Smoothness ("Smoothness", Range(0, 1)) = 0.93

        [Header(Specular)]
        [HDR] _SpecularColor ("Specular Color", Color) = (1, 1, 1, 1)
        _SpecularPower ("Specular Power (Blinn-Phong exponent)", Range(16, 2048)) = 420
        _SpecularIntensity ("Specular Intensity", Range(0, 8)) = 2

        [Header(Foam)]
        _FoamColor ("Foam Color", Color) = (0.62, 0.68, 0.72, 1)
        _FoamDistance ("Foam Distance (m of depth)", Float) = 0.55
        _FoamNoiseScale ("Foam Noise Scale", Float) = 2.2
        _FoamSpeed ("Foam Speed", Float) = 0.35
    }

    SubShader
    {
        Tags
        {
            "RenderPipeline" = "UniversalPipeline"
            "RenderType" = "Transparent"
            "Queue" = "Transparent"
            "IgnoreProjector" = "True"
        }

        Pass
        {
            Name "WaterForward"
            Tags { "LightMode" = "UniversalForward" }

            Blend SrcAlpha OneMinusSrcAlpha
            ZWrite Off
            ZTest LEqual
            Cull Back

            HLSLPROGRAM
            #pragma target 4.5
            #pragma vertex WaterVertex
            #pragma fragment WaterFragment

            // Universal pipeline keywords (copied from this package's Lit.shader; trimmed to what water uses).
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile _ _ADDITIONAL_LIGHTS_VERTEX _ADDITIONAL_LIGHTS
            #pragma multi_compile_fragment _ _ADDITIONAL_LIGHT_SHADOWS
            #pragma multi_compile_fragment _ _REFLECTION_PROBE_BLENDING
            #pragma multi_compile_fragment _ _REFLECTION_PROBE_BOX_PROJECTION
            #pragma multi_compile_fragment _ _REFLECTION_PROBE_ATLAS
            #pragma multi_compile_fragment _ REFLECTION_PROBE_ROTATION
            #pragma multi_compile_fragment _ _SHADOWS_SOFT _SHADOWS_SOFT_LOW _SHADOWS_SOFT_MEDIUM _SHADOWS_SOFT_HIGH
            #pragma multi_compile _ _CLUSTER_LIGHT_LOOP
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Fog.hlsl"
            #pragma multi_compile_instancing

            // Water is transparent: keeps the library away from screen-space shadows/SSAO/decals,
            // which are built from opaque depth and would be wrong on the water surface.
            #define _SURFACE_TYPE_TRANSPARENT 1
            // No SSR on the water; probes + sky give the reflection.
            #define _SCREENSPACEREFLECTIONS_OFF 1

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareOpaqueTexture.hlsl"

            TEXTURE2D(_NormalMap);
            SAMPLER(sampler_NormalMap);

            CBUFFER_START(UnityPerMaterial)
                float4 _WaveA;
                float4 _WaveB;
                float4 _WaveC;
                float _WaveFadeStart;
                float _WaveFadeEnd;
                float _NormalTilingA;
                float _NormalTilingB;
                float4 _NormalSpeedA;
                float4 _NormalSpeedB;
                float _NormalStrength;
                float _NormalFadeDistance;
                float _RippleStrength;
                half4 _ShallowColor;
                half4 _DeepColor;
                float _DepthFadeDistance;
                float _RefractionStrength;
                float _FresnelPower;
                float _ReflectionStrength;
                float _Smoothness;
                half4 _SpecularColor;
                float _SpecularPower;
                float _SpecularIntensity;
                half4 _FoamColor;
                float _FoamDistance;
                float _FoamNoiseScale;
                float _FoamSpeed;
            CBUFFER_END

            struct Attributes
            {
                float4 positionOS : POSITION;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionWS : TEXCOORD0;   // displaced
                float2 restXZ     : TEXCOORD1;   // undisplaced world xz, used to re-evaluate waves per pixel
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            static const float kGravity = 9.81;
            static const float kMaxOutput = 8.0;

            // ---------------------------------------------------------------- waves

            float WaveFade(float2 restXZ)
            {
                float d = length(restXZ);
                float range = max(_WaveFadeEnd - _WaveFadeStart, 0.001);
                return 1.0 - saturate((d - _WaveFadeStart) / range);
            }

            // Band-limit factor: 1 while the wave's phase changes by under ~1 rad per pixel, 0 past ~2 rad
            // (Nyquist). 'dx'/'dy' are the per-pixel steps of world xz; the vertex stage passes 0 (factor 1).
            float BandLimit(float k, float2 d, float2 dx, float2 dy)
            {
                float phasePerPixel = k * max(abs(dot(d, dx)), abs(dot(d, dy)));
                return saturate(2.0 - phasePerPixel);
            }

            // One Gerstner wave. 'fade' scales steepness, which scales both the displacement
            // (amplitude = steepness / k) and the partial derivatives, so the normal flattens with it.
            void GerstnerWave(float4 wave, float2 p, float fade, float2 dx, float2 dy, inout float3 offset, inout float3 tangent, inout float3 binormal)
            {
                float dirLen = length(wave.xy);
                if (dirLen < 1e-4)
                    return;
                float2 d = wave.xy / dirLen;
                float k = TWO_PI / max(wave.w, 0.05);
                float steepness = saturate(wave.z) * fade * BandLimit(k, d, dx, dy);
                float c = sqrt(kGravity / k);
                float f = k * (dot(d, p) - c * _Time.y);
                float a = steepness / k;
                float s, co;
                sincos(f, s, co);

                offset += float3(d.x * a * co, a * s, d.y * a * co);
                tangent += float3(-d.x * d.x * steepness * s, d.x * steepness * co, -d.x * d.y * steepness * s);
                binormal += float3(-d.x * d.y * steepness * s, d.y * steepness * co, -d.y * d.y * steepness * s);
            }

            void EvaluateWaves(float2 restXZ, float2 dx, float2 dy, out float3 offset, out float3 normalWS)
            {
                float fade = WaveFade(restXZ);
                offset = 0;
                float3 tangent = float3(1, 0, 0);
                float3 binormal = float3(0, 0, 1);
                GerstnerWave(_WaveA, restXZ, fade, dx, dy, offset, tangent, binormal);
                GerstnerWave(_WaveB, restXZ, fade, dx, dy, offset, tangent, binormal);
                GerstnerWave(_WaveC, restXZ, fade, dx, dy, offset, tangent, binormal);
                // cross(binormal, tangent) points up (+Y) for the flat case.
                normalWS = normalize(cross(binormal, tangent));
            }

            // ---------------------------------------------------------------- noise

            float Hash21(float2 p)
            {
                p = frac(p * float2(123.34, 456.21));
                p += dot(p, p + 45.32);
                return frac(p.x * p.y);
            }

            float ValueNoise(float2 p)
            {
                float2 i = floor(p);
                float2 f = frac(p);
                float2 u = f * f * (3.0 - 2.0 * f);
                float a = Hash21(i);
                float b = Hash21(i + float2(1, 0));
                float c = Hash21(i + float2(0, 1));
                float d = Hash21(i + float2(1, 1));
                return lerp(lerp(a, b, u.x), lerp(c, d, u.x), u.y);
            }

            // Value noise with its analytic gradient: xy = d(noise)/dp, z = noise.
            float3 ValueNoiseGradient(float2 p)
            {
                float2 i = floor(p);
                float2 f = frac(p);
                float2 u = f * f * (3.0 - 2.0 * f);
                float2 du = 6.0 * f * (1.0 - f);
                float a = Hash21(i);
                float b = Hash21(i + float2(1, 0));
                float c = Hash21(i + float2(0, 1));
                float d = Hash21(i + float2(1, 1));
                float k1 = b - a, k2 = c - a, k4 = a - b - c + d;
                float2 gradient = du * float2(k1 + k4 * u.y, k2 + k4 * u.x);
                return float3(gradient, a + k1 * u.x + k2 * u.y + k4 * u.x * u.y);
            }

            // One layer of drifting ripples. The noise domain is rotated (cs = cos, sin) and squeezed along
            // one axis so the features read as short crests; the layer fades out once it is below a pixel.
            float2 RippleLayer(float2 p, float t, float frequency, float2 cs, float2 drift, float amplitude, float footprint)
            {
                float weight = saturate(1.0 - footprint * frequency * 1.6);
                float2 q = float2(cs.x * p.x - cs.y * p.y, cs.y * p.x + cs.x * p.y);
                float2 g = ValueNoiseGradient(q * float2(frequency * 0.55, frequency) + drift * t).xy * float2(0.55, 1.0);
                return float2(cs.x * g.x + cs.y * g.y, -cs.y * g.x + cs.x * g.y) * (amplitude * weight);
            }

            // Slope of the small wind ripples (world xz). Five noise layers at unrelated angles and speeds:
            // plain sines repeat as a visible lattice in the moon glitter, layered noise does not.
            float2 ProceduralRippleSlope(float2 p, float t, float2 dx, float2 dy)
            {
                float footprint = max(length(dx), length(dy));
                float2 slope = 0;
                slope += RippleLayer(p, t, 0.55, float2(0.906, 0.423), float2(0.21, -0.13), 0.22, footprint);
                slope += RippleLayer(p, t, 1.30, float2(0.616, -0.788), float2(-0.34, 0.27), 0.38, footprint);
                slope += RippleLayer(p, t, 2.90, float2(-0.174, 0.985), float2(0.52, 0.61), 0.60, footprint);
                slope += RippleLayer(p, t, 6.30, float2(0.799, 0.602), float2(-0.93, 0.48), 0.85, footprint);
                slope += RippleLayer(p, t, 13.0, float2(-0.899, -0.438), float2(1.40, -1.10), 0.90, footprint);
                return slope * 0.1;
            }

            // ---------------------------------------------------------------- vertex

            Varyings WaterVertex(Attributes input)
            {
                Varyings output = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, output);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);

                float3 restWS = TransformObjectToWorld(input.positionOS.xyz);
                float3 offset, waveNormal;
                EvaluateWaves(restWS.xz, float2(0, 0), float2(0, 0), offset, waveNormal);
                float3 positionWS = restWS + offset;

                output.positionWS = positionWS;
                output.restXZ = restWS.xz;
                output.positionCS = TransformWorldToHClip(positionWS);
                return output;
            }

            // ---------------------------------------------------------------- fragment helpers

            half BlinnPhongNormalized(float3 n, float3 l, float3 v, float power)
            {
                float3 h = SafeNormalize(l + v);
                float nh = saturate(dot(n, h));
                return (half)(pow(nh, power) * (power + 8.0) / (8.0 * PI));
            }

            half SchlickFresnel(half f0, half cosTheta, half power)
            {
                return f0 + (1.0h - f0) * pow(1.0h - saturate(cosTheta), power);
            }

            half4 WaterFragment(Varyings input) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);

                float3 positionWS = input.positionWS;
                float3 cameraPos = GetCameraPositionWS();
                float3 toCamera = cameraPos - positionWS;
                float viewDist = length(toCamera);
                float3 V = toCamera / max(viewDist, 1e-4);
                float t = _Time.y;

                // --- normal: per-pixel Gerstner + two scrolling detail taps + procedural ripple
                // Pixel footprint in world xz (taken before any branch), used to band-limit waves/ripples.
                float2 footprintX = ddx(input.restXZ);
                float2 footprintY = ddy(input.restXZ);
                float3 dummyOffset, N;
                EvaluateWaves(input.restXZ, footprintX, footprintY, dummyOffset, N);

                float detailFade = saturate(1.0 - viewDist / max(_NormalFadeDistance, 0.01));
                detailFade *= detailFade * (3.0 - 2.0 * detailFade);

                float2 uvA = positionWS.xz * _NormalTilingA + t * _NormalSpeedA.xy * _NormalTilingA;
                float2 uvB = positionWS.xz * _NormalTilingB + t * _NormalSpeedB.xy * _NormalTilingB;
                half3 nA = UnpackNormal(SAMPLE_TEXTURE2D(_NormalMap, sampler_NormalMap, uvA));
                half3 nB = UnpackNormal(SAMPLE_TEXTURE2D(_NormalMap, sampler_NormalMap, uvB));
                float2 detailSlope = (nA.xy + nB.xy) * _NormalStrength;
                detailSlope += ProceduralRippleSlope(positionWS.xz, t, footprintX, footprintY) * (_RippleStrength * 2.0);
                detailSlope *= detailFade;
                // Tangent-space x -> world +X, y -> world +Z, added on top of the wave normal.
                N = normalize(N + float3(detailSlope.x, 0, detailSlope.y));

                float NdotV = saturate(dot(N, V));

                // --- screen / depth
                float2 screenUV = GetNormalizedScreenSpaceUV(input.positionCS);
                float surfaceEye = -TransformWorldToView(positionWS).z;

                // Refraction offset shrinks with distance so far water does not smear the horizon.
                float2 refrOffset = detailSlope * _RefractionStrength / (1.0 + surfaceEye * 0.05);
                float2 refrUV = screenUV + refrOffset;
                float sceneEyeRefr = LinearEyeDepth(SampleSceneDepth(refrUV), _ZBufferParams);
                // Reject offset samples that land on geometry in front of the water.
                if (sceneEyeRefr < surfaceEye)
                    refrUV = screenUV;
                float sceneEye = LinearEyeDepth(SampleSceneDepth(refrUV), _ZBufferParams);
                float sceneEyeDirect = LinearEyeDepth(SampleSceneDepth(screenUV), _ZBufferParams);

                // Reconstruct the scene point behind the water along the view ray (refracted sample).
                float3 rayDir = -V;
                float3 scenePosWS = cameraPos + rayDir * viewDist * (sceneEye / max(surfaceEye, 1e-4));
                float pathLength = max(distance(scenePosWS, positionWS), 0.0);
                float verticalDepth = max(positionWS.y - scenePosWS.y, 0.0);
                // Foam / soft edge use the un-refracted depth so they hug the real contact line.
                float3 scenePosDirect = cameraPos + rayDir * viewDist * (sceneEyeDirect / max(surfaceEye, 1e-4));
                float contactDepth = max(positionWS.y - scenePosDirect.y, 0.0);
                float contactEye = max(sceneEyeDirect - surfaceEye, 0.0);

                // --- lighting setup (InputData named 'inputData' is required by LIGHT_LOOP_BEGIN)
                InputData inputData = (InputData)0;
                inputData.positionWS = positionWS;
                inputData.normalWS = N;
                inputData.viewDirectionWS = V;
                inputData.normalizedScreenSpaceUV = screenUV;
                inputData.shadowCoord = TransformWorldToShadowCoord(positionWS);
                inputData.fogCoord = InitializeInputDataFog(float4(positionWS, 1.0), 0);
                half4 shadowMask = half4(1, 1, 1, 1);

                half3 ambient = SampleSH(half3(0, 1, 0));

                Light mainLight = GetMainLight(inputData.shadowCoord, positionWS, shadowMask);
                half mainShadow = mainLight.shadowAttenuation * mainLight.distanceAttenuation;
                half3 mainColor = mainLight.color;
                float3 L = mainLight.direction;

                // Specular broadens with distance: far ripples are sub-pixel, so a lower exponent
                // stands in for their spread of normals and keeps the moon path long and unbroken
                // towards the horizon, while up close the detail normals break it into glints.
                float specPower = lerp(_SpecularPower * 0.12, _SpecularPower, detailFade);
                half specFresnelMain = SchlickFresnel(0.02h, (half)saturate(dot(V, SafeNormalize(L + V))), 5.0h);
                half3 specular = mainColor * mainShadow * BlinnPhongNormalized(N, L, V, specPower)
                                 * specFresnelMain * saturate(dot(N, L) * 4.0);

                half3 diffuseLight = ambient + mainColor * mainShadow * saturate(dot(N, L) * 0.5 + 0.5) * 0.35;

                #if defined(_ADDITIONAL_LIGHTS)
                uint pixelLightCount = GetAdditionalLightsCount();

                #if USE_CLUSTER_LIGHT_LOOP
                [loop] for (uint dirIndex = 0; dirIndex < min(URP_FP_DIRECTIONAL_LIGHTS_COUNT, MAX_VISIBLE_LIGHTS); dirIndex++)
                {
                    uint lightIndex = dirIndex;
                    CLUSTER_LIGHT_LOOP_SUBTRACTIVE_LIGHT_CHECK
                    Light dl = GetAdditionalLight(lightIndex, positionWS, shadowMask);
                    half3 dc = dl.color * (dl.distanceAttenuation * dl.shadowAttenuation);
                    half dfr = SchlickFresnel(0.02h, (half)saturate(dot(V, SafeNormalize(dl.direction + V))), 5.0h);
                    specular += dc * BlinnPhongNormalized(N, dl.direction, V, specPower) * dfr;
                    diffuseLight += dc * saturate(dot(N, dl.direction) * 0.5 + 0.5) * 0.35;
                }
                #endif

                // Lanterns: lower exponent so the warm reflections stretch into streaks across the ripples.
                float lanternPower = max(specPower * 0.35, 24.0);
                LIGHT_LOOP_BEGIN(pixelLightCount)
                    Light light = GetAdditionalLight(lightIndex, positionWS, shadowMask);
                    half3 lc = light.color * (light.distanceAttenuation * light.shadowAttenuation);
                    half lfr = SchlickFresnel(0.02h, (half)saturate(dot(V, SafeNormalize(light.direction + V))), 5.0h);
                    specular += lc * BlinnPhongNormalized(N, light.direction, V, lanternPower) * lfr * 1.5;
                    diffuseLight += lc * saturate(dot(N, light.direction) * 0.5 + 0.5) * 0.35;
                LIGHT_LOOP_END
                #endif

                specular *= _SpecularColor.rgb * _SpecularIntensity;

                // --- body colour: refracted scene absorbed towards a lit water tint
                float transmittance = exp(-pathLength / max(_DepthFadeDistance, 0.01));
                half3 waterTint = lerp(_DeepColor.rgb, _ShallowColor.rgb, (half)transmittance);
                half3 inScatter = waterTint * diffuseLight;
                half3 sceneColor = SampleSceneColor(refrUV);
                half3 underwater = lerp(inScatter, sceneColor * lerp(waterTint * 3.0h, 1.0h, (half)transmittance), (half)transmittance);

                // --- reflection
                float3 R = reflect(-V, N);
                R.y = abs(R.y); // ripples near grazing can send R below the horizon; mirror it back up
                half perceptualRoughness = 1.0h - (half)_Smoothness;
                half3 envReflection = GlossyEnvironmentReflection((half3)R, positionWS, perceptualRoughness, 1.0h, screenUV)
                                      * _ReflectionStrength;
                half fresnel = SchlickFresnel(0.02h, (half)NdotV, (half)_FresnelPower);

                half3 color = lerp(underwater, envReflection, fresnel) + specular;

                // --- shore / contact foam (lit, not emissive)
                float foamBand = 1.0 - saturate(contactDepth / max(_FoamDistance, 0.01));
                if (foamBand > 0.0)
                {
                    float2 fp = positionWS.xz * _FoamNoiseScale;
                    float2 drift = float2(0.7, 0.4) * t * _FoamSpeed;
                    float n = ValueNoise(fp + drift) * 0.65 + ValueNoise(fp * 2.7 - drift * 1.6) * 0.35;
                    // Bands that travel away from the contact line, broken up by the noise.
                    float lap = 0.5 + 0.5 * sin(contactDepth / max(_FoamDistance, 0.01) * 9.0 - t * _FoamSpeed * 6.0 + n * 5.0);
                    float foam = foamBand * foamBand * 1.25 + lap * foamBand * 0.55 - n * 0.85;
                    foam = smoothstep(0.12, 0.55, foam) * _FoamColor.a;
                    half3 foamLit = _FoamColor.rgb * (diffuseLight + mainColor * mainShadow * saturate(dot(N, L)) * 0.5);
                    color = lerp(color, foamLit, (half)foam);
                }

                color = min(color, kMaxOutput);
                color = MixFog(color, inputData.fogCoord);

                // Soft contact edge over the last ~8 cm of eye depth.
                half alpha = (half)saturate(contactEye / 0.08);
                return half4(color, alpha);
            }
            ENDHLSL
        }
    }

    FallBack Off
}
