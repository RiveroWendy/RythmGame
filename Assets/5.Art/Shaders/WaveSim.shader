Shader "Custom/WaveSim"
{
    Properties
    {
        _MainTex ("Estado", 2D) = "black" {}
    }
    SubShader
    {
        Cull Off ZWrite Off ZTest Always

        Pass
        {
            CGPROGRAM
            #pragma vertex vert_img
            #pragma fragment frag
            #include "UnityCG.cginc"

            sampler2D _MainTex;          // estado anterior: r = actual, g = anterior
            float4 _MainTex_TexelSize;   // x,y = 1/tamaño; z,w = tamaño
            float4 _Mouse;               // xy = posición UV, z = 1 si hay clic
            float _Radius;
            float _Damping;

            float4 frag (v2f_img i) : SV_Target
            {
                float2 uv = i.uv;
                float2 px = _MainTex_TexelSize.xy;
                float2 estado = tex2D(_MainTex, uv).rg;

                float vecinos = tex2D(_MainTex, uv + float2(px.x, 0)).r
                              + tex2D(_MainTex, uv - float2(px.x, 0)).r
                              + tex2D(_MainTex, uv + float2(0, px.y)).r
                              + tex2D(_MainTex, uv - float2(0, px.y)).r;

                float nueva = (vecinos / 2.0 - estado.g) * _Damping;

                float2 p = _Mouse.xy - uv;
                p.x *= _MainTex_TexelSize.z / _MainTex_TexelSize.w;
                float e = 1.0 - smoothstep(_Radius, _Radius * 1.1, length(p));
                nueva += e * 0.05 * _Mouse.z;

                return float4(nueva, estado.r, 0, 1);
            }
            ENDCG
        }
    }
}
