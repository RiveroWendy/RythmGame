Shader "Custom/SprayBrush"
{
    Properties { _MainTex ("Lienzo", 2D) = "black" {} }
    SubShader
    {
        Cull Off ZWrite Off ZTest Always
        Pass
        {
            CGPROGRAM
            #pragma vertex vert_img
            #pragma fragment frag
            #include "UnityCG.cginc"

            sampler2D _MainTex;
            float4 _MainTex_TexelSize;
            float4 _From, _To, _Color;
            float _Radius, _Flow, _Seed;

            float hash(float2 p)
            {
                float3 p3 = frac(p.xyx * 0.1031);
                p3 += dot(p3, p3.yzx + 33.33);
                return frac((p3.x + p3.y) * p3.z);
            }

            float noise(float2 p)
            {
                float2 i = floor(p);
                float2 f = frac(p);
                f = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(hash(i), hash(i + float2(1, 0)), f.x),
                            lerp(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
            }

            float4 frag (v2f_img i) : SV_Target
            {
                float4 prev = tex2D(_MainTex, i.uv);
                float aspecto = _MainTex_TexelSize.z / _MainTex_TexelSize.w;
                float2 esc = float2(aspecto, 1);

                // distancia al segmento entre la posición anterior y la actual
                float2 p = i.uv * esc, a = _From.xy * esc, b = _To.xy * esc;
                float2 ab = b - a;
                float h = saturate(dot(p - a, ab) / max(dot(ab, ab), 1e-6));
                float d = length(p - a - ab * h) / _Radius;
                d += (noise(p * 40) - 0.5) * 0.5;          // borde irregular

                float2 pix = i.uv * _MainTex_TexelSize.zw;
                float nube = 1.0 - smoothstep(0.2, 1.2, d);
                float grano = lerp(0.3, 1.5, noise(pix * 0.45));

                // puntitos sueltos, más escasos lejos del centro
                float halo = 1.0 - smoothstep(0.8, 2.0, d);
                float punto = step(0.993, hash(floor(pix / 3.0) + _Seed)) * halo;

                float alfa = saturate(nube * grano * _Flow + punto * 0.6);
                float total = alfa + prev.a * (1.0 - alfa);
                float3 rgb = (_Color.rgb * alfa + prev.rgb * prev.a * (1.0 - alfa)) / max(total, 1e-4);

                return float4(rgb, total);
            }
            ENDCG
        }
    }
}
