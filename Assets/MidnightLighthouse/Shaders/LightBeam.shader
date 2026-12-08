// MidnightLighthouse/LightBeam
// Fake volumetric beam for an open cone/frustum mesh (uv.y = 0 at the source, 1 at the far end;
// uv.x around the circumference; normals outward). Additive, two-sided.
//
// Because Cull Off draws both the near and far wall of the cone, the two walls add up where they
// overlap. Defaults are tuned for that doubling.
// Fog: the beam is additive, so fog attenuates it (fog colour is NOT added): MixFogColor(c, 0, f).
// With no fog keyword active that call returns the colour unchanged.
Shader "MidnightLighthouse/LightBeam"
{
    Properties
    {
        [HDR] _Color ("Color", Color) = (1.0, 0.82, 0.55, 1)
        _Intensity ("Intensity", Range(0, 8)) = 0.55
        _FresnelPower ("Edge Softness (Fresnel Power)", Range(0.1, 8)) = 1.6
        _LengthFadePower ("Length Fade Power", Range(0.1, 8)) = 1.4
        _SourceFade ("Source Fade-in (uv.y)", Range(0.001, 0.5)) = 0.04
        _AxisBoost ("Along-axis Boost", Range(0, 8)) = 2
        _NoiseScale ("Dust Noise Scale (1/m)", Float) = 0.45
        _NoiseSpeed ("Dust Noise Speed (m/s, xyz)", Vector) = (0.25, 0.06, 0.18, 0)
        _NoiseStrength ("Dust Noise Strength", Range(0, 1)) = 0.5
        _DepthFadeDistance ("Depth Fade Distance (m)", Float) = 1.5
        _CameraFadeDistance ("Camera Fade Distance (m)", Float) = 2.5
    }

    SubShader
    {
        Tags
        {
            "RenderPipeline" = "UniversalPipeline"
            "RenderType" = "Transparent"
            "Queue" = "Transparent+100"
            "IgnoreProjector" = "True"
        }

        Pass
        {
            Name "LightBeam"
            Tags { "LightMode" = "UniversalForward" }

            Blend One One
            ZWrite Off
            ZTest LEqual
            Cull Off

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex BeamVertex
            #pragma fragment BeamFragment
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Fog.hlsl"
            #pragma multi_compile_instancing

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DeclareDepthTexture.hlsl"

            CBUFFER_START(UnityPerMaterial)
                half4 _Color;
                float _Intensity;
                float _FresnelPower;
                float _LengthFadePower;
                float _SourceFade;
                float _AxisBoost;
                float _NoiseScale;
                float4 _NoiseSpeed;
                float _NoiseStrength;
                float _DepthFadeDistance;
                float _CameraFadeDistance;
            CBUFFER_END

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
                float2 uv         : TEXCOORD0;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float3 positionWS : TEXCOORD0;
                float3 normalWS   : TEXCOORD1;
                float2 uv         : TEXCOORD2;
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            static const float kMaxOutput = 8.0;

            float Hash13(float3 p)
            {
                p = frac(p * 0.1031);
                p += dot(p, p.zyx + 31.32);
                return frac((p.x + p.y) * p.z);
            }

            float ValueNoise3(float3 p)
            {
                float3 i = floor(p);
                float3 f = frac(p);
                float3 u = f * f * (3.0 - 2.0 * f);
                float x00 = lerp(Hash13(i),                    Hash13(i + float3(1, 0, 0)), u.x);
                float x10 = lerp(Hash13(i + float3(0, 1, 0)),  Hash13(i + float3(1, 1, 0)), u.x);
                float x01 = lerp(Hash13(i + float3(0, 0, 1)),  Hash13(i + float3(1, 0, 1)), u.x);
                float x11 = lerp(Hash13(i + float3(0, 1, 1)),  Hash13(i + float3(1, 1, 1)), u.x);
                return lerp(lerp(x00, x10, u.y), lerp(x01, x11, u.y), u.z);
            }

            Varyings BeamVertex(Attributes input)
            {
                Varyings output = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, output);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(output);

                VertexPositionInputs vpi = GetVertexPositionInputs(input.positionOS.xyz);
                output.positionCS = vpi.positionCS;
                output.positionWS = vpi.positionWS;
                output.normalWS = TransformObjectToWorldNormal(input.normalOS);
                output.uv = input.uv;
                return output;
            }

            half4 BeamFragment(Varyings input) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);

                float3 positionWS = input.positionWS;
                float3 toCamera = GetCameraPositionWS() - positionWS;
                float camDist = length(toCamera);
                float3 V = toCamera / max(camDist, 1e-4);
                float3 N = normalize(input.normalWS);

                // Silhouette edges (normal perpendicular to view) fade out; the middle of the cone,
                // where we look through the wall head-on, is brightest. abs() makes it work from
                // inside and outside the cone alike.
                float facing = saturate(abs(dot(N, V)));
                float edge = pow(facing, max(_FresnelPower, 0.01));

                // Along the beam: quick fade-in at the lamp, then falloff to the far end.
                float along = saturate(input.uv.y);
                float lengthFade = pow(1.0 - along, max(_LengthFadePower, 0.01));
                float sourceFade = smoothstep(0.0, max(_SourceFade, 1e-4), along);

                // Drifting dust/mist in world space (2 octaves).
                float3 np = positionWS * _NoiseScale - _Time.y * _NoiseSpeed.xyz * _NoiseScale;
                float n = ValueNoise3(np) * 0.65 + ValueNoise3(np * 2.3 + 17.0) * 0.35;
                float dust = lerp(1.0, 0.35 + 1.3 * n, saturate(_NoiseStrength));

                // Soft intersection with scene geometry.
                float2 screenUV = GetNormalizedScreenSpaceUV(input.positionCS);
                float sceneEye = LinearEyeDepth(SampleSceneDepth(screenUV), _ZBufferParams);
                float fragEye = -TransformWorldToView(positionWS).z;
                float depthFade = saturate((sceneEye - fragEye) / max(_DepthFadeDistance, 1e-3));

                // Fade as the camera reaches the surface so walking through the beam does not pop.
                float cameraFade = smoothstep(_ProjectionParams.y, _ProjectionParams.y + max(_CameraFadeDistance, 1e-3), camDist);

                // A sight line along the beam passes through more lit air than one across it.
                float3 axisWS = normalize(TransformObjectToWorldDir(float3(0, 0, 1)));
                float alongAxis = abs(dot(V, axisWS));
                float axisBoost = 1.0 + _AxisBoost * alongAxis * alongAxis * alongAxis;

                float strength = edge * lengthFade * sourceFade * dust * depthFade * cameraFade * axisBoost * _Intensity;
                half3 color = _Color.rgb * (half)strength;
                color = min(color, kMaxOutput);

                float fogFactor = InitializeInputDataFog(float4(positionWS, 1.0), 0);
                color = MixFogColor(color, half3(0, 0, 0), (half)fogFactor);

                return half4(color, 1.0h);
            }
            ENDHLSL
        }
    }

    FallBack Off
}

