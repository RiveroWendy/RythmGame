using System.Collections;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.Pool;
using UnityEngine.Rendering;


[RequireComponent(typeof(LineRenderer))]
public class DrawStroke : MonoBehaviour
{
    [Header("Cámaras y lienzo")]
    public Camera camDibujo;      
    public Camera camLienzo;
    public RenderTexture lienzo;

    [Header("Trazo")]
    public float distancia = 5f;  
    public float anchoLinea = 0.05f;
    public float distanciaMinima = 0.02f;
    public float retardoEstampado = 2f;

    [Header("Punto (clic)")]
    public float tamanoPunto = 3f;   

    [Header("Precisión")]
    public float umbralPreciso = 70f;
    public float umbralFluido = 35f;
    

    (float, bool)? golpe;          
    float precisionActual = 100f;

    [Header("Pool")]
    public bool reciclarTrasEstampar = false;
    public int capacidadPool = 32;
    public int maximoEnPool = 128;

    Camera camPrincipal;
    Material material;
    Transform contenedor;
    UnityEngine.Pool.ObjectPool<LineRenderer> pool;
    readonly HashSet<LineRenderer> activos = new HashSet<LineRenderer>();
    LineRenderer linea;          
    int layerLienzo, layerDibujo;
    bool lienzoSucio;

    MaterialPropertyBlock bloque; 
    Color colorActual;
    float tono;

    public void CambiarColor()
    {
        tono = Mathf.Repeat(tono + Random.Range(0.2f, 0.8f), 1f);
        colorActual = Color.HSVToRGB(tono, Random.Range(0.25f, 0.45f), Random.Range(0.92f, 1f));
    }

    void Awake()
    {
        camPrincipal = Camera.main;
        bloque = new MaterialPropertyBlock();
        tono = Random.value;
        CambiarColor();
        material = GetComponent<LineRenderer>().sharedMaterial;
        layerDibujo = LayerMask.NameToLayer("Draw");
        layerLienzo = LayerMask.NameToLayer("Lienzo");
        contenedor = new GameObject("Trazos").transform;

        pool = new UnityEngine.Pool.ObjectPool<LineRenderer>(
            createFunc: CreateStroke,
            actionOnGet: l => l.gameObject.SetActive(true),
            actionOnRelease: DisablingStroke,
            actionOnDestroy: l => { if (l != null) Destroy(l.gameObject); },
            defaultCapacity: capacidadPool,
            maxSize: maximoEnPool);

        camLienzo.enabled = false;
        CleanCanvas();
    }

    void OnEnable() => Beat.Golpe += AlGolpear;

    void OnDisable()
    {
        Beat.Golpe -= AlGolpear;
        FinishLine();
    }

    void AlGolpear(float precision, bool suelto) => golpe = (precision, suelto);

    void OnDestroy()
    {
        pool?.Dispose();
        if (contenedor != null) Destroy(contenedor.gameObject);
    }

    void LateUpdate()
    {
        if (lienzoSucio) RenderCanvas();

        var mouse = Mouse.current;
        if (mouse == null) return;

        Vector2 pantalla = mouse.position.ReadValue();
        Vector3 mundo = camDibujo.ScreenToWorldPoint(
            new Vector3(pantalla.x, pantalla.y, distancia));

        // Cada golpe deja una mancha según su precisión
        if (golpe.HasValue)
        {
            var (precision, suelto) = golpe.Value;
            golpe = null;
            FinishLine();
            precisionActual = precision;
            if (suelto) StampLine(CreateDot(mundo));
            if (suelto) return;
        }

        // Al soltar termina el arrastre y se cierra el trazo
        if (!mouse.leftButton.isPressed)
        {
            if (BeatChain.Current != null) BeatChain.Current.Dragging = false;
            FinishLine();
            return;
        }

        if (!mouse.leftButton.isPressed || !CanDraw(pantalla))
        {
            FinishLine();
            return;
        }

        if (linea == null) linea = StartLine(mundo);
        else AddDot(mundo);
    }

    // ---------- Pool ----------

    LineRenderer CreateStroke()
    {
        var go = new GameObject("Trazo");
        go.transform.SetParent(contenedor);

        var l = go.AddComponent<LineRenderer>();
        l.sharedMaterial = material;
        l.useWorldSpace = true;
        //go.AddComponent<GoteoTrazo>();
        return l;
    }

    void DisablingStroke(LineRenderer l)
    {
        l.positionCount = 0;
        l.gameObject.SetActive(false);
    }

    void ReleaseLine(LineRenderer l)
    {
        if (l != null && activos.Remove(l)) pool.Release(l);
    }

    // ---------- Trazos ----------

    LineRenderer GetLine()
    {
        var l = pool.Get();
        activos.Add(l);
        l.gameObject.layer = layerDibujo;

        AplicarAspecto(l);   
        return l;
    }

    // Preciso = poca agua, Fluido = media, Desborde = mucha
    void AplicarAspecto(LineRenderer l)
    {
        Color color = colorActual;
        float suavidad = 0.015f, anchoBorde = 0.08f, borde = 0.45f;
        float ruido = 0.06f, flores = 0f;

        if (precisionActual < umbralFluido)          
        {
            float gris = color.grayscale;
            color = Color.Lerp(color, new Color(gris, gris, gris), 0.6f);
            color = Color.Lerp(color, Color.white, 0.1f);   
            color.a = 0.45f;
            suavidad = 0.18f; borde = 0.1f; ruido = 0.2f; flores = 1f;
        }
        else if (precisionActual < umbralPreciso)   
        {
            color = Color.Lerp(color, Color.white, 0.1f);   
            color.a = 0.75f;
            suavidad = 0.14f; borde = 0.05f; ruido = 0.1f; flores = 0.2f;
        }

        bloque.SetColor("_Color", color);
        bloque.SetFloat("_Suavidad", suavidad);
        bloque.SetFloat("_BorderWidth", anchoBorde);
        bloque.SetFloat("_BordeOscuro", borde);
        bloque.SetFloat("_BorderNoise", ruido);
        bloque.SetFloat("_Flores", flores);
        bloque.SetFloat("_Semilla", Random.Range(0f, 50f));
        l.SetPropertyBlock(bloque);
    }

    // La mancha se expande cuanta más agua tiene
    float EscalaPorAgua() =>
        precisionActual >= umbralPreciso ? 1f :
        precisionActual >= umbralFluido ? 1.4f : 2f;

    LineRenderer StartLine(Vector3 mundo)
    {
        var l = GetLine();

        // la línea puede venir del pool usada como mancha: se restaura todo
        l.numCapVertices = 8;
        l.numCornerVertices = 4;
        l.widthCurve = AnimationCurve.Constant(0f, 1f, 1f);
        l.widthMultiplier = anchoLinea;
        l.positionCount = 1;
        l.SetPosition(0, mundo);

        return l;
    }

    LineRenderer CreateDot(Vector3 centro)
    {
        const int puntos = 16;
        var l = GetLine();
        float diametro = anchoLinea * tamanoPunto * EscalaPorAgua();

        float angulo = Random.Range(0f, Mathf.PI * 2f);   // cada mancha gira distinto
        Vector3 eje = camDibujo.transform.right * Mathf.Cos(angulo)
                    + camDibujo.transform.up * Mathf.Sin(angulo);

        l.numCapVertices = 0;
        l.numCornerVertices = 0;
        l.positionCount = puntos;

        var curva = new AnimationCurve();
        for (int i = 0; i < puntos; i++)
        {
            float t = i / (puntos - 1f);
            float x = t * 2f - 1f;                         // de -1 a 1
            l.SetPosition(i, centro + eje * (x * diametro * 0.5f));

            float circulo = Mathf.Sqrt(Mathf.Max(0f, 1f - x * x));
            curva.AddKey(t, circulo * Random.Range(0.8f, 1.2f));
        }

        l.widthCurve = curva;
        l.widthMultiplier = diametro;
        return l;
    }

    void AddDot(Vector3 mundo)
    {
        Vector3 ultimo = linea.GetPosition(linea.positionCount - 1);
        if ((mundo - ultimo).sqrMagnitude <= distanciaMinima * distanciaMinima) return;

        linea.positionCount++;
        linea.SetPosition(linea.positionCount - 1, mundo);
    }

    void FinishLine()
    {
        if (linea == null) return;

        if (linea.positionCount > 1) StampLine(linea);
        else ReleaseLine(linea);
        linea = null;
    }

    IEnumerator StampDelay(LineRenderer l)
    {
        yield return new WaitForSeconds(retardoEstampado);
        if (l != null) StampLine(l);
    }

    // ---------- Lienzo ----------

    void StampLine(LineRenderer l)
    {
        l.gameObject.layer = layerLienzo;
        RenderCanvas();
        if (reciclarTrasEstampar) ReleaseLine(l);
    }

    public void CleanCanvas()
    {
        StopAllCoroutines();   // cancela estampados pendientes
        linea = null;
        lienzoSucio = false;

        foreach (var l in new List<LineRenderer>(activos)) ReleaseLine(l);

        var previo = RenderTexture.active;
        RenderTexture.active = lienzo;
        GL.Clear(true, true, Color.clear);
        RenderTexture.active = previo;
    }

    void MarcarSucio() => lienzoSucio = true;

    void RenderCanvas()
    {
        lienzoSucio = false;

        var request = new RenderPipeline.StandardRequest();
        if (RenderPipeline.SupportsRenderRequest(camLienzo, request))
        {
            request.destination = lienzo;
            RenderPipeline.SubmitRenderRequest(camLienzo, request);
        }
        else
        {
            camLienzo.Render();
        }
    }

    bool CanDraw(Vector2 pantalla)
    {
        // Cadena en arrastre: se puede pintar el recorrido entre beats
        if (BeatChain.Current != null) return true;

        Ray ray = camPrincipal.ScreenPointToRay(pantalla);

        if (Physics.Raycast(ray, out RaycastHit hit3D) &&
            hit3D.collider.GetComponentInParent<Beat>() != null)
            return true;

        RaycastHit2D hit2D = Physics2D.GetRayIntersection(ray);
        return hit2D.collider != null &&
               hit2D.collider.GetComponentInParent<Beat>() != null;
    }
}