// MToon-style toon shader for URP (Unity 6 / URP 17).
// Written from scratch (no UniVRM dependency). Implements the core MToon look:
//  - Lit / Shade two-tone shading with Shading Shift & Toony controls
//  - Shadow receive, GI equalization, additional lights (Forward / Forward+)
//  - Parametric rim light, MatCap, emission, normal map
//  - Inverted-hull outline, alpha cutout, cull mode
Shader "Custom/MToon (URP)"
{
    Properties
    {
        [Header(Color)]
        [MainTexture] _BaseMap ("Lit Texture", 2D) = "white" {}
        [MainColor] _BaseColor ("Lit Color", Color) = (1, 1, 1, 1)
        _ShadeTex ("Shade Texture (empty = use Lit Texture)", 2D) = "white" {}
        _ShadeColor ("Shade Color", Color) = (0.82, 0.76, 0.82, 1)
        [Toggle(_SHADETEX_ON)] _UseShadeTex ("Use Shade Texture", Float) = 0

        [Header(Shading)]
        _ShadingShift ("Shading Shift", Range(-1, 1)) = 0
        _ShadingToony ("Shading Toony", Range(0, 1)) = 0.9
        _ShadowReceive ("Shadow Receive", Range(0, 1)) = 1
        _GIEqualization ("GI Equalization", Range(0, 1)) = 0.9
        _GIIntensity ("GI Intensity", Range(0, 2)) = 1
        _AdditionalLightIntensity ("Additional Light Intensity", Range(0, 1)) = 0.5

        [Header(Normal)]
        [Toggle(_NORMALMAP)] _UseNormalMap ("Use Normal Map", Float) = 0
        [Normal] _BumpMap ("Normal Map", 2D) = "bump" {}
        _BumpScale ("Normal Scale", Float) = 1

        [Header(Emission)]
        _EmissionMap ("Emission Map", 2D) = "white" {}
        [HDR] _EmissionColor ("Emission Color", Color) = (0, 0, 0, 1)

        [Header(Rim)]
        [HDR] _RimColor ("Rim Color", Color) = (0, 0, 0, 1)
        _RimFresnelPower ("Rim Fresnel Power", Range(0, 100)) = 5
        _RimLift ("Rim Lift", Range(0, 1)) = 0
        _RimLightingMix ("Rim Lighting Mix", Range(0, 1)) = 1

        [Header(MatCap)]
        [Toggle(_MATCAP_ON)] _UseMatCap ("Use MatCap", Float) = 0
        _MatCapTex ("MatCap Texture (additive)", 2D) = "black" {}
        [HDR] _MatCapColor ("MatCap Color", Color) = (1, 1, 1, 1)

        [Header(Outline)]
        _OutlineWidth ("Outline Width (cm, world)", Range(0, 2)) = 0.15
        _OutlineColor ("Outline Color", Color) = (0.15, 0.1, 0.12, 1)
        _OutlineLightingMix ("Outline Lighting Mix", Range(0, 1)) = 1
        _OutlineZOffset ("Outline Z Offset (cm, view)", Range(0, 5)) = 1

        [Header(Rendering)]
        [Toggle(_ALPHATEST_ON)] _AlphaClip ("Alpha Cutout", Float) = 0
        _Cutoff ("Alpha Cutoff", Range(0, 1)) = 0.5
        [Enum(UnityEngine.Rendering.CullMode)] _Cull ("Cull", Float) = 2
    }

    SubShader
    {
        Tags
        {
            "RenderType" = "Opaque"
            "RenderPipeline" = "UniversalPipeline"
            "Queue" = "Geometry"
            "UniversalMaterialType" = "Unlit"
        }
        LOD 300

        HLSLINCLUDE
        #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"

        // Identical CBUFFER across all passes keeps the SRP Batcher happy.
        CBUFFER_START(UnityPerMaterial)
            float4 _BaseMap_ST;
            half4 _BaseColor;
            half4 _ShadeColor;
            half _ShadingShift;
            half _ShadingToony;
            half _ShadowReceive;
            half _GIEqualization;
            half _GIIntensity;
            half _AdditionalLightIntensity;
            half _BumpScale;
            half4 _EmissionColor;
            half4 _RimColor;
            half _RimFresnelPower;
            half _RimLift;
            half _RimLightingMix;
            half4 _MatCapColor;
            half _OutlineWidth;
            half4 _OutlineColor;
            half _OutlineLightingMix;
            half _OutlineZOffset;
            half _Cutoff;
        CBUFFER_END

        TEXTURE2D(_BaseMap);     SAMPLER(sampler_BaseMap);
        TEXTURE2D(_ShadeTex);
        TEXTURE2D(_BumpMap);
        TEXTURE2D(_EmissionMap);
        TEXTURE2D(_MatCapTex);   SAMPLER(sampler_MatCapTex);

        half4 SampleBase(float2 uv)
        {
            return SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, uv) * _BaseColor;
        }

        void ApplyAlphaClip(half alpha)
        {
        #if defined(_ALPHATEST_ON)
            clip(alpha - _Cutoff);
        #endif
        }
        ENDHLSL

        // ------------------------------------------------------------------
        // Forward lit (toon)
        // ------------------------------------------------------------------
        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode" = "UniversalForward" }

            Cull [_Cull]
            ZWrite On

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag

            #pragma shader_feature_local _NORMALMAP
            #pragma shader_feature_local_fragment _ALPHATEST_ON
            #pragma shader_feature_local_fragment _SHADETEX_ON
            #pragma shader_feature_local_fragment _MATCAP_ON

            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile _ _ADDITIONAL_LIGHTS_VERTEX _ADDITIONAL_LIGHTS
            #pragma multi_compile _ _CLUSTER_LIGHT_LOOP
            #pragma multi_compile _ _LIGHT_LAYERS
            #pragma multi_compile_fragment _ _ADDITIONAL_LIGHT_SHADOWS
            #pragma multi_compile_fragment _ _SHADOWS_SOFT _SHADOWS_SOFT_LOW _SHADOWS_SOFT_MEDIUM _SHADOWS_SOFT_HIGH
            #pragma multi_compile_fragment _ _LIGHT_COOKIES
            #pragma multi_compile_fog
            #pragma multi_compile_instancing
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DOTS.hlsl"

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
                float4 tangentOS  : TANGENT;
                float2 uv         : TEXCOORD0;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv         : TEXCOORD0;
                float3 positionWS : TEXCOORD1;
                half3  normalWS   : TEXCOORD2;
            #if defined(_NORMALMAP)
                half4  tangentWS  : TEXCOORD3;
            #endif
                half   fogFactor  : TEXCOORD4;
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            Varyings Vert(Attributes input)
            {
                Varyings o = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, o);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);

                VertexPositionInputs pos = GetVertexPositionInputs(input.positionOS.xyz);
                VertexNormalInputs nrm = GetVertexNormalInputs(input.normalOS, input.tangentOS);

                o.positionCS = pos.positionCS;
                o.positionWS = pos.positionWS;
                o.normalWS = nrm.normalWS;
            #if defined(_NORMALMAP)
                real sign = input.tangentOS.w * GetOddNegativeScale();
                o.tangentWS = half4(nrm.tangentWS, sign);
            #endif
                o.uv = TRANSFORM_TEX(input.uv, _BaseMap);
                o.fogFactor = ComputeFogFactor(pos.positionCS.z);
                return o;
            }

            // MToon-style two-tone ramp: 0 = shade, 1 = lit
            half ToonRamp(half NdotL)
            {
                half lo = -1.0h + _ShadingToony;
                half hi =  1.0h - _ShadingToony;
                return saturate((NdotL + _ShadingShift - lo) / max(hi - lo, 1e-4h));
            }

            half3 ToonLight(Light light, half3 N, half3 litCol, half3 shadeCol, bool isMain)
            {
                half shadow = lerp(1.0h, light.shadowAttenuation, _ShadowReceive);
                half ramp = ToonRamp(dot(N, light.direction)) * shadow;
                half3 col = lerp(shadeCol, litCol, ramp) * light.color;
                return isMain ? col : col * light.distanceAttenuation;
            }

            half4 Frag(Varyings input, bool isFrontFace : SV_IsFrontFace) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);

                half4 baseSample = SampleBase(input.uv);
                ApplyAlphaClip(baseSample.a);

                half3 litCol = baseSample.rgb;
            #if defined(_SHADETEX_ON)
                half3 shadeCol = SAMPLE_TEXTURE2D(_ShadeTex, sampler_BaseMap, input.uv).rgb * _ShadeColor.rgb;
            #else
                half3 shadeCol = baseSample.rgb * _ShadeColor.rgb;
            #endif

                // Normal
                half3 N = normalize(input.normalWS);
            #if defined(_NORMALMAP)
                half3 nTS = UnpackNormalScale(SAMPLE_TEXTURE2D(_BumpMap, sampler_BaseMap, input.uv), _BumpScale);
                half3 T = normalize(input.tangentWS.xyz);
                half3 B = input.tangentWS.w * cross(input.normalWS, input.tangentWS.xyz);
                N = normalize(TransformTangentToWorld(nTS, half3x3(T, B, input.normalWS)));
            #endif
                N = isFrontFace ? N : -N;
                half3 V = GetWorldSpaceNormalizeViewDir(input.positionWS);

                // InputData is required by URP's light loop macros (Forward+)
                InputData inputData = (InputData)0;
                inputData.positionWS = input.positionWS;
                inputData.normalWS = N;
                inputData.viewDirectionWS = V;
                inputData.normalizedScreenSpaceUV = GetNormalizedScreenSpaceUV(input.positionCS);

                half4 shadowMask = half4(1, 1, 1, 1);
                float4 shadowCoord = TransformWorldToShadowCoord(input.positionWS);
                Light mainLight = GetMainLight(shadowCoord, input.positionWS, shadowMask);

            #if defined(_LIGHT_LAYERS)
                uint meshRenderingLayers = GetMeshRenderingLayer();
            #endif

                // Main light
                half3 direct = 0;
            #if defined(_LIGHT_LAYERS)
                if (IsMatchingLightLayer(mainLight.layerMask, meshRenderingLayers))
            #endif
                    direct = ToonLight(mainLight, N, litCol, shadeCol, true);

                // Additional lights
                half3 additional = 0;
            #if defined(_ADDITIONAL_LIGHTS)
                uint pixelLightCount = GetAdditionalLightsCount();
                #if USE_CLUSTER_LIGHT_LOOP
                [loop] for (uint lightIndex = 0; lightIndex < min(URP_FP_DIRECTIONAL_LIGHTS_COUNT, MAX_VISIBLE_LIGHTS); lightIndex++)
                {
                    CLUSTER_LIGHT_LOOP_SUBTRACTIVE_LIGHT_CHECK
                    Light light = GetAdditionalLight(lightIndex, input.positionWS, shadowMask);
                    #if defined(_LIGHT_LAYERS)
                    if (IsMatchingLightLayer(light.layerMask, meshRenderingLayers))
                    #endif
                        additional += ToonLight(light, N, litCol, shadeCol, false);
                }
                #endif
                LIGHT_LOOP_BEGIN(pixelLightCount)
                    Light light = GetAdditionalLight(lightIndex, input.positionWS, shadowMask);
                    #if defined(_LIGHT_LAYERS)
                    if (IsMatchingLightLayer(light.layerMask, meshRenderingLayers))
                    #endif
                        additional += ToonLight(light, N, litCol, shadeCol, false);
                LIGHT_LOOP_END
            #endif
                direct += additional * _AdditionalLightIntensity;

                // GI (equalized SH: blends directional ambient into a flat average)
                half3 shN = SampleSH(N);
                half3 shFlat = 0.5h * (SampleSH(half3(0, 1, 0)) + SampleSH(half3(0, -1, 0)));
                half3 gi = lerp(shN, shFlat, _GIEqualization) * litCol * _GIIntensity;

                half3 lighting = direct + gi;

                // Rim
                half3 lightTint = lerp(half3(1, 1, 1), mainLight.color + gi, _RimLightingMix);
                half rimF = pow(saturate(1.0h - dot(N, V) + _RimLift), max(_RimFresnelPower, 1e-4h));
                half3 rim = _RimColor.rgb * rimF * lightTint;

            #if defined(_MATCAP_ON)
                half3 nVS = mul((float3x3)UNITY_MATRIX_V, N);
                half2 mcUV = nVS.xy * 0.5h + 0.5h;
                rim += SAMPLE_TEXTURE2D(_MatCapTex, sampler_MatCapTex, mcUV).rgb * _MatCapColor.rgb * lightTint;
            #endif

                half3 emission = SAMPLE_TEXTURE2D(_EmissionMap, sampler_BaseMap, input.uv).rgb * _EmissionColor.rgb;

                half3 color = lighting + rim + emission;
                color = MixFog(color, input.fogFactor);
                return half4(color, 1);
            }
            ENDHLSL
        }

        // ------------------------------------------------------------------
        // Outline (inverted hull)
        // ------------------------------------------------------------------
        Pass
        {
            Name "Outline"
            Tags { "LightMode" = "SRPDefaultUnlit" }

            Cull Front
            ZWrite On

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma shader_feature_local_fragment _ALPHATEST_ON
            #pragma multi_compile_fog
            #pragma multi_compile_instancing
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DOTS.hlsl"

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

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
                float2 uv         : TEXCOORD0;
                half   fogFactor  : TEXCOORD1;
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            Varyings Vert(Attributes input)
            {
                Varyings o = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, o);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);

                float3 positionWS = TransformObjectToWorld(input.positionOS.xyz);
                float3 normalWS = TransformObjectToWorldNormal(input.normalOS);
                float3 positionVS = TransformWorldToView(positionWS);
                float3 normalVS = TransformWorldToViewDir(normalWS, true);

                // Expand only in the view plane (XY). Expanding along the full
                // normal moves the hull TOWARD the camera wherever a normal faces
                // the viewer on a back-facing surface (twisted hair tips, folds),
                // which makes the outline cover the surface itself.
                positionVS.xy += normalVS.xy * (_OutlineWidth * 0.01);

                // Push the hull away from the camera IN DEPTH ONLY so it does not
                // poke through nearby layers (hair, clothing). Moving the vertex
                // itself back would also shrink it toward the screen center under
                // perspective and let it slide out from behind thin strands, so
                // we keep the screen position and only take the pushed depth.
                float4 positionCS = TransformWViewToHClip(positionVS);
                float4 pushedCS = TransformWViewToHClip(positionVS - float3(0, 0, _OutlineZOffset * 0.01));
                positionCS.z = pushedCS.z / pushedCS.w * positionCS.w;
                o.positionCS = positionCS;
                // Collapse the hull when width is 0 so nothing is drawn
                if (_OutlineWidth <= 0) o.positionCS = float4(0, 0, 0, -1);
                o.uv = TRANSFORM_TEX(input.uv, _BaseMap);
                o.fogFactor = ComputeFogFactor(o.positionCS.z);
                return o;
            }

            half4 Frag(Varyings input) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(input);
                half4 baseSample = SampleBase(input.uv);
                ApplyAlphaClip(baseSample.a);

                Light mainLight = GetMainLight();
                half3 lightCol = mainLight.color + SampleSH(half3(0, 1, 0));
                half3 color = _OutlineColor.rgb * lerp(half3(1, 1, 1), lightCol, _OutlineLightingMix);
                color = MixFog(color, input.fogFactor);
                return half4(color, 1);
            }
            ENDHLSL
        }

        // ------------------------------------------------------------------
        // Shadow caster
        // ------------------------------------------------------------------
        Pass
        {
            Name "ShadowCaster"
            Tags { "LightMode" = "ShadowCaster" }

            ZWrite On
            ZTest LEqual
            ColorMask 0
            Cull [_Cull]

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma shader_feature_local_fragment _ALPHATEST_ON
            #pragma multi_compile_vertex _ _CASTING_PUNCTUAL_LIGHT_SHADOW
            #pragma multi_compile_instancing
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DOTS.hlsl"

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            float3 _LightDirection;
            float3 _LightPosition;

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
                float2 uv         : TEXCOORD0;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            Varyings Vert(Attributes input)
            {
                Varyings o = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, o);

                float3 positionWS = TransformObjectToWorld(input.positionOS.xyz);
                float3 normalWS = TransformObjectToWorldNormal(input.normalOS);
            #if defined(_CASTING_PUNCTUAL_LIGHT_SHADOW)
                float3 lightDir = normalize(_LightPosition - positionWS);
            #else
                float3 lightDir = _LightDirection;
            #endif
                float4 positionCS = TransformWorldToHClip(ApplyShadowBias(positionWS, normalWS, lightDir));
            #if UNITY_REVERSED_Z
                positionCS.z = min(positionCS.z, UNITY_NEAR_CLIP_VALUE);
            #else
                positionCS.z = max(positionCS.z, UNITY_NEAR_CLIP_VALUE);
            #endif
                o.positionCS = positionCS;
                o.uv = TRANSFORM_TEX(input.uv, _BaseMap);
                return o;
            }

            half4 Frag(Varyings input) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(input);
                ApplyAlphaClip(SampleBase(input.uv).a);
                return 0;
            }
            ENDHLSL
        }

        // ------------------------------------------------------------------
        // Depth only
        // ------------------------------------------------------------------
        Pass
        {
            Name "DepthOnly"
            Tags { "LightMode" = "DepthOnly" }

            ZWrite On
            ColorMask R
            Cull [_Cull]

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma shader_feature_local_fragment _ALPHATEST_ON
            #pragma multi_compile_instancing
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DOTS.hlsl"

            struct Attributes
            {
                float4 positionOS : POSITION;
                float2 uv         : TEXCOORD0;
                UNITY_VERTEX_INPUT_INSTANCE_ID
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv         : TEXCOORD0;
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            Varyings Vert(Attributes input)
            {
                Varyings o = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, o);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);
                o.positionCS = TransformObjectToHClip(input.positionOS.xyz);
                o.uv = TRANSFORM_TEX(input.uv, _BaseMap);
                return o;
            }

            half Frag(Varyings input) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(input);
                ApplyAlphaClip(SampleBase(input.uv).a);
                return input.positionCS.z;
            }
            ENDHLSL
        }

        // ------------------------------------------------------------------
        // Depth normals (SSAO, etc.)
        // ------------------------------------------------------------------
        Pass
        {
            Name "DepthNormals"
            Tags { "LightMode" = "DepthNormals" }

            ZWrite On
            Cull [_Cull]

            HLSLPROGRAM
            #pragma target 3.5
            #pragma vertex Vert
            #pragma fragment Frag
            #pragma shader_feature_local_fragment _ALPHATEST_ON
            #pragma multi_compile_instancing
            #include_with_pragmas "Packages/com.unity.render-pipelines.universal/ShaderLibrary/DOTS.hlsl"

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
                float2 uv         : TEXCOORD0;
                half3  normalWS   : TEXCOORD1;
                UNITY_VERTEX_INPUT_INSTANCE_ID
                UNITY_VERTEX_OUTPUT_STEREO
            };

            Varyings Vert(Attributes input)
            {
                Varyings o = (Varyings)0;
                UNITY_SETUP_INSTANCE_ID(input);
                UNITY_TRANSFER_INSTANCE_ID(input, o);
                UNITY_INITIALIZE_VERTEX_OUTPUT_STEREO(o);
                o.positionCS = TransformObjectToHClip(input.positionOS.xyz);
                o.normalWS = TransformObjectToWorldNormal(input.normalOS);
                o.uv = TRANSFORM_TEX(input.uv, _BaseMap);
                return o;
            }

            half4 Frag(Varyings input) : SV_Target
            {
                UNITY_SETUP_INSTANCE_ID(input);
                ApplyAlphaClip(SampleBase(input.uv).a);
                return half4(NormalizeNormalPerPixel(input.normalWS), 0);
            }
            ENDHLSL
        }
    }

    FallBack "Hidden/Universal Render Pipeline/FallbackError"
}
