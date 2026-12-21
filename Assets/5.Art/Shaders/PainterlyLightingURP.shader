Shader "Custom/PainterlyLightingURP"
{
    Properties
    {
        _Color ("Color", Color) = (1,1,1,1)
        [HDR]_SpecularColor("Specular color", Color) = (1, 1, 1, 1)
        _MainTex ("Albedo (RGB)", 2D) = "white" {}
        [Normal]_Normal("Normal", 2D) = "bump" {}
        _NormalStrength("Normal strength", Range(-2, 2)) = 1
        _Glossiness ("Smoothness", Range(0,1)) = 0.5
        _ShadingGradient("Shading gradient", 2D) = "white" {}
        _PainterlyGuide("Painterly guide", 2D) = "white" {}
        _PainterlySmoothness("Painterly smoothness", Range(0, 1)) = 0.1
    }
    SubShader
    {
        Tags { "RenderType"="Opaque" "RenderPipeline"="UniversalPipeline" "Queue"="Geometry" }

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode"="UniversalForward" }

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile_fragment _ _SHADOWS_SOFT

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            TEXTURE2D(_MainTex);          SAMPLER(sampler_MainTex);
            TEXTURE2D(_Normal);           SAMPLER(sampler_Normal);
            TEXTURE2D(_ShadingGradient);  SAMPLER(sampler_ShadingGradient);
            TEXTURE2D(_PainterlyGuide);   SAMPLER(sampler_PainterlyGuide);

            CBUFFER_START(UnityPerMaterial)
                float4 _MainTex_ST;
                float4 _Color;
                float4 _SpecularColor;
                float _NormalStrength;
                float _Glossiness;
                float _PainterlySmoothness;
            CBUFFER_END

            struct Attributes
            {
                float4 positionOS : POSITION;
                float3 normalOS   : NORMAL;
                float4 tangentOS  : TANGENT;
                float2 uv         : TEXCOORD0;
            };

            struct Varyings
            {
                float4 positionCS : SV_POSITION;
                float2 uv         : TEXCOORD0;
                float3 positionWS : TEXCOORD1;
                float3 normalWS   : TEXCOORD2;
                float4 tangentWS  : TEXCOORD3;
            };

            Varyings vert(Attributes IN)
            {
                Varyings OUT;
                VertexPositionInputs p = GetVertexPositionInputs(IN.positionOS.xyz);
                VertexNormalInputs n = GetVertexNormalInputs(IN.normalOS, IN.tangentOS);
                OUT.positionCS = p.positionCS;
                OUT.positionWS = p.positionWS;
                OUT.normalWS = n.normalWS;
                OUT.tangentWS = float4(n.tangentWS, IN.tangentOS.w * GetOddNegativeScale());
                OUT.uv = TRANSFORM_TEX(IN.uv, _MainTex);
                return OUT;
            }

            half4 frag(Varyings IN) : SV_Target
            {
                half4 c = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, IN.uv) * _Color;
                half guide = SAMPLE_TEXTURE2D(_PainterlyGuide, sampler_PainterlyGuide, IN.uv).r;

                // Normal map -> world space
                half3 nTS = UnpackNormalScale(SAMPLE_TEXTURE2D(_Normal, sampler_Normal, IN.uv), _NormalStrength);
                float3 bitangent = cross(IN.normalWS, IN.tangentWS.xyz) * IN.tangentWS.w;
                float3 N = normalize(mul(nTS, float3x3(IN.tangentWS.xyz, bitangent, IN.normalWS)));

                float4 shadowCoord = TransformWorldToShadowCoord(IN.positionWS);
                Light light = GetMainLight(shadowCoord);
                float3 L = normalize(light.direction);
                float3 V = normalize(GetWorldSpaceViewDir(IN.positionWS));

                half s = _PainterlySmoothness;

                half nDotL = saturate(dot(N, L) + 0.2);
                half diff = smoothstep(guide - s, guide + s, nDotL);

                float3 refl = reflect(-L, N);
                float vDotRefl = dot(V, -refl);
                float specThreshold = guide + _Glossiness;
                float3 specular = _SpecularColor.rgb * light.color
                                * smoothstep(specThreshold - s, specThreshold + s, vDotRefl)
                                * _Glossiness;

                half atten = smoothstep(guide - s, guide + s, light.shadowAttenuation * light.distanceAttenuation);

                half3 ramp = SAMPLE_TEXTURE2D(_ShadingGradient, sampler_ShadingGradient, float2(diff, 0.5)).rgb;
                half3 col = (c.rgb * ramp * light.color + specular) * atten;
                col += c.rgb * SampleSH(N) * 0.5; // ambiente suave

                return half4(col, 1);
            }
            ENDHLSL
        }

        // Para que el objeto proyecte sombras
        UsePass "Universal Render Pipeline/Lit/ShadowCaster"
    }
}