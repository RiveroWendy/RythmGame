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
        _StrokeStrength("Fuerza del trazo", Range(0, 1)) = 0.6
        _StrokeBlur("Difuminado del trazo", Range(0, 5)) = 2
        _StrokeWarp("Deformacion del trazo", Range(0, 0.2)) = 0.05
        _EdgeDarkening("Borde de pigmento", Range(0, 0.5)) = 0.15
        _WaveAmp("Fuerza de la onda", Range(0, 0.05)) = 0.008
        _WaveFreq("Frecuencia de la onda", Range(0, 60)) = 20
        _WaveSpeed("Velocidad de la onda", Range(0, 10)) = 2
        _BorderWidth("Ancho del borde", Range(0, 0.3)) = 0.08
        _BorderNoise("Irregularidad", Range(0, 0.3)) = 0.1
        _BorderScale("Escala del ruido", Range(0.5, 10)) = 3
        [Toggle] _RecortarPuntas("Recortar tambien las puntas", Float) = 0
        _Suavidad("Suavidad del borde", Range(0.001, 0.3)) = 0.025
        _BordeOscuro("Borde oscuro", Range(0, 0.7)) = 0.15
        _Flores("Flores de agua", Range(0, 1)) = 0
        _Semilla("Semilla", Float) = 0
        _Aviso("Color de aviso (plano)", Range(0, 1)) = 0
        [Enum(Siempre,8,Dentro,3,Fuera,6)] _StencilComp("Mascara", Float) = 8
    }
    SubShader
    {
        Tags { "RenderType"="Transparent" "RenderPipeline"="UniversalPipeline" "Queue"="Transparent" }

        Pass
        {
            Name "ForwardLit"
            Tags { "LightMode"="UniversalForward" }
            Blend SrcAlpha OneMinusSrcAlpha
            ZWrite Off

            Stencil
            {
                Ref 1
                Comp [_StencilComp]
                Pass Keep
            }

            HLSLPROGRAM
            #define _SURFACE_TYPE_TRANSPARENT 1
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
                float _StrokeStrength, _StrokeBlur, _StrokeWarp, _EdgeDarkening;
                float _WaveAmp, _WaveFreq, _WaveSpeed;
                float _BorderWidth, _BorderNoise, _BorderScale, _RecortarPuntas;
                float _Suavidad, _BordeOscuro, _Flores, _Semilla;
                float _Aviso;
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

            float hash21(float2 p)
            {
                return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
            }

            float ruidoSuave(float2 p)
            {
                float2 i = floor(p);
                float2 f = frac(p);
                f = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(hash21(i), hash21(i + float2(1, 0)), f.x),
                            lerp(hash21(i + float2(0, 1)), hash21(i + float2(1, 1)), f.x), f.y);
            }

            half4 frag(Varyings IN) : SV_Target
            {
                // Onda animada: cada eje ondula según la posición en el otro
                float2 wave = sin(IN.uv.yx * _WaveFreq + _Time.y * _WaveSpeed) * _WaveAmp;
                float2 uvTrazo = IN.uv + wave;

                half4 c = SAMPLE_TEXTURE2D(_MainTex, sampler_MainTex, uvTrazo) * _Color;
                half2 warp;
                warp.x = SAMPLE_TEXTURE2D(_PainterlyGuide, sampler_PainterlyGuide, IN.uv * 0.5).r;
                warp.y = SAMPLE_TEXTURE2D(_PainterlyGuide, sampler_PainterlyGuide, IN.uv * 0.5 + 0.37).r;
                float2 guideUV = uvTrazo + (warp - 0.5) * _StrokeWarp;

                half guide = SAMPLE_TEXTURE2D_BIAS(_PainterlyGuide, sampler_PainterlyGuide, guideUV, _StrokeBlur).r;
                guide = lerp(0.5, guide, _StrokeStrength);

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
                half edge = 1 - abs(diff * 2 - 1); // máximo en la transición luz/sombra
                col *= 1 - edge * _EdgeDarkening;
                col += c.rgb * SampleSH(N) * 0.5; // ambiente suave

                // Borde irregular: distancia a la orilla, mordida con ruido
                float2 orilla = min(IN.uv, 1.0 - IN.uv);
                float d = _RecortarPuntas > 0.5 ? min(orilla.x, orilla.y) : orilla.y;
                float ruido = SAMPLE_TEXTURE2D(_PainterlyGuide, sampler_PainterlyGuide, uvTrazo * _BorderScale).r;
                d -= ruido * _BorderNoise;

                float mascara = smoothstep(0.0, _Suavidad, d);
                float banda = 1.0 - smoothstep(_Suavidad, _Suavidad + _BorderWidth + 0.001, d);
                col *= 1.0 - banda * _BordeOscuro;

                // Flores de agua: centros lavados con un anillo de pigmento
                float f = ruidoSuave(IN.uv * 4.0 + _Semilla) * 0.7
                        + ruidoSuave(IN.uv * 13.0 + _Semilla) * 0.3;
                float centro = smoothstep(0.55, 0.65, f) * _Flores;
                float anillo = (1.0 - smoothstep(0.0, 0.05, abs(f - 0.55))) * _Flores;
                col = lerp(col, half3(1, 1, 1), centro * 0.35);
                col *= 1.0 - anillo * 0.3;

                // aviso: color pleno, sin luz ni sombras, para que se note
                col = lerp(col, _Color.rgb, _Aviso);

                return half4(col, c.a * mascara * (1.0 - centro * 0.4));
            }
            ENDHLSL
        }

        // Para que el objeto proyecte sombras
        //UsePass "Universal Render Pipeline/Lit/ShadowCaster"
    }
}