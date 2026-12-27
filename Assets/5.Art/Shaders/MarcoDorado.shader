Shader "Custom/MarcoDorado"
{
    Properties
    {
        _GoldDark ("Oro sombra", Color) = (0.36, 0.17, 0.02, 1)
        _GoldColor ("Oro medio", Color) = (0.85, 0.56, 0.12, 1)
        _GoldLight ("Oro luz", Color) = (1.0, 0.88, 0.48, 1)
        _InnerW ("Hueco: medio ancho", Range(1, 3.6)) = 3.3
        _InnerH ("Hueco: medio alto", Range(1, 3.6)) = 2.8
        _Relief ("Relieve tallado", Range(0, 1.5)) = 1
        _Brush ("Pincelada", Range(0, 0.6)) = 0.25
    }
    SubShader
    {
        Tags { "Queue"="Transparent" "RenderType"="Transparent" }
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

            float4 _GoldDark, _GoldColor, _GoldLight;
            float _InnerW, _InnerH, _Relief, _Brush;

            static const float ancho = 0.9;   // ancho del marco

            float hash(float2 p) { return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }

            float noise(float2 p)
            {
                float2 i = floor(p), f = frac(p);
                f = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(hash(i), hash(i + float2(1, 0)), f.x),
                            lerp(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
            }

            float smin(float a, float b, float k)
            {
                float h = saturate(0.5 + 0.5 * (b - a) / k);
                return lerp(b, a, h) - k * h * (1.0 - h);
            }

            // cordon redondo a una distancia c del hueco
            float cordon(float e, float c, float r)
            {
                return sqrt(max(0.0, 1.0 - pow((e - c) / r, 2.0)));
            }

            // aro (voluta) en el plano del marco
            float voluta(float3 p, float2 c, float R, float r)
            {
                return length(float2(length(p.xy - c) - R, p.z + 0.2)) - r;
            }

            float de(float3 p)
            {
                float2 q = abs(p.xy);
                float2 lado = q - float2(_InnerW, _InnerH);
                float e = max(lado.x, lado.y);                 // distancia desde el hueco
                float t = lado.x > lado.y ? p.y : p.x;         // recorrido a lo largo del lado

                // borde exterior ondulado
                float borde = ancho + (noise(float2(t * 2.3, 4.0)) - 0.5) * 0.35 * _Relief
                            + 0.07 * abs(sin(t * 5.0));

                // molduras lisas interiores
                float h = 0.12 + e * 0.12
                        + 0.10 * cordon(e, 0.06, 0.06)
                        + 0.07 * cordon(e, 0.26, 0.05)
                        + 0.16 * cordon(e, 0.45, 0.08);

                // franja tallada: ruido retorcido que forma hojas y rizos
                float2 w = p.xy * 3.2;
                w += 1.8 * float2(noise(w), noise(w + 7.3));
                float rizos = abs(sin(noise(w) * 9.0));
                float talla = smoothstep(0.48, 0.62, e);
                h += talla * _Relief * (0.22 * rizos + 0.1 * noise(p.xy * 9.0) - 0.06);

                float silueta = max(-e, e - borde);
                float d = max(silueta, -p.z - h);
                d = max(d, p.z);                               // tapa trasera

                // volutas en las cuatro esquinas
                float3 pm = float3(q, p.z);
                float2 esquina = float2(_InnerW, _InnerH) + ancho;
                float v = voluta(pm, esquina + float2(0.02, 0.02), 0.2, 0.09);
                v = min(v, voluta(pm, esquina + float2(0.27, 0.27), 0.11, 0.065));
                v = min(v, voluta(pm, esquina + float2(-0.45, 0.04), 0.16, 0.07));
                v = min(v, voluta(pm, esquina + float2(0.04, -0.45), 0.16, 0.07));
                d = smin(d, v, 0.15);

                // remate superior
                float3 c = p - float3(0.0, _InnerH + ancho, -0.15);
                float cresta = (length(c / float3(1.3, 0.48, 0.28)) - 1.0) * 0.28;
                cresta += 0.05 * _Relief * sin(c.x * 11.0 + c.y * 14.0);
                float3 cm = float3(abs(c.x), c.y, c.z + 0.15);
                cresta = smin(cresta, voluta(cm, float2(1.35, 0.02), 0.2, 0.08), 0.15);
                return smin(d, cresta, 0.12);
            }

            float3 calcNormal(float3 p)
            {
                float2 e = float2(0.006, 0);
                return normalize(float3(de(p + e.xyy) - de(p - e.xyy),
                                        de(p + e.yxy) - de(p - e.yxy),
                                        de(p + e.yyx) - de(p - e.yyx)));
            }

            float4 frag (v2f_img i) : SV_Target
            {
                // rayos paralelos: el hueco queda exacto para poner el cuadro
                float3 p = float3((i.uv - 0.5) * 10.0, -0.9);
                bool hit = false;

                [loop]
                for (int k = 0; k < 90; k++)
                {
                    float d = de(p);
                    if (d < 0.003) { hit = true; break; }
                    p.z += d * 0.45;
                    if (p.z > 0.05) break;
                }
                clip(hit ? 1 : -1);

                float3 n = calcNormal(p);
                float3 L = normalize(float3(-0.45, 0.65, -0.6));
                float3 V = float3(0, 0, -1);

                // manchas alargadas, como trazos de oleo
                float trazo = noise(p.xy * float2(6.0, 18.0)) - 0.5;
                float luz = saturate(dot(n, L) * 0.65 + 0.35 + trazo * _Brush);

                float3 col = lerp(_GoldDark.rgb, _GoldColor.rgb, smoothstep(0.1, 0.6, luz));
                col = lerp(col, _GoldLight.rgb, smoothstep(0.65, 0.95, luz));
                col *= lerp(0.7, 1.05, saturate(-p.z * 2.5));          // huecos mas oscuros
                col += _GoldLight.rgb * pow(saturate(dot(n, normalize(L + V))), 30.0) * 0.7;

                return float4(saturate(col), 1.0);
            }
            ENDCG
        }
    }
}
