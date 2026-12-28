Shader "Custom/PaintingEaselPainterly"
{
    Properties
    {
        [HDR]_Color ("Color del caballete", Color) = (0, 0.9608, 0.8314, 1)
        [HDR]_SpecularColor ("Specular color", Color) = (1, 1, 1, 1)
        _Glossiness ("Smoothness", Range(0,1)) = 0.2
        _ShadingGradient ("Shading gradient", 2D) = "white" {}
        _PainterlyGuide ("Painterly guide", 2D) = "white" {}
        _PainterlySmoothness ("Painterly smoothness", Range(0, 1)) = 0.1
        _StrokeStrength ("Fuerza del trazo", Range(0, 1)) = 0.6
        _StrokeBlur ("Difuminado del trazo", Range(0, 5)) = 2
        _StrokeWarp ("Deformacion del trazo", Range(0, 0.2)) = 0.05
        _EdgeDarkening ("Borde de pigmento", Range(0, 0.5)) = 0.15
        _WaveAmp ("Fuerza de la onda", Range(0, 0.05)) = 0.004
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
                float4 _Color, _SpecularColor;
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

            // ---------- Caballete (raymarching) ----------
            float2x2 rotate2d(float a)
            {
                return float2x2(cos(a), -sin(a), sin(a), cos(a));
            }

            float opSmoothUnion(float a, float b, float k)
            {
                k *= 4.0;
                float h = max(k - abs(a - b), 0.0);
                return min(a, b) - h*h*0.25/k;
            }

            float sdCappedCylinder(float3 p, float h, float r)
            {
                float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
                return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
            }

            float de(float3 p)
            {
                objcol = _Color.rgb;

                // patas delanteras
                float3 p1 = p - float3(-1.58, 0.45, 0.0);
                p1.xz = mul(rotate2d(45.0), p1.xz);
                p1.yz = mul(rotate2d(9.0), p1.yz);
                float d = sdCappedCylinder(p1, 2.45, 0.1);

                float3 p2 = p - float3(1.09, 0.45, 0.0);
                p2.xz = mul(rotate2d(30.35), p2.xz);
                p2.yz = mul(rotate2d(9.0), p2.yz);
                d = opSmoothUnion(d, sdCappedCylinder(p2, 2.45, 0.1), 0.25);

                // poste central
                float3 p3 = p - float3(-0.31, 2.45, 0.0);
                d = opSmoothUnion(d, sdCappedCylinder(p3, 2.95, 0.1), 0.25);

                // travesano
                float3 p4 = p - float3(-0.39, -0.23, 0.0);
                p4.yz = mul(rotate2d(-0.38), p4.yz);
                p4.xy = mul(rotate2d(1.5), p4.xy);
                p4 /= 1.05;
                d = opSmoothUnion(d, sdCappedCylinder(p4, 2.35, 0.1) * 1.05, 0.05);

                // pata trasera
                float3 p5 = p - float3(-0.4, 0.2, 1.0);
                p5.yz = mul(rotate2d(-2.8), p5.yz);
                p5 /= 1.05;
                d = opSmoothUnion(d, sdCappedCylinder(p5, 2.35, 0.1) * 1.05, 0.05);

                return d * 0.6;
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
                uv.x *= _ScreenParams.x / _ScreenParams.y;

                float3 from = float3(5.481, 5.967, -19.607);
                float3 dir = normalize(float3(uv, 1.0));
                dir.yz = mul(rotate2d(0.224), dir.yz);
                dir.xz = mul(rotate2d(0.196), dir.xz);

                float td = 0.0;
                [loop]
                for (int i = 0; i < maxsteps; i++)
                {
                    float3 p = from + td * dir;
                    float d = de(p);
                    if (d < det) return half4(painterly(p - dir*det, dir, IN.uv), _Color.a);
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