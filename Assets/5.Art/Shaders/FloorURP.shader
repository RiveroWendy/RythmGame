Shader "Custom/FloorURP"
{
    Properties
    {
        _MainTex ("Texture", 2D) = "white" {}

        // Pinceladas
        _Color1 ("Paint Color 1", Color) = (0.10, 0.20, 0.45, 1)
        _Color2 ("Paint Color 2", Color) = (0.95, 0.75, 0.40, 1)
        _Scale ("Stroke Scale", Float) = 6
        _Stretch ("Stroke Stretch", Float) = 3
        _Bristles ("Bristles", Float) = 35
        _Speed ("Speed", Float) = 0.15
        _Relief ("Relief Strength", Float) = 40

        // Colorizado y distorsión
        _Color3 ("Shadow Tint", Color) = (0.2, 0.2, 0.3, 1)
        _Color4 ("Light Tint", Color) = (1, 0.9, 0.8, 1)
        _Distortion ("Distortion", Float) = 0.05
        _Amount ("Tint Amount", Range(0,1)) = 1
    }

    SubShader
    {
        Tags { "RenderType"="Opaque" }
        LOD 100

        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"   // ya define _Time, no la declares tú

            #define TWO_PI 6.28318530718

            struct appdata
            {
                float4 vertex : POSITION;
                float2 uv : TEXCOORD0;
            };

            struct v2f
            {
                float2 uv : TEXCOORD0;
                float4 vertex : SV_POSITION;
            };

            sampler2D _MainTex;
            float4 _MainTex_ST;

            float4 _Color1, _Color2, _Color3, _Color4;
            float _Scale, _Stretch, _Bristles, _Speed, _Relief;
            float _Distortion, _Amount;

            v2f vert (appdata v)
            {
                v2f o;
                o.vertex = UnityObjectToClipPos(v.vertex);
                o.uv = TRANSFORM_TEX(v.uv, _MainTex);
                return o;
            }

            // ---------- utilidades ----------
            float hash21(float2 p)
            {
                return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
            }

            float2 random2(float2 p)
            {
                return frac(sin(float2(dot(p, float2(127.1, 311.7)),
                                       dot(p, float2(269.5, 183.3)))) * 43758.5453);
            }

            float vnoise(float2 p)
            {
                float2 i = floor(p);
                float2 f = frac(p);
                f = f * f * (3.0 - 2.0 * f);
                float a = hash21(i);
                float b = hash21(i + float2(1.0, 0.0));
                float c = hash21(i + float2(0.0, 1.0));
                float d = hash21(i + float2(1.0, 1.0));
                return lerp(lerp(a, b, f.x), lerp(c, d, f.x), f.y);
            }

            // equivale al mat2(c,-s,s,c) * v de GLSL
            float2 rot2(float2 v, float a)
            {
                float c = cos(a);
                float s = sin(a);
                return float2(c * v.x + s * v.y, -s * v.x + c * v.y);
            }

            // x = altura, y = id de la celda, z = cerdas
            float3 strokes(float2 uv)
            {
                float t = _Time.y;

                // deformar el espacio -> bordes orgánicos
                uv += (float2(vnoise(uv * 3.0 + t * 0.05),
                              vnoise(uv * 3.0 + 17.0)) - 0.5) * 0.15;

                // estirar el espacio -> celdas alargadas
                float2 p = rot2(uv, 0.6) * _Scale;
                p.y *= _Stretch;

                float2 i_st = floor(p);
                float2 f_st = frac(p);

                float d1 = 8.0;
                float d2 = 8.0;
                float2 cellId = float2(0.0, 0.0);
                float2 localPos = float2(0.0, 0.0);

                [unroll]
                for (int j = -1; j <= 1; j++)
                {
                    [unroll]
                    for (int i = -1; i <= 1; i++)
                    {
                        float2 nb = float2(i, j);
                        float2 pt = random2(i_st + nb);
                        pt = 0.5 + 0.5 * sin(TWO_PI * pt + t * _Speed);
                        float2 diff = nb + pt - f_st;
                        float d = length(diff);
                        if (d < d1)
                        {
                            d2 = d1;
                            d1 = d;
                            cellId = i_st + nb;
                            localPos = -diff;
                        }
                        else if (d < d2)
                        {
                            d2 = d;
                        }
                    }
                }

                float id = hash21(cellId);
                float ang = (vnoise(cellId * 0.3) - 0.5) * 1.2 + (id - 0.5) * 0.4;
                float2 q = rot2(localPos, ang);

                float bristle = vnoise(float2(q.x * 2.0, q.y * _Bristles + id * 50.0));
                bristle = lerp(bristle, vnoise(float2(q.x * 6.0, q.y * _Bristles * 2.0)), 0.5);

                float edge = smoothstep(0.0, 0.25, d2 - d1);
                float height = edge * (0.6 + 0.4 * bristle);

                return float3(height, id, bristle);
            }

            // devuelve rgb = color de la pintura con relieve, a = altura
            float4 paint(float2 uv)
            {
                float eps = 0.002;

                float3 s = strokes(uv);
                float height = s.x;

                float gx = strokes(uv + float2(eps, 0.0)).x - height;
                float gy = strokes(uv + float2(0.0, eps)).x - height;

                float3 col = lerp(_Color1.rgb, _Color2.rgb, s.y);
                col *= 0.75 + 0.5 * s.z;

                float3 n = normalize(float3(-gx * _Relief, -gy * _Relief, 1.0));
                float light = dot(n, normalize(float3(-0.5, 0.6, 0.7)));
                col *= 0.7 + 0.5 * light;

                return float4(col, height);
            }

            // ---------- fragment ----------
            float4 frag (v2f i) : SV_Target
            {
                float2 uv = i.uv;

                // "Buffer A" calculado aquí mismo
                float4 pnt = paint(uv);

                // distorsión de la textura con la pintura
                float2 offset = (pnt.rg - 0.5) * _Distortion;
                float3 fint = tex2D(_MainTex, uv + offset).rgb;

                // colorizado (duotono)
                float lum = dot(fint, float3(0.299, 0.587, 0.114));
                float3 duo = lerp(_Color3.rgb, _Color4.rgb, lum);
                float3 fin = lerp(fint, fint * duo, _Amount);

                return float4(fin, 1.0);
            }
            ENDCG
        }
    }
}