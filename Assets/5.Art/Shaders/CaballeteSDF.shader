Shader "Custom/CaballeteSDF"
{
    Properties
    {
        _MainTex ("Texture", 2D) = "white" {}
        [HDR] _Color ("Color del caballete", Color) = (0, 0.9608, 0.8314, 1)
    }

    SubShader
    {
        Tags { "Queue"="Transparent" "RenderType"="Transparent" "IgnoreProjector"="True" }
        LOD 100

        Pass
        {
            Blend SrcAlpha OneMinusSrcAlpha
            ZWrite Off
            Cull Off

            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"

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
            float4 _Color;

            v2f vert (appdata v)
            {
                v2f o;
                o.vertex = UnityObjectToClipPos(v.vertex);
                o.uv = TRANSFORM_TEX(v.uv, _MainTex);
                return o;
            }

            // ================= IQ-SDF ENGINE =================
            static const float det = 0.001;
            static const float maxdist = 100.0;
            static const int maxsteps = 100;

            static float3 objcol = float3(0, 0, 0);

            float sdCappedCylinder(float3 p, float h, float r)
            {
                float2 d = abs(float2(length(p.xz), p.y)) - float2(r, h);
                return min(max(d.x, d.y), 0.0) + length(max(d, 0.0));
            }

            float opSmoothUnion(float a, float b, float k)
            {
                k *= 4.0;
                float h = max(k - abs(a - b), 0.0);
                return min(a, b) - h * h * 0.25 / k;
            }

            float2x2 rotate2d(float a)
            {
                float c = cos(a), s = sin(a);
                return float2x2(c, -s,
                                s,  c);
            }

            float de(float3 p)
            {
                // Color controlado desde el material
                float3 col = _Color.rgb;

                // 1
                float3 p1 = p - float3(-1.58, 0.45, 0.0);
                p1.xz = mul(rotate2d(45.0), p1.xz);
                p1.yz = mul(rotate2d(9.0), p1.yz);
                float d = sdCappedCylinder(p1, 2.45, 0.1);
                objcol = col;

                // 2
                float3 p2 = p - float3(1.09, 0.45, 0.0);
                p2.xz = mul(rotate2d(30.35), p2.xz);
                p2.yz = mul(rotate2d(9.0), p2.yz);
                float geo2 = sdCappedCylinder(p2, 2.45, 0.1);
                d = opSmoothUnion(d, geo2, 0.25);

                // 3
                float3 p3 = p - float3(-0.31, 2.45, 0.0);
                float geo3 = sdCappedCylinder(p3, 2.95, 0.1);
                d = opSmoothUnion(d, geo3, 0.25);

                // 4
                float3 p4 = p - float3(-0.39, -0.23, 0.0);
                p4.yz = mul(rotate2d(-0.38), p4.yz);
                p4.xy = mul(rotate2d(1.5), p4.xy);
                p4 /= 1.05;
                float geo4 = sdCappedCylinder(p4, 2.35, 0.1) * 1.05;
                d = opSmoothUnion(d, geo4, 0.05);

                // 5
                float3 p5 = p - float3(-0.4, 0.2, 1.0);
                p5.yz = mul(rotate2d(-2.8), p5.yz);
                p5 /= 1.05;
                float geo5 = sdCappedCylinder(p5, 2.35, 0.1) * 1.05;
                d = opSmoothUnion(d, geo5, 0.05);

                return d * 0.6;
            }

            float3 calcNormal(float3 p)
            {
                float2 e = float2(0.0, det);
                return normalize(float3(de(p + e.yxx), de(p + e.xyx), de(p + e.xxy)) - de(p));
            }

            float3 shade(float3 p, float3 dir)
            {
                float3 lightdir = normalize(float3(1.5, 1.0, -1.0));
                float3 n = calcNormal(p);
                float3 col = objcol;
                float diff = max(0.0, dot(lightdir, n));
                float3 refl = reflect(dir, n);
                float spec = pow(max(0.0, dot(lightdir, refl)), 20.0);
                float amb = 0.1;
                return col * (amb + diff) + spec * 0.7;
            }

            float4 march(float3 from, float3 dir)
            {
                float d = 1.0, td = 0.0;
                float3 p = from;

                for (int i = 0; i < maxsteps; i++)
                {
                    p = from + td * dir;
                    d = de(p);
                    if (d < det || td > maxdist) break;
                    td += d;
                }

                if (d < det)
                {
                    p -= dir * det;
                    return float4(shade(p, dir), 1.0);   // golpe: opaco
                }
                return float4(0, 0, 0, 0);               // fallo: transparente
            }

            fixed4 frag (v2f i) : SV_Target
            {
                float2 resolution = _ScreenParams.xy;
                float2 uv = i.uv - 0.5;
                uv.x *= resolution.x / resolution.y;

                float3 from = float3(5.481, 5.967, -19.607);
                float3 dir = normalize(float3(uv, 1.0));
                dir.yz = mul(rotate2d(0.224), dir.yz);
                dir.xz = mul(rotate2d(0.196), dir.xz);

                float4 col = march(from, dir);
                col.a *= _Color.a;   // el alpha del color controla la opacidad total
                return fixed4(col);
            }
            ENDCG
        }
    }
}