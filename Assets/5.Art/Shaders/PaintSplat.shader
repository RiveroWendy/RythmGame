Shader "Custom/PaintSplatPainterly"
{
    Properties
    {
        _Color ("Color de la pintura", Color) = (0.9, 0.2, 0.45, 1)
        _Progress ("Aparicion", Range(0, 1)) = 1
        _Seed ("Semilla (cambia la forma)", Float) = 1
        _Wobble ("Borde irregular", Range(0, 0.06)) = 0.03
        _Gloss ("Brillo", Range(0, 1)) = 0.3
        _ShadingGradient ("Shading gradient", 2D) = "white" {}
        _PainterlyGuide ("Painterly guide", 2D) = "gray" {}
        _PainterlySmoothness ("Painterly smoothness", Range(0.01, 1)) = 0.1
        _StrokeStrength ("Fuerza del trazo", Range(0, 1)) = 0.6
        _StrokeWarp ("Borde pincelado", Range(0, 0.3)) = 0.08
        _EdgeDarkening ("Borde de pigmento", Range(0, 0.5)) = 0.2
    }
    SubShader
    {
        Tags { "RenderType"="Transparent" "RenderPipeline"="UniversalPipeline" "Queue"="Transparent" }

        Pass
        {
            Blend SrcAlpha OneMinusSrcAlpha
            ZWrite Off
            Cull Off

            HLSLPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.0
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Lighting.hlsl"

            TEXTURE2D(_ShadingGradient);  SAMPLER(sampler_ShadingGradient);
            TEXTURE2D(_PainterlyGuide);   SAMPLER(sampler_PainterlyGuide);

            CBUFFER_START(UnityPerMaterial)
                float4 _Color;
                float _Progress, _Seed, _Wobble, _Gloss;
                float _PainterlySmoothness, _StrokeStrength, _StrokeWarp, _EdgeDarkening;
            CBUFFER_END

            struct Attributes { float4 positionOS : POSITION; float2 uv : TEXCOORD0; };
            struct Varyings  { float4 positionCS : SV_POSITION; float2 uv : TEXCOORD0; };

            Varyings vert(Attributes IN)
            {
                Varyings OUT;
                OUT.positionCS = TransformObjectToHClip(IN.positionOS.xyz);
                OUT.uv = IN.uv;
                return OUT;
            }

            float hash(float n) { return frac(sin(n * 12.9898 + _Seed * 78.233) * 43758.5453); }

            float smin(float a, float b, float k)
            {
                float h = saturate(0.5 + 0.5 * (b - a) / k);
                return lerp(b, a, h) - k * h * (1.0 - h);
            }

            float sdCapsule(float3 p, float3 a, float3 b, float r)
            {
                float3 pa = p - a, ba = b - a;
                float h = saturate(dot(pa, ba) / max(dot(ba, ba), 1e-5));
                return length(pa - ba * h) - r;
            }

            float de(float3 p)
            {
                float t = max(_Progress, 0.001);
                p.xy += _Wobble * sin(p.yx * 13.0 + _Seed);
                p.xy += _Wobble * 0.4 * sin(p.yx * 31.0 - _Seed);
                p.z *= 3.0;                                  // aplasta la mancha

                float d = length(p) - 0.45 * t;              // centro

                for (int i = 0; i < 14; i++)
                {
                    float ang = (i + hash(i) * 0.8) * 6.2831 / 14.0;
                    float dist = lerp(0.4, 0.92, hash(i + 20)) * t;
                    float r = lerp(0.03, 0.12, hash(i + 40)) * t;
                    float3 pos = float3(cos(ang), sin(ang), 0) * dist;

                    d = smin(d, length(p - pos) - r, 0.09);  // gota
                    if (i % 2 == 0)                          // chorro hacia la gota
                        d = smin(d, sdCapsule(p, 0, pos * 0.85, r * 0.35), 0.12);
                }
                return d / 3.0;
            }

            float3 calcNormal(float3 p)
            {
                float2 e = float2(0.003, 0);
                return normalize(float3(de(p + e.xyy) - de(p - e.xyy),
                                        de(p + e.yxy) - de(p - e.yxy),
                                        de(p + e.yyx) - de(p - e.yyx)));
            }

            half4 frag(Varyings IN) : SV_Target
            {
                // rayos paralelos, de frente al Quad
                float3 p = float3((IN.uv - 0.5) * 2.2, -0.5);
                bool hit = false;

                // las pinceladas deforman la silueta (una sola lectura por pixel)
                half2 g;
                g.x = SAMPLE_TEXTURE2D(_PainterlyGuide, sampler_PainterlyGuide, IN.uv).r;
                g.y = SAMPLE_TEXTURE2D(_PainterlyGuide, sampler_PainterlyGuide, IN.uv + 0.37).r;
                p.xy += (g - 0.5) * _StrokeWarp;

                [loop]
                for (int i = 0; i < 80; i++)
                {
                    float d = de(p);
                    if (d < 0.001) { hit = true; break; }
                    p.z += d * 0.8;
                    if (p.z > 0.3) break;
                }
                if (!hit) discard;

                float3 n = calcNormal(p);
                Light light = GetMainLight();
                float3 L = normalize(light.direction);
                float3 V = float3(0, 0, -1);

                half guide = lerp(0.5, g.x, _StrokeStrength);
                half sm = _PainterlySmoothness;
                half diff = smoothstep(guide - sm, guide + sm, saturate(dot(n, L) + 0.2));
                half3 ramp = SAMPLE_TEXTURE2D(_ShadingGradient, sampler_ShadingGradient, float2(diff, 0.5)).rgb;

                float spec = pow(saturate(dot(n, normalize(L + V))), 40.0);
                spec = smoothstep(guide - sm, guide + sm, spec) * _Gloss;

                half3 col = _Color.rgb * ramp * light.color;
                col *= lerp(0.75, 1.0, diff);                                       // dos tonos
                col *= 1.0 - (1.0 - saturate(-n.z)) * _EdgeDarkening * 2.0;         // borde
                col += _Color.rgb * SampleSH(n) * 0.3 + spec * light.color;

                return half4(col, _Color.a);
            }
            ENDHLSL
        }
    }
}