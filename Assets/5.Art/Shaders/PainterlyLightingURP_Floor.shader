Shader "Custom/PainterlyLightingURP_Floor"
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

        [Header(Paint drips)]
        _DripColor("Drip color", Color) = (0.75, 0.1, 0.1, 1)
        _DripAmount("Drip amount (animate this)", Range(0, 1)) = 0.5
        _PaintHeight("Paint band height", Range(0, 0.6)) = 0.15
        _DripCount("Drip columns", Range(4, 60)) = 20
        _DripWidth("Drip width", Range(0.1, 1)) = 0.6
        _DripLengthVariation("Length variation", Range(0, 1)) = 0.7
        _DripBulge("Drip volume", Range(0, 3)) = 1.5
        _DripSpecThreshold("Drip highlight size", Range(0.5, 0.99)) = 0.85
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
                float4 _DripColor;
                float _DripAmount;
                float _PaintHeight;
                float _DripCount;
                float _DripWidth;
                float _DripLengthVariation;
                float _DripBulge;
                float _DripSpecThreshold;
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
                float4 uv         : TEXCOORD0;   // xy = UV con tiling, zw = UV original (para las gotas)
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
                OUT.uv = float4(TRANSFORM_TEX(IN.uv, _MainTex), IN.uv);
                return OUT;
            }

            float hash11(float p)
            {
                p = frac(p * 0.1031);
                p *= p + 33.33;
                p *= p + p;
                return frac(p);
            }

            struct Drip
            {
                float mask;    // 1 donde hay pintura (banda + gotas)
                float2 nXY;    // inclinación de la normal (volumen de la gota)
                float tilt;    // 0 en el centro de la gota, 1 en el borde
            };

            // La parte de arriba del objeto es uv.y = 1. Cada columna tiene una gota
            // con largo, ancho y posición aleatorios.
            Drip ComputeDrip(float2 uv)
            {
                Drip o;
                float colW = 1.0 / _DripCount;
                float colF = uv.x * _DripCount;
                float id = floor(colF);
                float fx = frac(colF);

                // Borde inferior ondulado de la banda de pintura
                float n = lerp(hash11(id + 11.0), hash11(id + 12.0), smoothstep(0.0, 1.0, fx));
                float d = 1.0 - uv.y;
                float dd = d - (_PaintHeight + (n - 0.5) * 0.04);

                // Parámetros de la gota de esta columna
                float lenRnd = hash11(id * 1.37 + 3.1);
                float tip = _DripAmount * lerp(1.0, lenRnd, _DripLengthVariation) * (1.0 - _PaintHeight);
                float r0 = colW * 0.5 * _DripWidth * lerp(0.55, 1.0, hash11(id * 2.71 + 9.7));
                float xoff = (hash11(id * 5.3 + 1.1) - 0.5) * (colW - 2.0 * r0);
                float px = (fx - 0.5) * colW - xoff;

                // Cápsula con radio variable: fina arriba, más gruesa en la punta (bulbo)
                float ddc = max(dd, 0.0);
                float t = saturate(ddc / max(tip, 1e-4));
                float r = r0 * (0.55 + 0.45 * smoothstep(0.5, 1.0, t));
                r *= saturate(tip / max(r0, 1e-5));                  // las gotas nacen finas
                float2 q = float2(px, ddc - clamp(ddc, 0.0, tip));
                float dist = length(q) - r;

                float aa  = min(fwidth(dist), colW * 0.1) + 1e-5;
                float aa2 = min(fwidth(dd), 0.01) + 1e-5;
                float drip = 1.0 - smoothstep(-aa, aa, dist);
                float band = 1.0 - smoothstep(-aa2, aa2, dd);
                o.mask = max(band, drip);

                // Volumen: la normal se inclina hacia afuera en los bordes de la gota
                float depth = saturate(-dist / max(r, 1e-5));
                float2 dir = q / max(length(q), 1e-5);
                o.tilt = (1.0 - depth) * drip * smoothstep(-colW * 0.2, colW * 0.3, dd);
                o.nXY = float2(dir.x, -dir.y) * o.tilt * _DripBulge;
                return o;
            }

            half4 frag(Varyings IN) : SV_Target
            {
                Drip dr = ComputeDrip(IN.uv.zw);

                half4 c = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, IN.uv.xy) * _Color;
                half guide = SAMPLE_TEXTURE2D(_PainterlyGuide, sampler_PainterlyGuide, IN.uv.xy).r;

                // La pintura cubre el albedo y suaviza la guía pictórica
                half3 albedo = lerp(c.rgb, _DripColor.rgb, dr.mask);
                albedo *= 1.0 - 0.25 * dr.tilt;                      // borde más oscuro
                guide = lerp(guide, 0.45, dr.mask);

                // Normal map + volumen de las gotas -> espacio mundo
                half3 nTS = UnpackNormalScale(SAMPLE_TEXTURE2D(_Normal, sampler_Normal, IN.uv.xy), _NormalStrength);
                nTS = normalize(half3(nTS.xy + dr.nXY, nTS.z));
                float3 bitangent = cross(IN.normalWS, IN.tangentWS.xyz) * IN.tangentWS.w;
                float3 N = normalize(mul(nTS, float3x3(IN.tangentWS.xyz, bitangent, IN.normalWS)));

                float4 shadowCoord = TransformWorldToShadowCoord(IN.positionWS);
                Light light = GetMainLight(shadowCoord);
                float3 L = normalize(light.direction);
                float3 V = normalize(GetWorldSpaceViewDir(IN.positionWS));

                half s = _PainterlySmoothness;

                half nDotL = saturate(dot(N, L) + 0.2);
                half diff = smoothstep(guide - s, guide + s, nDotL);

                // Brillo húmedo en la pintura: umbral fijo y más intensidad
                float3 refl = reflect(-L, N);
                float vDotRefl = dot(V, -refl);
                float specThreshold = lerp(guide + _Glossiness, _DripSpecThreshold, dr.mask);
                float specStrength = lerp(_Glossiness, 1.0, dr.mask);
                float3 specular = _SpecularColor.rgb * light.color
                                * smoothstep(specThreshold - s, specThreshold + s, vDotRefl)
                                * specStrength;

                half atten = smoothstep(guide - s, guide + s, light.shadowAttenuation * light.distanceAttenuation);

                half3 ramp = SAMPLE_TEXTURE2D(_ShadingGradient, sampler_ShadingGradient, float2(diff, 0.5)).rgb;
                half3 col = (albedo * ramp * light.color + specular) * atten;
                col += albedo * SampleSH(N) * 0.5;

                return half4(col, 1);
            }
            ENDHLSL
        }

        UsePass "Universal Render Pipeline/Lit/ShadowCaster"
    }
}