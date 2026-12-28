Shader "Custom/PainterlyPalette"
{
    Properties
    {
        _WoodColor ("Madera", Color) = (0.68, 0.45, 0.24, 1)
        _Paint1 ("Pintura Rojo", Color) = (0.85,0.12,0.12,1)
        _Paint2 ("Pintura Naranja", Color) = (0.95,0.5,0.08,1)
        _Paint3 ("Pintura Amarillo", Color) = (0.98,0.85,0.1,1)
        _Paint4 ("Pintura Verde", Color) = (0.2,0.65,0.25,1)
        _Paint5 ("Pintura Azul", Color) = (0.12,0.4,0.85,1)
        _Paint6 ("Pintura Violeta", Color) = (0.5,0.22,0.7,1)
        _Angle ("Giro (grados)", Range(-180, 180)) = 0
        _Tilt ("Inclinacion 3D", Range(-60, 60)) = 20
        [HDR]_SpecularColor ("Specular color", Color) = (1, 1, 1, 1)
        _Glossiness ("Smoothness", Range(0,1)) = 0.2
        _ShadingGradient ("Shading gradient", 2D) = "white" {}
        _PainterlyGuide ("Painterly guide", 2D) = "white" {}
        _PainterlySmoothness ("Painterly smoothness", Range(0, 1)) = 0.1
        _StrokeStrength ("Fuerza del trazo", Range(0, 1)) = 0.6
        _StrokeBlur ("Difuminado del trazo", Range(0, 5)) = 2
        _StrokeWarp ("Deformacion del trazo", Range(0, 0.2)) = 0.05
        _EdgeDarkening ("Borde de pigmento", Range(0, 0.5)) = 0.15
        _WaveAmp ("Fuerza de la onda", Range(0, 0.05)) = 0
        _WaveFreq ("Frecuencia de la onda", Range(0, 60)) = 20
        _WaveSpeed ("Velocidad de la onda", Range(0, 10)) = 1
        [Enum(Siempre,8,Dentro,3,Fuera,6)] _StencilComp ("Mascara", Float) = 8
    }
    SubShader
    {
        Tags { "RenderType"="Transparent" "RenderPipeline"="UniversalPipeline" "Queue"="Transparent" }

        Pass
        {
            Tags { "LightMode"="UniversalForward" }

            Blend SrcAlpha OneMinusSrcAlpha
            ZWrite Off
            Cull Off

            Stencil
            {
                Ref 1
                Comp [_StencilComp]
                Pass Keep
            }

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.0
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            TEXTURE2D(_ShadingGradient);  SAMPLER(sampler_ShadingGradient);
            TEXTURE2D(_PainterlyGuide);   SAMPLER(sampler_PainterlyGuide);

            CBUFFER_START(UnityPerMaterial)
                float4 _WoodColor, _Paint1, _Paint2, _Paint3, _Paint4, _Paint5, _Paint6, _SpecularColor;
                float _Angle, _Tilt;
                float _Glossiness, _PainterlySmoothness;
                float _StrokeStrength, _StrokeBlur, _StrokeWarp, _EdgeDarkening;
                float _WaveAmp, _WaveFreq, _WaveSpeed;
            CBUFFER_END

            struct Attributes { float4 positionOS : POSITION; float2 uv : TEXCOORD0; };
            struct Varyings  { float4 positionCS : SV_POSITION; float2 uv : TEXCOORD0; };

            static const float det = 0.001;
            static const float maxdist = 100.0;
            static const int maxsteps = 100;
            static float3 objcol = float3(0, 0, 0);

            Varyings vert(Attributes IN)
            {
                Varyings OUT;
                OUT.positionCS = TransformObjectToHClip(IN.positionOS.xyz);
                OUT.uv = IN.uv;
                return OUT;
            }

            // ---------- Paleta (raymarching) ----------
            float2x2 rotate2d(float a)
            {
                return float2x2(cos(a), -sin(a), sin(a), cos(a));
            }

            // pegote de pintura aplastado sobre la tabla; actualiza distancia y color
            void pegote(float3 p, float2 centro, float radio, float aplaste,
                        float3 color, inout float d)
            {
                float3 q = p - float3(centro, -0.22);
                q.xy += 0.07 * sin(q.yx * 7.0 + centro.x * 3.0);   // contorno irregular
                q.z *= aplaste;
                float blob = (length(q) - radio) / aplaste;
                if (blob < d) { d = blob; objcol = color; }
            }

            float de(float3 p)
            {
                p.xy = mul(rotate2d(radians(-_Angle)), p.xy);
                p.yz = mul(rotate2d(radians(_Tilt)), p.yz);

                // silueta 2D: ovalo, muesca y agujero del pulgar
                float ovalo = (length(p.xy / float2(4.3, 3.2)) - 1.0) * 3.2;
                float muesca = length(p.xy - float2(1.0, -3.3)) - 1.1;
                float agujero = (length((p.xy - float2(1.8, -1.0)) / float2(0.55, 0.7)) - 1.0) * 0.55;
                float silueta = max(ovalo, max(-muesca, -agujero));

                // grosor con cantos redondeados
                float2 w = float2(silueta, abs(p.z) - 0.2) + 0.08;
                float d = min(max(w.x, w.y), 0.0) + length(max(w, 0.0)) - 0.08;

                float veta = sin(p.y * 9.0 + sin(p.x * 1.7) * 2.5);
                objcol = _WoodColor.rgb * (0.92 + 0.08 * veta);

                pegote(p, float2(-3.1, -0.3), 0.50, 2.2, _Paint1.rgb, d);
                pegote(p, float2(-2.6,  1.3), 0.55, 2.2, _Paint2.rgb, d);
                pegote(p, float2(-1.2,  2.2), 0.50, 2.2, _Paint3.rgb, d);
                pegote(p, float2( 0.5,  2.3), 0.55, 2.2, _Paint4.rgb, d);
                pegote(p, float2( 2.1,  1.8), 0.50, 2.2, _Paint5.rgb, d);
                pegote(p, float2( 3.2,  0.5), 0.52, 2.2, _Paint6.rgb, d);

                // mezcla: remolino de rojo, amarillo y azul
                float remolino = sin(p.x * 4.0 + sin(p.y * 3.0) * 2.0);
                float3 mezcla = lerp(_Paint1.rgb, _Paint3.rgb, smoothstep(-0.5, 0.5, remolino));
                mezcla = lerp(mezcla, _Paint5.rgb, smoothstep(0.2, 0.9, sin(p.y * 5.0 + p.x * 2.0)));
                pegote(p, float2(-0.8, -0.5), 1.0, 7.0, mezcla, d);

                return d * 0.7;
            }

            float3 calcNormal(float3 p)
            {
                float2 e = float2(0.0, det);
                return normalize(float3(de(p + e.yxx), de(p + e.xyx), de(p + e.xxy)) - de(p));
            }

            // ---------- Iluminacion painterly ----------
            half3 painterly(float3 p, float3 dir, float2 uv)
            {
                de(p);
                half3 albedo = objcol;              // guardar antes de la normal
                float3 N = calcNormal(p);

                half2 warp;
                warp.x = SAMPLE_TEXTURE2D(_PainterlyGuide, sampler_PainterlyGuide, uv * 0.5).r;
                warp.y = SAMPLE_TEXTURE2D(_PainterlyGuide, sampler_PainterlyGuide, uv * 0.5 + 0.37).r;
                float2 guideUV = uv + (warp - 0.5) * _StrokeWarp;
                half guide = SAMPLE_TEXTURE2D_BIAS(_PainterlyGuide, sampler_PainterlyGuide, guideUV, _StrokeBlur).r;
                guide = lerp(0.5, guide, _StrokeStrength);

                Light light = GetMainLight();
                float3 L = normalize(light.direction);
                half s = _PainterlySmoothness;

                half diff = smoothstep(guide - s, guide + s, saturate(dot(N, L) + 0.2));
                half3 ramp = SAMPLE_TEXTURE2D(_ShadingGradient, sampler_ShadingGradient, float2(diff, 0.5)).rgb;

                float spec = dot(-dir, reflect(-L, N));
                float umbral = guide + _Glossiness;
                half3 specular = _SpecularColor.rgb * light.color
                               * smoothstep(umbral - s, umbral + s, spec) * _Glossiness;

                half3 col = albedo * ramp * light.color + specular;
                col *= 1 - (1 - abs(diff * 2 - 1)) * _EdgeDarkening;
                col += albedo * SampleSH(N) * 0.5;
                return col;
            }

            half4 frag(Varyings IN) : SV_Target
            {
                float2 wave = sin(IN.uv.yx * _WaveFreq + _Time.y * _WaveSpeed) * _WaveAmp;
                float2 uv = IN.uv + wave - 0.5;

                float3 from = float3(0, 0, -10);
                float3 dir = normalize(float3(uv, 1.0));

                float td = 0.0;
                [loop]
                for (int i = 0; i < maxsteps; i++)
                {
                    float3 p = from + td * dir;
                    float d = de(p);
                    if (d < det) return half4(painterly(p - dir*det, dir, IN.uv), 1);
                    if (td > maxdist) break;
                    td += d;
                }

                clip(-1);                           // fondo transparente
                return 0;
            }
            ENDHLSL
        }
    }
}