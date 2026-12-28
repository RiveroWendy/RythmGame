Shader "Custom/TreeRaymarching"
{
    Properties
    {
        _Aspect ("Aspecto (ancho / alto)", Float) = 1
        _TrunkColor ("Color del tronco", Color) = (0.35, 0.2, 0.1, 1)
        _LeafColor ("Color de las hojas", Color) = (0.18, 0.55, 0.15, 1)
    }

    SubShader
    {
        Tags { "Queue"="AlphaTest" "RenderType"="TransparentCutout" }
        LOD 100

        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.0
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

            float _Aspect;
            float4 _TrunkColor;
            float4 _LeafColor;

            static const float det = 0.002;
            static const float maxdist = 100.0;
            static const int maxsteps = 150;
            static const int niveles = 6;          // 2^6 = 64 puntas

            static float3 objcol = float3(0, 0, 0);

            v2f vert (appdata v)
            {
                v2f o;
                o.vertex = UnityObjectToClipPos(v.vertex);
                o.uv = v.uv;
                return o;
            }

            // Se usa como mul(rotate2d(a), v)
            float2x2 rotate2d(float a)
            {
                return float2x2(cos(a), -sin(a),
                                sin(a),  cos(a));
            }

            float opSmoothUnion(float a, float b, float k)
            {
                k *= 4.0;
                float h = max(k - abs(a - b), 0.0);
                return min(a, b) - h*h*0.25/k;
            }

            // Cono redondeado vertical: radio r1 abajo y r2 arriba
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

            float de(float3 p)
            {
                float3 q = p - float3(1.6, -2.5, 0.0);   // posicion del arbol
                float len = 3.0;                         // largo del tronco
                float rad = 0.45;                        // radio del tronco

                float madera = sdRoundCone(q, rad, rad*0.7, len);

                for (int i = 0; i < niveles; i++)
                {
                    q.y -= len;                              // ir a la punta
                    q.xz = mul(rotate2d(1.7), q.xz);         // girar (3D)
                    q.x = abs(q.x);                          // espejo
                    float viento = 0.03 * sin(_Time.y*1.5 + i);
                    q.xy = mul(rotate2d(0.6 + viento), q.xy); // inclinar
                    len *= 0.8;
                    rad *= 0.7;

                    float rama = sdRoundCone(q, rad, rad*0.7, len);
                    madera = opSmoothUnion(madera, rama, rad*0.15);
                }

                q.y -= len;                              // punta final
                float hojas = length(q) - 0.3;

                objcol = (hojas < madera) ? _LeafColor.rgb : _TrunkColor.rgb;

                return min(madera, hojas) * 0.8;
            }

            float3 calcNormal(float3 p)
            {
                float2 e = float2(0.0, det);
                return normalize(float3(de(p + e.yxx), de(p + e.xyx), de(p + e.xxy)) - de(p));
            }

            float3 shade(float3 p)
            {
                float3 lightdir = normalize(float3(1.5, 1.0, -1.0));
                de(p);
                float3 col = objcol;              // guardar antes de la normal
                #ifndef UNITY_COLORSPACE_GAMMA
                col = LinearToGammaSpace(col);    // el color se vera como en el selector
                #endif
                float3 n = calcNormal(p);
                float diff = max(0.0, dot(lightdir, n));
                return col * (0.25 + diff);
            }

            float4 march(float3 from, float3 dir)
            {
                float td = 0.0;

                [loop]
                for (int i = 0; i < maxsteps; i++)
                {
                    float3 p = from + td * dir;
                    float d = de(p);
                    if (d < det) return float4(shade(p - dir*det), 1);
                    if (td > maxdist) break;
                    td += d;
                }

                return float4(0, 0, 0, 0);        // no toco nada: transparente
            }

            fixed4 frag (v2f i) : SV_Target
            {
                float2 uv = i.uv - 0.5;
                uv.x *= _Aspect;

                float3 from = float3(5.481, 5.967, -19.607);
                float3 dir = normalize(float3(uv, 1.0));
                dir.yz = mul(rotate2d(0.224), dir.yz);
                dir.xz = mul(rotate2d(0.196), dir.xz);

                float4 col = march(from, dir);
                clip(col.a - 0.5);                // descarta el fondo

                #ifndef UNITY_COLORSPACE_GAMMA
                col.rgb = GammaToLinearSpace(col.rgb); // mismos colores en proyecto Linear
                #endif

                return col;
            }
            ENDCG
        }
    }
}