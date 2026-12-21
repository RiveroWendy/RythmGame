Shader "Custom/CameraWatercolor"
{
    Properties
    {
        _Distorsion ("Distorsion (pixeles)", Range(0, 30)) = 8
        _Escala ("Escala de las manchas", Range(1, 40)) = 12
        _Difuminado ("Difuminado (pixeles)", Range(0, 8)) = 3
        _Bordes ("Bordes oscuros", Range(0, 3)) = 1
        _Papel ("Textura de papel", Range(0, 0.5)) = 0.15
        _Velocidad ("Velocidad", Range(0, 2)) = 0
        _Tinte ("Color del tinte", Color) = (1, 0.75, 0.55, 1)
        _Intensidad ("Intensidad del tinte", Range(0, 1)) = 0.35
        _Saturacion ("Saturacion", Range(0, 2)) = 1.2
    }

    SubShader
    {
        Tags { "RenderPipeline" = "UniversalPipeline" }
        ZWrite Off ZTest Always Cull Off

        Pass
        {
            Name "CameraWatercolor"

            HLSLPROGRAM
            #pragma vertex Vert
            #pragma fragment Frag

            #include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
            #include "Packages/com.unity.render-pipelines.core/Runtime/Utilities/Blit.hlsl"

            float _Distorsion, _Escala, _Difuminado, _Bordes, _Papel, _Velocidad;
            float4 _Tinte;
            float _Intensidad, _Saturacion;

            float Hash(float2 p)
            {
                p = frac(p * float2(123.34, 456.21));
                p += dot(p, p + 45.32);
                return frac(p.x * p.y);
            }

            float Ruido(float2 p)
            {
                float2 i = floor(p);
                float2 f = frac(p);
                f = f * f * (3.0 - 2.0 * f);
                return lerp(lerp(Hash(i), Hash(i + float2(1, 0)), f.x),
                            lerp(Hash(i + float2(0, 1)), Hash(i + float2(1, 1)), f.x), f.y);
            }

            float3 Color(float2 uv)
            {
                return SAMPLE_TEXTURE2D_X(_BlitTexture, sampler_LinearClamp, uv).rgb;
            }

            float4 Frag(Varyings input) : SV_Target
            {
                UNITY_SETUP_STEREO_EYE_INDEX_POST_VERTEX(input);

                float2 uv = input.texcoord;
                float2 px = 1.0 / _ScreenParams.xy;
                float2 aspecto = float2(_ScreenParams.x / _ScreenParams.y, 1);
                float2 p = uv * aspecto * _Escala + _Time.y * _Velocidad;

                // Distorsion: manchas grandes mas un temblor fino
                float2 grande = float2(Ruido(p), Ruido(p + 17.3)) - 0.5;
                float2 fino = float2(Ruido(p * 6), Ruido(p * 6 + 41.7)) - 0.5;
                uv += (grande + fino * 0.4) * _Distorsion * px * 2;

                // Difuminado en circulo, como pigmento que se expande
                float3 centro = Color(uv);
                float3 suma = centro;
                for (int i = 0; i < 8; i++)
                {
                    float a = i * 0.785398;
                    suma += Color(uv + float2(cos(a), sin(a)) * px * _Difuminado);
                }
                float3 col = suma / 9.0;

                // El pigmento se acumula en los bordes
                float borde = length(centro - col);
                col *= 1.0 - saturate(borde * _Bordes * 2);

                // Saturacion y tinte
                float gris = dot(col, float3(0.2126, 0.7152, 0.0722));
                col = max(lerp(gris.xxx, col, _Saturacion), 0);
                col = lerp(col, col * _Tinte.rgb, _Intensidad);

                // Densidad irregular y grano de papel
                col = lerp(col, col * col, (Ruido(p * 2) - 0.5) * 0.5);
                float grano = Ruido(uv * _ScreenParams.xy * 0.35);
                col *= 1.0 - grano * _Papel;

                return float4(saturate(col), 1);
            }
            ENDHLSL
        }
    }
}