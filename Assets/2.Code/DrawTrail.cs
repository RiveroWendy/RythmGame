using System.Collections;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.Rendering;

public class DrawTrail : MonoBehaviour
{
    public Camera camDibujo;      // la cámara ortográfica
    public float distancia = 5f;  // entre near y far de esa cámara
    public float anchoLinea = 0.05f;
    public float distanciaMinima = 0.02f;
    public Camera camLienzo;
    public RenderTexture lienzo;

    LineRenderer linea;
    Material material;
    int layerLienzo;
    int layerDibujo;
    //public RenderTexture lienzoTemp;
    //public Material materialMezcla;
    Transform contenedor;
    bool lienzoSucio;
    void MarcarSucio() => lienzoSucio = true;
    void Awake()
    {
        var lr = GetComponent<LineRenderer>();
        material = lr.sharedMaterial;
        layerDibujo = LayerMask.NameToLayer("Draw");
        layerLienzo = LayerMask.NameToLayer("Lienzo");

        camLienzo.enabled = false;
        LimpiarLienzo();
        contenedor = new GameObject("Trazos").transform;
    }

    void LimpiarLienzo()
    {
        if (contenedor != null)
            foreach (Transform t in contenedor) Destroy(t.gameObject);

        var prev = RenderTexture.active;
        RenderTexture.active = lienzo;
        GL.Clear(true, true, Color.clear);
        RenderTexture.active = prev;
    }
    void Gotear(LineRenderer l)
    {
       // var g = l.GetComponent<GoteoTrazo>();
        //if (g != null) g.Soltar(l, -camLienzo.transform.up, anchoLinea, MarcarSucio);
    }
    void LateUpdate()
    {
        if (lienzoSucio) { lienzoSucio = false; RenderizarLienzo(); }
        var mouse = Mouse.current;
        if (mouse == null) return;

        Vector3 pos = mouse.position.ReadValue();
        Vector3 pantalla = pos;
        pos.z = distancia;
        Vector3 mundo = camDibujo.ScreenToWorldPoint(pos);

        if(mouse.leftButton.wasPressedThisFrame && Beat.SingleHitRecently)
{
            IniciarLinea(mundo);
            StartCoroutine(EstamparYBorrar(linea));
            linea = null;      // para que no siga pintando al mover el mouse
            return;
        }

        if (!mouse.leftButton.isPressed)
        {
            // al soltar se termina el arrastre y se cierra el trazo
            if (BeatChain.Current != null) BeatChain.Current.Dragging = false;
            FinalizarLinea();
            return;
        }

        // Beat suelto golpeado con este clic: se pinta solo un punto
        if (mouse.leftButton.wasPressedThisFrame && Beat.SingleHitRecently)
        {
            IniciarLinea(mundo);
            FinalizarLinea();
            return;
        }

        if (!PuedeDibujar(pantalla))
        {
            FinalizarLinea();
            return;
        }

        if (linea == null)
        {
            IniciarLinea(mundo);
        }
        else
        {
            Vector3 ultimo = linea.GetPosition(linea.positionCount - 1);
            if ((mundo - ultimo).sqrMagnitude > distanciaMinima * distanciaMinima)
            {
                linea.positionCount++;
                linea.SetPosition(linea.positionCount - 1, mundo);
            }
        }
    }
    IEnumerator EstamparYBorrar(LineRenderer l)
    {
        yield return new WaitForSeconds(2f);
        if (l == null) yield break;

        l.gameObject.layer = layerLienzo;
        RenderizarLienzo();
    }
    bool PuedeDibujar(Vector3 posPantalla)
    {
        // Cadena en arrastre: se puede pintar el recorrido entre beats
        if (BeatChain.Current != null) return true;

        // Si no, solo cuando el cursor está sobre un beat
        Ray ray = Camera.main.ScreenPointToRay(posPantalla);

        if (Physics.Raycast(ray, out RaycastHit hit3D) && hit3D.collider.GetComponentInParent<Beat>() != null)
            return true;

        RaycastHit2D hit2D = Physics2D.GetRayIntersection(ray);
        return hit2D.collider != null && hit2D.collider.GetComponentInParent<Beat>() != null;
    }

    void IniciarLinea(Vector3 mundo)
    {
        
        var go = new GameObject("Trazo");
        go.transform.SetParent(contenedor);
        go.layer = layerDibujo;
        linea = go.AddComponent<LineRenderer>();
        //go.AddComponent<GoteoTrazo>();
        //linea.startColor = linea.endColor = new Color(1f, 0f, 0f, 1f);
        linea.sharedMaterial = material;
        linea.startWidth = linea.endWidth = anchoLinea;
        linea.useWorldSpace = true;
        linea.numCapVertices = 8;
        linea.numCornerVertices = 4;
        linea.positionCount = 2;
        //linea.GetComponent<GoteoTrazo>().Soltar(linea, -camDibujo.transform.up, anchoLinea);
        linea.SetPosition(0, mundo);
        linea.SetPosition(1, mundo + camDibujo.transform.right * 0.001f);
    }

    void FinalizarLinea()
    {
        if (linea == null) return;

        linea.gameObject.layer = layerLienzo;
        RenderizarLienzo();
        linea = null;      // sin Destroy: el trazo se queda en el lienzo
    }
    IEnumerator EstamparPunto(LineRenderer punto)
    {
        yield return new WaitForEndOfFrame();   // el punto ya existe y tiene bounds
        if (punto == null) yield break;

        punto.gameObject.layer = layerLienzo;
        RenderizarLienzo();
       // Destroy(punto.gameObject, 2f);
        Debug.Log("Estampando, layer=" + layerLienzo);
    }
    void RenderizarLienzo()
    {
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
}