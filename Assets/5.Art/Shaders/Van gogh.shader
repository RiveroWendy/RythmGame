Shader "Skybox/NocheEstrellada"
{
    Properties
    {
        _Scale ("Escala del cielo", Range(0.3, 3)) = 1
        _TopColor ("Cielo arriba", Color) = (0.04, 0.06, 0.28, 1)
        _MidColor ("Cielo medio", Color) = (0.10, 0.20, 0.55, 1)
        _HorizonColor ("Horizonte", Color) = (0.30, 0.45, 0.68, 1)
        //_StrokeColor ("Pinceladas destacadas", Color) = (0.95, 0.82, 0.20, 1)
        uSwirlPower ("Fuerza de remolinos", Range(0, 1)) = 0.5
        uSpeed ("Velocidad", Range(0, 1)) = 0.3
        uAuroraShift ("Tono calido", Range(0, 1)) = 0
    }

    SubShader
    {
        Tags { "Queue"="Background" "RenderType"="Background" "PreviewType"="Skybox" }
        Cull Off ZWrite Off
        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #pragma target 3.0
            #include "UnityCG.cginc"

            float _Scale;

            struct v2f { float4 pos : SV_POSITION; float3 dir : TEXCOORD0; };

            v2f vert(float4 vertex : POSITION)
            {
                v2f o;
                o.pos = UnityObjectToClipPos(vertex);
                o.dir = vertex.xyz;   // en un skybox es la direccion de la mirada
                return o;
            }
            float uSwirlPower, uSpeed, uAuroraShift;
            float4 _TopColor, _MidColor, _HorizonColor;

            // el dibujo se calcula en gamma: asi los colores se ven como en el selector
            float3 elegido(float4 c)
            {
                #ifndef UNITY_COLORSPACE_GAMMA
                return LinearToGammaSpace(c.rgb);
                #else
                return c.rgb;
                #endif
            }

            float hash(float2 p) {
                return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
            }

            float vnoise(float2 p) {
                float2 i = floor(p);
                float2 f = frac(p);
                f = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(hash(i), hash(i + float2(1, 0)), f.x),
                            lerp(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
            }

            float fbm(float2 p) {
                float v = 0.0, a = 0.5, s = 1.0;
                for (int i = 0; i < 5; i++) {
                    v += a * vnoise(p * s);
                    s *= 2.1;
                    a *= 0.5;
                }
                return v;
            }

            float impastoTexture(float2 uv, float t) {
                float t1 = vnoise(uv * 25.0 + t * 0.12) * 0.4 + 0.6;
                float t2 = vnoise(uv * 50.0 - t * 0.08 + 1.7) * 0.25;
                float t3 = vnoise(uv * 8.0 + t * 0.05 + 3.1) * 0.35;
                return saturate(t1 + t2 + t3);
            }

            float3 oilPaint(float3 col, float2 uv, float t) {
                float bands = 8.0;
                float3 quantized = floor(col * bands) / bands;
                col = lerp(col, quantized, 0.35 + uSwirlPower * 0.2);

                float impasto = impastoTexture(uv, t);
                col = lerp(col - float3(0.03, 0.02, 0.04), col + float3(0.04, 0.03, 0.05), impasto);

                float b1 = vnoise(uv * 35.0 + float2(t * 0.06, 0.0));
                float b2 = vnoise(uv * 35.0 + float2(0.0, t * 0.06));
                col += float3(0.015, 0.01, 0.02) * smoothstep(0.3, 0.7, b1 * b2) * 0.3;

                col += (hash(uv * _ScreenParams.y + floor(t * 30.0)) - 0.5) * 0.035;
                return saturate(col);
            }

            float polarSpiral(float2 uv, float2 center, float power, float t, float dir) {
                float2 d = uv - center;
                float r = length(d);
                float a = atan2(d.y, d.x);
                float spiral = a * dir + r * (6.0 + power * 3.0) + t * 0.12 * dir;
                float band = tanh(sin(spiral * 5.0 + r * 18.0) * 3.0);
                float envelope = (1.0 - exp(-r * 12.0)) * exp(-r / (0.12 + power * 0.06));
                float brush = vnoise(uv * 30.0 + spiral * 2.0 + t * 0.1) * 0.3;
                return saturate(band * envelope * 0.8 + brush * 0.4);
            }

            void addVortex(float2 uv, float2 center, float strength, float radius, float dir,
                           float power, float t, inout float total) {
                float d = length(uv - center);
                float env = exp(-d / radius) * strength * (1.0 - exp(-d * 20.0));
                total += polarSpiral(uv, center, power, t, dir) * env;
            }

            float skyVortices(float2 uv, float power, float t) {
                float total = 0.0;
                addVortex(uv, float2(-0.10, 0.18), 1.00, 0.20,  1.00, power, t, total);
                addVortex(uv, float2( 0.20, 0.30), 0.70, 0.14, -0.85, power, t, total);
                addVortex(uv, float2(-0.30, 0.38), 0.55, 0.12,  1.10, power, t, total);
                addVortex(uv, float2( 0.02, 0.02), 0.45, 0.10, -0.90, power, t, total);
                addVortex(uv, float2( 0.30, 0.10), 0.35, 0.09, -0.70, power, t, total);
                float bg = fbm(uv * 1.8 + t * 0.04);
                return saturate(lerp(bg, total, 0.65 + power * 0.35));
            }

            float curvedBrush(float2 uv, float power, float t) {
                float2 c1 = float2(-0.10, 0.18);
                float2 d1 = uv - c1;
                float r1 = length(d1);
                float2 tangent = float2(-d1.y, d1.x) / (r1 + 0.001);
                float2 radial = d1 / (r1 + 0.001);
                float2 flowDir = normalize(tangent * 0.7 - radial * 0.35);

                float acc = 0.0, totalW = 0.0;
                for (int i = 0; i < 9; i++) {
                    float fi = i - 4;
                    float2 p = uv + flowDir * (fi * 0.01 * (1.0 + power * 2.5));
                    float2 dp = p - c1;
                    float rp = length(dp);
                    float2 tan2 = float2(-dp.y, dp.x) / (rp + 0.001);
                    p += tan2 * (exp(-rp * 4.0) * power * 0.7 * fi * 0.004);
                    float w = 1.0 - abs(fi) / 5.0;
                    acc += fbm(p * 2.8 + t * 0.1) * w;
                    totalW += w;
                }

                float banded = frac(acc / totalW * (10.0 + power * 6.0) + 0.5);
                float sharp = 0.3 + power * 0.3;
                return smoothstep(0.5 - sharp, 0.5 + sharp, banded);
            }

            float3 skyGradient(float h, float3 warm) {
                float3 c = lerp(elegido(_HorizonColor), elegido(_MidColor), smoothstep(-0.2, 0.3, h));
                c = lerp(c, elegido(_TopColor), smoothstep(0.3, 0.75, h));
                return c + warm;
            }

            float4 frag (v2f i) : SV_Target
            {
                float3 d = normalize(i.dir);
                // proyeccion hacia el frente (+Z), donde mira la camara
                float2 uv = d.xy / max(abs(d.z), 0.3) * _Scale;
                float t = _Time.y * (0.12 + uSpeed * 0.7);
                float power = uSwirlPower;

                float vortex = skyVortices(uv, power, t);
                float brush = curvedBrush(uv, power, t);
                float skyTex = lerp(vortex * 0.65 + brush * 0.35, brush, power * 0.4);
                skyTex = lerp(skyTex, curvedBrush(uv * 1.6, power * 1.3, t * 1.2), 0.2);

                float h = uv.y * 1.2 + 0.2;
                float3 grad = skyGradient(h, float3(uAuroraShift * 0.12, uAuroraShift * 0.04, 0.0));
                float3 light = grad * 1.15 + 0.02;
                float3 dark  = grad * 0.92;
                float3 col = lerp(dark, light, skyTex);

                float toque = smoothstep(0.65, 0.9, skyTex) * (0.15 + power * 0.35);
                float zone = saturate(1.0 - abs(h - 0.25) * 3.0);
                float3 trazo = elegido(_MidColor) * lerp(0.85, 1.0, vnoise(uv * 15.0 + t * 0.1));
                col = lerp(col, trazo, toque * zone * 0.35);

                col = oilPaint(col, uv, t);

                float vig = smoothstep(0.0, 1.0, 1.0 - length(uv * float2(1.0, 0.7)) * 0.5);
                col = saturate(col * (0.85 + vig * 0.15));

                #ifndef UNITY_COLORSPACE_GAMMA
                col = GammaToLinearSpace(col);   // mismos colores que en el original
                #endif

                return float4(col, 1.0);
            }
            ENDCG
        }
    }
}