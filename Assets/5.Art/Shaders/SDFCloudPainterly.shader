Shader "Custom/SDFCloudPainterly"
{
    Properties
    {
        _TopColor ("Nube luz", Color) = (0.90, 0.93, 0.96, 1)
        _MidColor ("Nube media", Color) = (0.50, 0.63, 0.84, 1)
        _HorizonColor ("Nube sombra", Color) = (0.22, 0.34, 0.62, 1)
        _SwirlScale ("Tamano de remolinos", Range(0.03, 0.3)) = 0.11
        uSwirlPower ("Fuerza de remolinos", Range(0, 1)) = 0.5
        uSpeed ("Velocidad", Range(0, 1)) = 0.3
        _Edge ("Borde pincelado", Range(0, 0.4)) = 0.15
    }

    SubShader
    {
        Tags { "RenderType"="Transparent" "Queue"="Transparent" }
        Blend SrcAlpha OneMinusSrcAlpha
        ZWrite Off
        Cull Off

        Pass
        {
            CGPROGRAM
            #pragma vertex vert_img
            #pragma fragment frag
            #pragma target 3.0
            #include "UnityCG.cginc"

            float4 _TopColor, _MidColor, _HorizonColor;
            float _SwirlScale, uSwirlPower, uSpeed, _Edge;

            float3 elegido(float4 c)
            {
                #ifndef UNITY_COLORSPACE_GAMMA
                return LinearToGammaSpace(c.rgb);
                #else
                return c.rgb;
                #endif
            }

            // ---------- Ruido y oleo (igual que el cielo) ----------
            float hash(float2 p) { return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }

            float vnoise(float2 p) {
                float2 i = floor(p), f = frac(p);
                f = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(hash(i), hash(i + float2(1, 0)), f.x),
                            lerp(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
            }

            float fbm(float2 p) {
                float v = 0.0, a = 0.5, s = 1.0;
                for (int i = 0; i < 5; i++) { v += a * vnoise(p * s); s *= 2.1; a *= 0.5; }
                return v;
            }

            void addVortex(float2 uv, float2 center, float strength, float radius, float dir,
                           float t, inout float total) {
                float2 d = uv - center;
                float r = length(d);
                float spiral = atan2(d.y, d.x) * dir + r * (6.0 + uSwirlPower * 3.0) + t * 0.12 * dir;
                float band = tanh(sin(spiral * 5.0 + r * 18.0) * 3.0);
                float envelope = (1.0 - exp(-r * 12.0)) * exp(-r / (0.12 + uSwirlPower * 0.06));
                float brush = vnoise(uv * 30.0 + spiral * 2.0 + t * 0.1) * 0.3;
                float s = saturate(band * envelope * 0.8 + brush * 0.4);
                total += s * exp(-r / radius) * strength * (1.0 - exp(-r * 20.0));
            }

            float3 oilPaint(float3 col, float2 uv, float t) {
                col = lerp(col, floor(col * 8.0) / 8.0, 0.35 + uSwirlPower * 0.2);
                float impasto = saturate(vnoise(uv * 25.0 + t * 0.12) * 0.4 + 0.6
                                       + vnoise(uv * 50.0 - t * 0.08) * 0.25
                                       + vnoise(uv * 8.0 + t * 0.05) * 0.35);
                col = lerp(col - 0.04, col + 0.04, impasto);
                col += (hash(uv * _ScreenParams.y + floor(t * 30.0)) - 0.5) * 0.035;
                return saturate(col);
            }

            // ---------- Nube (raymarching) ----------
            float smin(float a, float b, float k)
            {
                k *= 4.0;
                float h = max(k - abs(a - b), 0.0);
                return min(a, b) - h * h * 0.25 / k;
            }

            float de(float3 p)
            {
                // xyz = centro, w = radio
                float4 s[7] = {
                    float4(-2.45, 0.0, 0.0, 1.0),  float4(-0.52, 0.0, 0.0, 1.0),
                    float4(1.43, 0.0, 0.0, 1.0),   float4(0.55, 1.2, 0.0, 0.65),
                    float4(-3.88, -0.2, 0.0, 0.65), float4(-2.24, 1.01, 0.0, 0.65),
                    float4(-1.04, 1.56, 0.0, 0.65)
                };
                float d = 100.0;
                for (int i = 0; i < 7; i++)
                    d = smin(d, length(p - s[i].xyz) - s[i].w, 0.25);

                // contorno rugoso, como pinceladas
                float t = _Time.y * 0.15;
                d += (vnoise(p.xy * 3.5 + t) - 0.5) * _Edge
                   + (vnoise(p.xy * 9.0 - t) - 0.5) * _Edge * 0.4;
                return d * 0.5;
            }

            float3 calcNormal(float3 p)
            {
                float2 e = float2(0.03, 0.0);
                return normalize(float3(de(p + e.xyy) - de(p - e.xyy),
                                        de(p + e.yxy) - de(p - e.yxy),
                                        de(p + e.yyx) - de(p - e.yyx)));
            }

            float4 frag (v2f_img i) : SV_Target
            {
                float2 quv = i.uv - 0.5;
                quv.x *= _ScreenParams.x / _ScreenParams.y;

                float3 from = float3(0.0, -0.07, -10.0);
                float3 dir = normalize(float3(quv, 1.0));

                float td = 0.0;
                float3 p = from;
                bool hit = false;

                [loop]
                for (int k = 0; k < 100; k++)
                {
                    p = from + td * dir;
                    float d = de(p);
                    if (d < 0.002) { hit = true; break; }
                    td += d;
                    if (td > 20.0) break;
                }
                clip(hit ? 1 : -1);

                float3 n = calcNormal(p);
                float3 L = normalize(float3(0.6, 0.8, -0.6));
                float diff = saturate(dot(n, L) * 0.6 + 0.4);

                // remolinos pintados sobre la nube
                float t = _Time.y * (0.12 + uSpeed * 0.7);
                float2 uv = (p.xy - float2(-1.2, 0.5)) * _SwirlScale + float2(0.0, 0.18);

                float total = 0.0;
                addVortex(uv, float2(-0.10, 0.18), 1.00, 0.20,  1.00, t, total);
                addVortex(uv, float2( 0.20, 0.30), 0.70, 0.14, -0.85, t, total);
                addVortex(uv, float2(-0.30, 0.20), 0.60, 0.12,  1.10, t, total);
                addVortex(uv, float2( 0.02, 0.02), 0.55, 0.12, -0.90, t, total);
                addVortex(uv, float2( 0.28, 0.10), 0.50, 0.11, -0.70, t, total);
                float trazo = saturate(lerp(fbm(uv * 6.0 + t * 0.04), total, 0.6));
                float bandas = smoothstep(0.2, 0.8, frac(fbm(uv * 7.0 + t * 0.1) * 9.0));

                float luz = saturate(diff + (trazo - 0.4) * 0.6 + (bandas - 0.5) * 0.18);
                float3 col = lerp(elegido(_HorizonColor), elegido(_MidColor), smoothstep(0.1, 0.55, luz));
                col = lerp(col, elegido(_TopColor), smoothstep(0.55, 0.95, luz));
                col = oilPaint(col, uv, t);

                #ifndef UNITY_COLORSPACE_GAMMA
                col = GammaToLinearSpace(col);
                #endif

                return float4(col, 1.0);
            }
            ENDCG
        }
    }
}