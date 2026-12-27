Shader "Custom/PincelPainterly"
{
    Properties
    {
        _WoodColor ("Mango", Color) = (0.62, 0.18, 0.12, 1)
        _MetalColor ("Virola", Color) = (0.7, 0.72, 0.76, 1)
        _BristleColor ("Cerdas", Color) = (0.55, 0.38, 0.22, 1)
        _PaintColor ("Pintura", Color) = (0.15, 0.45, 0.9, 1)
        _Angle ("Inclinacion (grados)", Range(-180, 180)) = -35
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
                float4 _WoodColor, _MetalColor, _BristleColor, _PaintColor, _SpecularColor;
                float _Angle;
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

            // ---------- Pincel (raymarching) ----------
            float2x2 rotate2d(float a)
            {
                return float2x2(cos(a), -sin(a), sin(a), cos(a));
            }

            float sdRoundCone(float3 p, float r1, float r2, float h)
            {
                float2 q = float2(length(p.xz), p.y);
                float b = (r1 - r2) / h;
                float a = sqrt(1.0 - b*b);
                float k = dot(q, float2(-b, a));
                if (k < 0.0) return length(q) - r1;
                if (k > a*h) return length(q - float2(0.0, h)) - r2;
                return dot(q, float2(a, b)) - r1;
            }

            float sdCappedCylinder(float3 p, float h, float r)
            {
                float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
                return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
            }

            float de(float3 p)
            {
                p.xy = mul(rotate2d(radians(-_Angle)), p.xy);

                // mango
                float mango = min(sdRoundCone(p - float3(0, -4.0, 0), 0.2, 0.36, 2.8),
                                  sdRoundCone(p - float3(0, -1.2, 0), 0.36, 0.24, 1.8));

                // virola con dos anillos
                float virola = sdCappedCylinder(p - float3(0, 1.2, 0), 0.6, 0.3) - 0.02;
                float anillo = sdCappedCylinder(float3(p.x, abs(p.y - 1.2) - 0.45, p.z), 0.06, 0.34);
                virola = min(virola, anillo);

                // cerdas: aplastadas, con la punta curvada y surcos
                float3 q = p;
                float punta = saturate((q.y - 2.5) / 1.6);
                q.x -= 0.3 * punta * punta;
                q.z *= 1.4;
                float cerdas = min(sdRoundCone(q - float3(0, 1.95, 0), 0.28, 0.5, 0.75),
                                   sdRoundCone(q - float3(0, 2.7, 0), 0.5, 0.03, 1.4));
                cerdas = (cerdas - 0.01 * sin(q.x * 45.0)) / 1.4;

                float d = min(min(mango, virola), cerdas);

                if (d == mango) objcol = _WoodColor.rgb;
                else if (d == virola) objcol = _MetalColor.rgb;
                else
                {
                    // borde irregular entre cerda seca y pintura
                    float limite = 2.9 + 0.12 * sin(q.x * 14.0);
                    objcol = q.y > limite ? _PaintColor.rgb : _BristleColor.rgb;
                }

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