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
    public Camera camDibujo;      // la cámara ortográfica
    public Camera camLienzo;
    public RenderTexture lienzo;

    [Header("Trazo")]
    public float distancia = 5f;  // entre near y far de camDibujo
    public float anchoLinea = 0.05f;
    public float distanciaMinima = 0.02f;
    public float retardoEstampado = 2f;

    [Header("Pool")]
    // Activar SOLO si camLienzo no limpia el lienzo en cada render
    public bool reciclarTrasEstampar = false;
    public int capacidadPool = 32;
    public int maximoEnPool = 128;

    Camera camPrincipal;
    Material material;
    Transform contenedor;
    UnityEngine.Pool.ObjectPool<LineRenderer> pool;
    readonly HashSet<LineRenderer> activos = new HashSet<LineRenderer>();
    LineRenderer linea;           // trazo que se está dibujando
    int layerLienzo, layerDibujo;
    bool lienzoSucio;

    void Awake()
    {
        camPrincipal = Camera.main;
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

    void OnDisable() => FinishLine();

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

        // Al soltar el botón se cierra el trazo
        if (!mouse.leftButton.isPressed && !mouse.leftButton.wasPressedThisFrame)
        {
            FinishLine();
            return;
        }

        Vector2 pantalla = mouse.position.ReadValue();
        Vector3 mundo = camDibujo.ScreenToWorldPoint(
            new Vector3(pantalla.x, pantalla.y, distancia));

        // Beat suelto: un punto que se estampa con retardo
        if (mouse.leftButton.wasPressedThisFrame && Beat.SingleHitRecently)
        {
            FinishLine();
            StartCoroutine(StampDelay(CreateDot(mundo)));
            return;
        }

        if (!mouse.leftButton.isPressed || !CanDraw(pantalla))
        {
            FinishLine();
            return;
        }

        if (linea == null) linea = CreateDot(mundo);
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
        l.numCapVertices = 8;
        l.numCornerVertices = 4;
        //go.AddComponent<GoteoTrazo>();
        return l;
    }

    void DisablingStroke(LineRenderer l)
    {
       // l.GetComponent<GoteoTrazo>().StopAllCoroutines();
        l.positionCount = 0;
        l.gameObject.SetActive(false);
    }

    void ReleaseLine(LineRenderer l)
    {
        // activos.Remove evita devolver dos veces el mismo trazo
        if (l != null && activos.Remove(l)) pool.Release(l);
    }

    // ---------- Trazos ----------

    LineRenderer CreateDot(Vector3 mundo)
    {
        var l = pool.Get();
        activos.Add(l);

        l.gameObject.layer = layerDibujo;
        l.startWidth = l.endWidth = anchoLinea;   // puede venir modificado
        l.positionCount = 2;
        l.SetPosition(0, mundo);
        l.SetPosition(1, mundo + camDibujo.transform.right * 0.001f);

        //l.GetComponent<GoteoTrazo>().Soltar(
        //    l, -camDibujo.transform.up, anchoLinea, MarcarSucio);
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

        StampLine(linea);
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

        // Si no, solo cuando el cursor está sobre un beat
        Ray ray = camPrincipal.ScreenPointToRay(pantalla);

        if (Physics.Raycast(ray, out RaycastHit hit3D) &&
            hit3D.collider.GetComponentInParent<Beat>() != null)
            return true;

        RaycastHit2D hit2D = Physics2D.GetRayIntersection(ray);
        return hit2D.collider != null &&
               hit2D.collider.GetComponentInParent<Beat>() != null;
    }
}
