Shader "Custom/PainterlyText"
{
    Properties
    {
        _FaceColor ("Color de la letra", Color) = (0.95, 0.75, 0.25, 1)
        _FaceDilate ("Grosor", Range(-0.5, 0.5)) = 0.05
        _OutlineColor ("Color del outline", Color) = (0.12, 0.06, 0.2, 1)
        _OutlineWidth ("Ancho del outline", Range(0, 1)) = 0.35
        _BorderNoise ("Irregularidad del borde", Range(0, 0.3)) = 0.1
        _BrushScale ("Escala de la pincelada", Range(0.2, 5)) = 1.2
        _StrokeStrength ("Fuerza del trazo", Range(0, 1)) = 0.35
        _BordeOscuro ("Borde de pigmento", Range(0, 0.7)) = 0.25
        _Flores ("Flores de agua", Range(0, 1)) = 0.3
        _WaveAmp ("Fuerza de la onda", Range(0, 0.3)) = 0.06
        _WaveSpeed ("Velocidad de la onda", Range(0, 10)) = 2

        [HideInInspector] _MainTex ("Font Atlas", 2D) = "white" {}
        [HideInInspector] _GradientScale ("Gradient Scale", Float) = 10

        // TextMeshPro las lee para calcular el relleno de cada letra
        [HideInInspector] _WeightNormal ("Weight Normal", Float) = 0
        [HideInInspector] _WeightBold ("Weight Bold", Float) = 0.5
        [HideInInspector] _OutlineSoftness ("Outline Softness", Float) = 0
        [HideInInspector] _ScaleRatioA ("Scale Ratio A", Float) = 1
        [HideInInspector] _TextureWidth ("Texture Width", Float) = 512
        [HideInInspector] _TextureHeight ("Texture Height", Float) = 512
        [HideInInspector] _StencilComp ("Stencil Comparison", Float) = 8
        [HideInInspector] _Stencil ("Stencil ID", Float) = 0
        [HideInInspector] _StencilOp ("Stencil Operation", Float) = 0
        [HideInInspector] _StencilReadMask ("Stencil Read Mask", Float) = 255
        [HideInInspector] _StencilWriteMask ("Stencil Write Mask", Float) = 255
    }
    SubShader
    {
        Tags { "Queue"="Transparent" "RenderType"="Transparent" "IgnoreProjector"="True" }
        Cull Off ZWrite Off
        Blend SrcAlpha OneMinusSrcAlpha

        Stencil
        {
            Ref [_Stencil]
            Comp [_StencilComp]
            Pass [_StencilOp]
            ReadMask [_StencilReadMask]
            WriteMask [_StencilWriteMask]
        }

        Pass
        {
            CGPROGRAM
            #pragma vertex vert
            #pragma fragment frag
            #include "UnityCG.cginc"

            struct appdata { float4 vertex : POSITION; fixed4 color : COLOR; float4 uv : TEXCOORD0; };
            struct v2f { float4 pos : SV_POSITION; fixed4 color : COLOR; float2 uv : TEXCOORD0; };

            sampler2D _MainTex;
            float4 _MainTex_TexelSize;
            float4 _FaceColor, _OutlineColor;
            float _FaceDilate, _OutlineWidth, _BorderNoise, _BrushScale, _GradientScale;
            float _StrokeStrength, _BordeOscuro, _Flores, _WaveAmp, _WaveSpeed;

            v2f vert(appdata v)
            {
                v2f o;
                o.pos = UnityObjectToClipPos(v.vertex);
                o.color = v.color;
                o.uv = v.uv.xy;
                return o;
            }

            float hash(float2 p) { return frac(sin(dot(p, float2(127.1, 311.7))) * 43758.5453); }

            float noise(float2 p)
            {
                float2 i = floor(p), f = frac(p);
                f = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(hash(i), hash(i + float2(1, 0)), f.x),
                            lerp(hash(i + float2(0, 1)), hash(i + float2(1, 1)), f.x), f.y);
            }

            fixed4 frag(v2f i) : SV_Target
            {
                // coordenadas del atlas en unidades de "relleno" de la letra
                float2 p = i.uv * _MainTex_TexelSize.zw / _GradientScale;

                float2 wave = sin(p.yx * 2.0 + _Time.y * _WaveSpeed) * _WaveAmp;
                float2 uv = i.uv + wave * _GradientScale * _MainTex_TexelSize.xy;

                // campo de distancia: 0.5 es el borde original de la letra
                float d = tex2D(_MainTex, uv).a;
                float aa = max(fwidth(d), 0.001);
                d += (noise(p * 2.5 * _BrushScale) - 0.5) * _BorderNoise;

                float borde = 0.5 - _FaceDilate * 0.5;
                float exterior = max(borde - _OutlineWidth * 0.5, 0.06);

                float letra = smoothstep(borde - aa, borde + aa, d);
                float total = smoothstep(exterior - aa, exterior + aa, d);

                // pinceladas alargadas en dos tonos
                float trazo = noise(p * float2(1.0, 4.0) * _BrushScale);
                float3 face = _FaceColor.rgb * (1.0 + (smoothstep(0.3, 0.7, trazo) - 0.5) * _StrokeStrength);

                // pigmento acumulado en la orilla
                face *= 1.0 - (1.0 - smoothstep(borde, borde + 0.15, d)) * _BordeOscuro;

                // flores de agua
                float f = noise(p * 1.3 * _BrushScale + 17.0);
                float centro = smoothstep(0.55, 0.7, f) * _Flores;
                float anillo = (1.0 - smoothstep(0.0, 0.05, abs(f - 0.55))) * _Flores;
                face = lerp(face, float3(1, 1, 1), centro * 0.35);
                face *= 1.0 - anillo * 0.3;

                float3 outline = _OutlineColor.rgb * (0.85 + trazo * 0.3);
                float usaOutline = step(0.001, _OutlineWidth);
                float3 col = lerp(outline, face, max(letra, 1.0 - usaOutline));
                float alfa = lerp(letra * _FaceColor.a,
                                  total * lerp(_OutlineColor.a, _FaceColor.a, letra), usaOutline);

                return fixed4(col * i.color.rgb, alfa * i.color.a);
            }
            ENDCG
        }
    }
}