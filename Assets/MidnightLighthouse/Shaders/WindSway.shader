// MidnightLighthouse/WindSway
// Lit, alpha-clipped, two-sided foliage/cloth with world-space wind for URP 17.6 (Forward+).
// Vertex colour R = sway weight (0 anchored, 1 free), G = flutter weight (cloth edges, leaf tips).
//
// The wind displacement and the alpha clip live in the shared HLSLINCLUDE block and every pass
// (forward, shadow caster, depth only, depth normals) runs the same code, so shadows, the depth
// texture and SSAO normals line up with what is drawn.
// Lighting: wrapped Lambert + Blinn-Phong + a cheap back-light translucency term, with light-probe /
// APV ambient through the package's SAMPLE_GI path, main-light shadows, and Forward+ additional lights.
// Normal map: editor code must enable the _NORMALMAP keyword when it assigns _BumpMap.
Shader "MidnightLighthouse/WindSway"
{
    Properties
    {
        [Header(Surface)]
        [MainTexture] _BaseMap ("Base Map (RGBA, A = clip)", 2D) = "white" {}
        [MainColor] _BaseColor ("Base Color", Color) = (0.36, 0.42, 0.26, 1)
        _Cutoff ("Alpha Cutoff", Range(0, 1)) = 0.5
        _Smoothness ("Smoothness", Range(0, 1)) = 0.25
        [Toggle(_NORMALMAP)] _UseNormalMap ("Use Normal Map", Float) = 0
        [NoScaleOffset][Normal] _BumpMap ("Normal Map", 2D) = "bump" {}

        [Header(Translucency)]
        _TranslucencyColor ("Translucency Color", Color) = (0.62, 0.58, 0.28, 1)
        _TranslucencyStrength ("Translucency Strength", Range(0, 4)) = 0.8

        [Header(Wind)]
        _WindDirection ("Wind Direction (world xyz)", Vector) = (1, 0, 0.35, 0)
        _WindStrength ("Wind Strength", Range(0, 3)) = 1
        _SwayAmplitude ("Sway Amplitude (m at weight 1)", Range(0, 1)) = 0.12
        _SwayFrequency ("Sway Frequency (Hz)", Range(0, 4)) = 0.6
        _GustScale ("Gust Scale (1/m)", Range(0.005, 1)) = 0.07
        _GustStrength ("Gust Strength", Range(0, 1)) = 0.6
        _FlutterAmplitude ("Flutter Amplitude (m)", Range(0, 0.3)) = 0.03
        _FlutterFrequency ("Flutter Frequency (Hz)", Range(0, 12)) = 2.2
    }

    SubShader
    {
        Tags
        {
            "RenderPipeline" = "UniversalPipeline"
            "RenderType" = "TransparentCutout"
            "Queue" = "AlphaTest"
            "IgnoreProjector" = "True"
        }

        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

        TEXTURE2D(_BaseMap);
        SAMPLER(sampler_BaseMap);
        TEXTURE2D(_BumpMap);
        SAMPLER(sampler_BumpMap);

        CBUFFER_START(UnityPerMaterial)
            float4 _BaseMap_ST;
            half4 _BaseColor;
            half _Cutoff;
            half _Smoothness;
            half _UseNormalMap;
            half4 _TranslucencyColor;
            half _TranslucencyStrength;
            float4 _WindDirection;
            float _WindStrength;
            float _SwayAmplitude;
            float _SwayFrequency;
            float _GustScale;
            float _GustStrength;
            float _FlutterAmplitude;
            float _FlutterFrequency;
        CBUFFER_END

        float WindHash12(float2 p)
        {
            float3 p3 = frac(float3(p.xyx) * 0.1031);
            p3 += dot(p3, p3.yzx + 33.33);
            return frac((p3.x + p3.y) * p3.z);
        }

        float WindValueNoise(float2 p)
        {
            float2 i = floor(p);
            float2 f = frac(p);
            float2 u = f * f * (3.0 - 2.0 * f);
            return lerp(lerp(WindHash12(i), WindHash12(i + float2(1, 0)), u.x),
                        lerp(WindHash12(i + float2(0, 1)), WindHash12(i + float2(1, 1)), u.x), u.y);
        }

        // World-space wind. Phase depends on position along the wind so a flag shows a wave
        // travelling down the cloth and a field of grass shows gusts rolling through.
        float3 ApplyWind(float3 positionWS, float3 normalWS, half4 vertexColor)
        {
            float swayWeight = saturate(vertexColor.r);
            float flutterWeight = saturate(vertexColor.g);

            float windLen = length(_WindDirection.xyz);
            float3 windDir = windLen > 1e-4 ? _WindDirection.xyz / windLen : float3(1, 0, 0);
            float strength = max(_WindStrength, 0.0);
            float t = _Time.y;

            // Gusts: low-frequency noise advected with the wind.
            float gustTravel = 2.0 + 3.0 * strength; // m/s
            float2 gp = (positionWS.xz - windDir.xz * t * gustTravel) * _GustScale;
            float gust = WindValueNoise(gp) * 0.7 + WindValueNoise(gp * 2.13 + 5.2) * 0.3;
            gust = saturate(gust * 1.6 - 0.3);
            float gustFactor = lerp(1.0, gust * 2.0, saturate(_GustStrength)); // mean ~1, 0..2

            // Sway: steady lean plus oscillation, as a wave travelling along the wind.
            float waveSpeed = 3.0 + 2.0 * strength; // m/s
            float phase = TWO_PI * _SwayFrequency * (t - dot(positionWS, windDir) / waveSpeed);
            float osc = sin(phase) * 0.65 + sin(phase * 2.17 + 1.3) * 0.35;
            float swayAmount = _SwayAmplitude * strength * swayWeight;
            float3 offset = windDir * swayAmount * (0.55 * gustFactor + osc * (0.25 + 0.25 * gustFactor));

            // A little cross-wind wobble so tufts do not move on rails.
            float3 crossDir = cross(windDir, float3(0, 1, 0));
            float crossLen = length(crossDir);
            if (crossLen > 1e-3)
                offset += (crossDir / crossLen) * swayAmount * 0.2 * sin(phase * 1.37 + 2.1);

            // Keep tips from stretching: drop them slightly as they bend (assumes ~1 m lever).
            offset.y -= 0.5 * dot(offset.xz, offset.xz);

            // Flutter: small high-frequency motion along the normal, travelling along the wind.
            float flutterSpeed = 1.5 + strength;
            float fphase = TWO_PI * _FlutterFrequency * (t - dot(positionWS, windDir) / flutterSpeed);
            float flutter = sin(fphase) * 0.7 + sin(fphase * 2.3 + 0.7) * 0.3;
            offset += normalWS * (_FlutterAmplitude * flutterWeight * flutter * saturate(strength) * (0.5 + 0.5 * gustFactor));

            return positionWS + offset;
        }

        float3 WindPositionWS(float3 positionOS, float3 normalWS, half4 vertexColor)
        {
            return ApplyWind(TransformObjectToWorld(positionOS), normalWS, vertexColor);
        }

        half4 SampleBase(float2 uv)
        {
            return SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, uv) * _BaseColor;
        }

        void WindAlphaClip(half alpha)
        {
            clip(alpha - _Cutoff);
        }
        ENDHLSL

        // ------------------------------------------------------------------ Forward
        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode" = "UniversalForward" }

            Cull Off
            ZWrite On
            ZTest LEqual

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex WindForwardVertex
            #pragma fragment WindForwardFragment

            #pragma shader_feature_local _NORMALMAP

            // Universal pipeline keywords (copied from this package's Lit.shader; lightmap variants
            // omitted because these objects are dynamic and lit by probes).
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile _ _ADDITIONAL_LIGHTS_VERTEX _ADDITIONAL_LIGHTS
            #pragma multi_compile _ EVALUATE_SH_MIXED EVALUATE_SH_VERTEX
            #pragma multi_compile_fragment _ _ADDITIONAL_LIGHT_SHADOWS
            #pragma multi_compile_fragment _ _SHADOWS_SOFT _SHADOWS_SOFT_LOW _SHADOWS_SOFT_MEDIUM _SHADOWS_SOFT_HIGH
            #pragma multi_compile_fragment _ _SCREEN_SPACE_OCCLUSION
            #pragma multi_compile _ _CLUSTER_LIGHT_LOOP
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/RenderingLayers.hlsl"
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Fog.hlsl"
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/ProbeVolumeVariants.hlsl"
            #pragma multi_compile_instancing

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
                float4 tangentOS  : TANGENT;
                float2 texcoord   : TEXCOORD0;
                half4 color       : COLOR;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv         : TEXCOORD0;
                float3 positionWS : TEXCOORD1;
                half3 normalWS    : TEXCOORD2;
                #ifdef _NORMALMAP
                half4 tangentWS   : TEXCOORD3;
                #endif
                half4 fogAndVertexLight : TEXCOORD4; // x: unused fog (fragment fog), yzw: vertex lights
                #if defined(REQUIRES_VERTEX_SHADOW_COORD_INTERPOLATOR)
                float4 shadowCoord : TEXCOORD5;
                #endif
                half3 vertexSH    : TEXCOORD6;
                #ifdef USE_APV_PROBE_OCCLUSION
                float4 probeOcclusion : TEXCOORD7;
                #endif
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            Varyings WindForwardVertex(Attributes input)
            {
                Varyings output = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, output);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);

                VertexNormalInputs normalInput = GetVertexNormalInputs(input.normalOS, input.tangentOS);
                float3 positionWS = WindPositionWS(input.positionOS.xyz, normalInput.normalWS, input.color);

                output.positionWS = positionWS;
                output.positionCS = TransformWorldToHClip(positionWS);
                output.uv = TRANSFORM_TEX(input.texcoord, _BaseMap);
                output.normalWS = NormalizeNormalPerVertex(normalInput.normalWS);
                #ifdef _NORMALMAP
                real sign = input.tangentOS.w * GetOddNegativeScale();
                output.tangentWS = half4(normalInput.tangentWS, sign);
                #endif

                half3 vertexLight = 0;
                #ifdef _ADDITIONAL_LIGHTS_VERTEX
                vertexLight = VertexLighting(positionWS, normalInput.normalWS);
                #endif
                output.fogAndVertexLight = half4(0, vertexLight);

                OUTPUT_SH4(positionWS, output.normalWS.xyz, GetWorldSpaceNormalizeViewDir(positionWS), output.vertexSH, output.probeOcclusion);

                #if defined(REQUIRES_VERTEX_SHADOW_COORD_INTERPOLATOR)
                output.shadowCoord = TransformWorldToShadowCoord(positionWS);
                #endif
                return output;
            }

            half3 ShadeWindLight(Light light, half3 N, half3 V, half3 albedo, half specPower, half specStrength)
            {
                half3 L = light.direction;
                half shadow = light.shadowAttenuation;
                half3 lightColor = light.color * light.distanceAttenuation;

                // Wrapped Lambert: thin foliage never goes fully black on its shadowed side.
                half ndl = saturate((dot(N, L) + 0.25h) / 1.25h);
                half3 color = lightColor * shadow * ndl * albedo;

                half3 H = SafeNormalize(L + V);
                color += lightColor * shadow * (pow(saturate(dot(N, H)), specPower) * specStrength * saturate(dot(N, L) * 4.0h));

                // Translucency: light behind the card, seen through it. The card shadows itself in the
                // shadow map, so only part of the shadow term is applied.
                half3 transDir = L + N * 0.3h;
                half throughView = pow(saturate(dot(V, -transDir)), 4.0h);
                half backLit = saturate(-dot(N, L));
                half trans = throughView + backLit * 0.35h;
                color += lightColor * lerp(0.35h, 1.0h, shadow) * trans * _TranslucencyColor.rgb * _TranslucencyStrength;
                return color;
            }

            void WindForwardFragment(
                Varyings input
                , FRONT_FACE_TYPE facing : FRONT_FACE_SEMANTIC
                , out half4 outColor : SV_Target0
            #ifdef _WRITE_RENDERING_LAYERS
                , out uint outRenderingLayers : SV_Target1
            #endif
            )
            {
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);

                half4 baseSample = SampleBase(input.uv);
                WindAlphaClip(baseSample.a);
                half3 albedo = baseSample.rgb;

                half faceSign = IS_FRONT_VFACE(facing, 1.0h, -1.0h);
                half3 geomNormal = (half3)input.normalWS * faceSign;
                #ifdef _NORMALMAP
                half3 normalTS = UnpackNormal(SAMPLE_TEXTURE2D(_BumpMap, sampler_BumpMap, input.uv));
                float3 bitangent = input.tangentWS.w * cross(geomNormal, input.tangentWS.xyz);
                half3 N = TransformTangentToWorld(normalTS, half3x3(input.tangentWS.xyz, bitangent, geomNormal));
                #else
                half3 N = geomNormal;
                #endif
                N = NormalizeNormalPerPixel(N);

                InputData inputData = (InputData)0;
                inputData.positionWS = input.positionWS;
                inputData.positionCS = input.positionCS;
                inputData.normalWS = N;
                inputData.viewDirectionWS = GetWorldSpaceNormalizeViewDir(input.positionWS);
                #if defined(REQUIRES_VERTEX_SHADOW_COORD_INTERPOLATOR)
                inputData.shadowCoord = input.shadowCoord;
                #elif defined(MAIN_LIGHT_CALCULATE_SHADOWS)
                inputData.shadowCoord = TransformWorldToShadowCoord(input.positionWS);
                #else
                inputData.shadowCoord = float4(0, 0, 0, 0);
                #endif
                inputData.fogCoord = InitializeInputDataFog(float4(input.positionWS, 1.0), input.fogAndVertexLight.x);
                inputData.vertexLighting = input.fogAndVertexLight.yzw;
                inputData.normalizedScreenSpaceUV = GetNormalizedScreenSpaceUV(input.positionCS);
                inputData.shadowMask = half4(1, 1, 1, 1);

                #if !defined(LIGHTMAP_ON) && (defined(PROBE_VOLUMES_L1) || defined(PROBE_VOLUMES_L2))
                inputData.bakedGI = SAMPLE_GI(input.vertexSH,
                    GetAbsolutePositionWS(inputData.positionWS),
                    inputData.normalWS,
                    inputData.viewDirectionWS,
                    input.positionCS.xy,
                    input.probeOcclusion,
                    inputData.shadowMask);
                #else
                inputData.bakedGI = SAMPLE_GI(float2(0, 0), input.vertexSH, inputData.normalWS);
                #endif

                half4 shadowMask = CalculateShadowMask(inputData);
                AmbientOcclusionFactor aoFactor = CreateAmbientOcclusionFactor(inputData.normalizedScreenSpaceUV, 1.0h);
                Light mainLight = GetMainLight(inputData, shadowMask, aoFactor);
                MixRealtimeAndBakedGI(mainLight, inputData.normalWS, inputData.bakedGI, aoFactor);

                half3 V = inputData.viewDirectionWS;
                half specPower = exp2(10.0h * _Smoothness + 1.0h);
                half specStrength = 0.3h * _Smoothness;

                half3 color = inputData.bakedGI * albedo;
                color += ShadeWindLight(mainLight, N, V, albedo, specPower, specStrength);

                #if defined(_ADDITIONAL_LIGHTS)
                uint pixelLightCount = GetAdditionalLightsCount();

                #if USE_CLUSTER_LIGHT_LOOP
                [loop] for (uint dirIndex = 0; dirIndex < min(URP_FP_DIRECTIONAL_LIGHTS_COUNT, MAX_VISIBLE_LIGHTS); dirIndex++)
                {
                    uint lightIndex = dirIndex;
                    CLUSTER_LIGHT_LOOP_SUBTRACTIVE_LIGHT_CHECK
                    Light dirLight = GetAdditionalLight(lightIndex, inputData, shadowMask, aoFactor);
                    color += ShadeWindLight(dirLight, N, V, albedo, specPower, specStrength);
                }
                #endif

                LIGHT_LOOP_BEGIN(pixelLightCount)
                    Light light = GetAdditionalLight(lightIndex, inputData, shadowMask, aoFactor);
                    color += ShadeWindLight(light, N, V, albedo, specPower, specStrength);
                LIGHT_LOOP_END
                #endif

                #if defined(_ADDITIONAL_LIGHTS_VERTEX)
                color += inputData.vertexLighting * albedo;
                #endif

                color = MixFog(color, inputData.fogCoord);
                outColor = half4(color, 1.0h);

                #ifdef _WRITE_RENDERING_LAYERS
                outRenderingLayers = EncodeMeshRenderingLayer();
                #endif
            }
            ENDHLSL
        }

        // ------------------------------------------------------------------ ShadowCaster
        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode" = "ShadowCaster" }

            ZWrite On
            ZTest LEqual
            ColorMask 0
            Cull Off

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex WindShadowVertex
            #pragma fragment WindShadowFragment
            #pragma multi_compile_vertex _ _CASTING_PUNCTUAL_LIGHT_SHADOW
            #pragma multi_compile_instancing

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Shadows.hlsl"

            // Set by URP's ShadowUtils for the light currently being rendered.
            float3 _LightDirection;
            float3 _LightPosition;

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
                float2 texcoord   : TEXCOORD0;
                half4 color       : COLOR;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv         : TEXCOORD0;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            Varyings WindShadowVertex(Attributes input)
            {
                Varyings output = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, output);

                float3 normalWS = TransformObjectToWorldNormal(input.normalOS);
                float3 positionWS = WindPositionWS(input.positionOS.xyz, normalWS, input.color);
                #if _CASTING_PUNCTUAL_LIGHT_SHADOW
                float3 lightDirectionWS = normalize(_LightPosition - positionWS);
                #else
                float3 lightDirectionWS = _LightDirection;
                #endif
                float4 positionCS = TransformWorldToHClip(ApplyShadowBias(positionWS, normalWS, lightDirectionWS));
                output.positionCS = ApplyShadowClamping(positionCS);
                output.uv = TRANSFORM_TEX(input.texcoord, _BaseMap);
                return output;
            }

            half4 WindShadowFragment(Varyings input) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(input);
                WindAlphaClip(SampleBase(input.uv).a);
                return 0;
            }
            ENDHLSL
        }

        // ------------------------------------------------------------------ DepthOnly
        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode" = "DepthOnly" }

            ZWrite On
            ColorMask R
            Cull Off

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex WindDepthVertex
            #pragma fragment WindDepthFragment
            #pragma multi_compile_instancing

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
                float2 texcoord   : TEXCOORD0;
                half4 color       : COLOR;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv         : TEXCOORD0;
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            Varyings WindDepthVertex(Attributes input)
            {
                Varyings output = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, output);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);

                float3 normalWS = TransformObjectToWorldNormal(input.normalOS);
                float3 positionWS = WindPositionWS(input.positionOS.xyz, normalWS, input.color);
                output.positionCS = TransformWorldToHClip(positionWS);
                output.uv = TRANSFORM_TEX(input.texcoord, _BaseMap);
                return output;
            }

            half WindDepthFragment(Varyings input) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
                WindAlphaClip(SampleBase(input.uv).a);
                return input.positionCS.z;
            }
            ENDHLSL
        }

        // ------------------------------------------------------------------ DepthNormals
        Pass
        {
            Name "DepthNormals"
            Tags { "LightMode" = "DepthNormals" }

            ZWrite On
            Cull Off

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex WindDepthNormalsVertex
            #pragma fragment WindDepthNormalsFragment
            #pragma shader_feature_local _NORMALMAP
            #pragma multi_compile_fragment _ _GBUFFER_NORMALS_OCT
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/RenderingLayers.hlsl"
            #pragma multi_compile_instancing

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
                float4 tangentOS  : TANGENT;
                float2 texcoord   : TEXCOORD0;
                half4 color       : COLOR;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv         : TEXCOORD0;
                half3 normalWS    : TEXCOORD1;
                #ifdef _NORMALMAP
                half4 tangentWS   : TEXCOORD2;
                #endif
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            Varyings WindDepthNormalsVertex(Attributes input)
            {
                Varyings output = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, output);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);

                VertexNormalInputs normalInput = GetVertexNormalInputs(input.normalOS, input.tangentOS);
                float3 positionWS = WindPositionWS(input.positionOS.xyz, normalInput.normalWS, input.color);
                output.positionCS = TransformWorldToHClip(positionWS);
                output.uv = TRANSFORM_TEX(input.texcoord, _BaseMap);
                output.normalWS = NormalizeNormalPerVertex(normalInput.normalWS);
                #ifdef _NORMALMAP
                real sign = input.tangentOS.w * GetOddNegativeScale();
                output.tangentWS = half4(normalInput.tangentWS, sign);
                #endif
                return output;
            }

            void WindDepthNormalsFragment(
                Varyings input
                , FRONT_FACE_TYPE facing : FRONT_FACE_SEMANTIC
                , out half4 outNormalWS : SV_Target0
            #ifdef _WRITE_RENDERING_LAYERS
                , out uint outRenderingLayers : SV_Target1
            #endif
            )
            {
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);
                WindAlphaClip(SampleBase(input.uv).a);

                half faceSign = IS_FRONT_VFACE(facing, 1.0h, -1.0h);
                float3 geomNormal = (float3)input.normalWS * faceSign;
                #ifdef _NORMALMAP
                half3 normalTS = UnpackNormal(SAMPLE_TEXTURE2D(_BumpMap, sampler_BumpMap, input.uv));
                float3 bitangent = input.tangentWS.w * cross(geomNormal, (float3)input.tangentWS.xyz);
                float3 normalWS = TransformTangentToWorld(normalTS, half3x3(input.tangentWS.xyz, bitangent, geomNormal));
                #else
                float3 normalWS = geomNormal;
                #endif
                normalWS = NormalizeNormalPerPixel(normalWS);

                #if defined(_GBUFFER_NORMALS_OCT)
                float2 octNormalWS = PackNormalOctQuadEncode(normalWS);
                float2 remappedOctNormalWS = saturate(octNormalWS * 0.5 + 0.5);
                half3 packedNormalWS = PackFloat2To888(remappedOctNormalWS);
                outNormalWS = half4(packedNormalWS, 0.0);
                #else
                outNormalWS = half4(normalWS, 0.0);
                #endif

                #ifdef _WRITE_RENDERING_LAYERS
                outRenderingLayers = EncodeMeshRenderingLayer();
                #endif
            }
            ENDHLSL
        }
    }

    FallBack Off
}
