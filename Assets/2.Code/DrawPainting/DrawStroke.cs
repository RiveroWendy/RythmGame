using System.Collections.Generic;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.Pool;
using UnityEngine.Rendering;
using UnityEngine.Serialization;

[RequireComponent(typeof(LineRenderer))]
public class DrawStroke : MonoBehaviour
{
    [Header("Cámaras y lienzo")]
    [SerializeField, FormerlySerializedAs("camDrawing")] private Camera _drawingCamera;
    [SerializeField, FormerlySerializedAs("camCanvas")] private Camera _canvasCamera;
    [SerializeField, FormerlySerializedAs("canvas")] private RenderTexture _canvasTexture;

    [Header("Trazo")]
    [SerializeField, FormerlySerializedAs("distancia")] private float _depth = 5f;
    [SerializeField, FormerlySerializedAs("anchoLinea")] private float _lineWidth = 0.05f;
    [SerializeField, FormerlySerializedAs("distanciaMinima")] private float _minPointDistance = 0.02f;
    [SerializeField, FormerlySerializedAs("tamanoPunto")] private float _dotScale = 3f;

    [Header("Precisión")]
    [SerializeField, FormerlySerializedAs("umbralPreciso")] private float _preciseThreshold = 70f;
    [SerializeField, FormerlySerializedAs("umbralFluido")] private float _fluidThreshold = 35f;

    [Header("Pool")]
    [Tooltip("Activar solo si la cámara del lienzo no limpia en cada render")]
    [SerializeField, FormerlySerializedAs("reciclarTrasEstampar")] private bool _recycleAfterStamp;
    [SerializeField, FormerlySerializedAs("capacidadPool")] private int _poolCapacity = 32;
    [SerializeField, FormerlySerializedAs("maximoEnPool")] private int _poolMaxSize = 128;

    private const int DotPoints = 16;

    private static readonly int ColorId = Shader.PropertyToID("_Color");
    private static readonly int SoftnessId = Shader.PropertyToID("_Suavidad");
    private static readonly int BorderWidthId = Shader.PropertyToID("_BorderWidth");
    private static readonly int DarkEdgeId = Shader.PropertyToID("_BordeOscuro");
    private static readonly int BorderNoiseId = Shader.PropertyToID("_BorderNoise");
    private static readonly int BloomsId = Shader.PropertyToID("_Flores");
    private static readonly int SeedId = Shader.PropertyToID("_Semilla");

    private enum Water { Low, Medium, High }   // preciso, fluido, desborde

    private readonly HashSet<LineRenderer> _activeLines = new HashSet<LineRenderer>();
    private UnityEngine.Pool.ObjectPool<LineRenderer> _pool;
    private MaterialPropertyBlock _block;
    private Camera _mainCamera;
    private Material _material;
    private Transform _container;
    private LineRenderer _currentLine;
    private (float precision, bool single)? _pendingHit;
    private Water _water = Water.Low;
    private Color _color;
    private float _hue;
    private int _drawLayer, _canvasLayer;

    // ---------- API pública ----------

    public void CambiarColor()
    {
        // salta al menos un 20% del círculo cromático para que se note
        _hue = Mathf.Repeat(_hue + Random.Range(0.2f, 0.8f), 1f);
        _color = Color.HSVToRGB(_hue, Random.Range(0.25f, 0.45f), Random.Range(0.92f, 1f));
    }

    public void CleanCanvas()
    {
        _currentLine = null;
        foreach (var line in new List<LineRenderer>(_activeLines)) ReleaseLine(line);

        RenderTexture previous = RenderTexture.active;
        RenderTexture.active = _canvasTexture;
        GL.Clear(true, true, Color.clear);
        RenderTexture.active = previous;
    }

    // ---------- Ciclo de Unity ----------

    private void Awake()
    {
        _mainCamera = Camera.main;
        _material = GetComponent<LineRenderer>().sharedMaterial;
        _block = new MaterialPropertyBlock();
        _drawLayer = LayerMask.NameToLayer("Draw");
        _canvasLayer = LayerMask.NameToLayer("Lienzo");
        _container = new GameObject("Trazos").transform;

        _pool = new UnityEngine.Pool.ObjectPool<LineRenderer>(
            createFunc: CreateLine,
            actionOnGet: line => line.gameObject.SetActive(true),
            actionOnRelease: DisableLine,
            actionOnDestroy: line => { if (line) Destroy(line.gameObject); },
            defaultCapacity: _poolCapacity,
            maxSize: _poolMaxSize);

        _hue = Random.value;
        CambiarColor();

        _canvasCamera.enabled = false;
        CleanCanvas();
    }

    private void OnEnable() => Beat.Golpe += OnBeatHit;

    private void OnDisable()
    {
        Beat.Golpe -= OnBeatHit;
        FinishLine();
    }

    private void OnDestroy()
    {
        _pool?.Dispose();
        if (_container) Destroy(_container.gameObject);
    }

    private void LateUpdate()
    {
        Mouse mouse = Mouse.current;
        if (mouse == null) return;

        Vector2 screenPos = mouse.position.ReadValue();
        Vector3 worldPos = _drawingCamera.ScreenToWorldPoint(
            new Vector3(screenPos.x, screenPos.y, _depth));

        if (_pendingHit.HasValue && ProcessHit(worldPos)) return;

        if (!mouse.leftButton.isPressed) EndDrag();
        else if (!CanDraw(screenPos)) FinishLine();
        else ExtendLine(worldPos);
    }

    // ---------- Golpes y dibujo ----------

    private void OnBeatHit(float precision, bool single) => _pendingHit = (precision, single);

    // Devuelve true si fue un beat suelto: no hay nada más que dibujar
    private bool ProcessHit(Vector3 position)
    {
        var (precision, single) = _pendingHit.Value;
        _pendingHit = null;

        FinishLine();
        _water = WaterFor(precision);
        if (single) Stamp(CreateDot(position));
        return single;
    }

    private Water WaterFor(float precision)
    {
        if (precision >= _preciseThreshold) return Water.Low;
        return precision >= _fluidThreshold ? Water.Medium : Water.High;
    }

    private void EndDrag()
    {
        if (BeatChain.Current != null) BeatChain.Current.Dragging = false;
        FinishLine();
    }

    private void ExtendLine(Vector3 position)
    {
        if (!_currentLine)
        {
            _currentLine = StartLine(position);
            return;
        }

        Vector3 last = _currentLine.GetPosition(_currentLine.positionCount - 1);
        if ((position - last).sqrMagnitude <= _minPointDistance * _minPointDistance) return;

        _currentLine.positionCount++;
        _currentLine.SetPosition(_currentLine.positionCount - 1, position);
    }

    private void FinishLine()
    {
        if (!_currentLine) return;

        // con un solo punto no hubo arrastre
        if (_currentLine.positionCount > 1) Stamp(_currentLine);
        else ReleaseLine(_currentLine);
        _currentLine = null;
    }

    private bool CanDraw(Vector2 screenPos)
    {
        // durante una cadena se puede pintar entre beats
        if (BeatChain.Current != null) return true;

        Ray ray = _mainCamera.ScreenPointToRay(screenPos);

        if (Physics.Raycast(ray, out RaycastHit hit3D) &&
            hit3D.collider.GetComponentInParent<Beat>()) return true;

        RaycastHit2D hit2D = Physics2D.GetRayIntersection(ray);
        return hit2D.collider && hit2D.collider.GetComponentInParent<Beat>();
    }

    // ---------- Líneas ----------

    private LineRenderer CreateLine()
    {
        var go = new GameObject("Trazo");
        go.transform.SetParent(_container);

        var line = go.AddComponent<LineRenderer>();
        line.sharedMaterial = _material;
        line.useWorldSpace = true;
        return line;
    }

    private void DisableLine(LineRenderer line)
    {
        line.positionCount = 0;
        line.gameObject.SetActive(false);
    }

    private LineRenderer GetLine()
    {
        LineRenderer line = _pool.Get();
        _activeLines.Add(line);
        line.gameObject.layer = _drawLayer;
        ApplyStyle(line);   // queda fijo en este trazo
        return line;
    }

    private void ReleaseLine(LineRenderer line)
    {
        // Remove evita devolver dos veces la misma línea
        if (line && _activeLines.Remove(line)) _pool.Release(line);
    }

    private LineRenderer StartLine(Vector3 position)
    {
        LineRenderer line = GetLine();

        // puede venir del pool usada como mancha: se restaura todo
        line.numCapVertices = 8;
        line.numCornerVertices = 4;
        line.widthCurve = AnimationCurve.Constant(0f, 1f, 1f);
        line.widthMultiplier = _lineWidth;
        line.positionCount = 1;
        line.SetPosition(0, position);
        return line;
    }

    // Mancha irregular: el ancho varía a lo largo de un tramo corto
    private LineRenderer CreateDot(Vector3 center)
    {
        LineRenderer line = GetLine();
        float diameter = _lineWidth * _dotScale * SizeFor(_water);

        float angle = Random.Range(0f, Mathf.PI * 2f);
        Vector3 axis = _drawingCamera.transform.right * Mathf.Cos(angle)
                     + _drawingCamera.transform.up * Mathf.Sin(angle);

        line.numCapVertices = 0;
        line.numCornerVertices = 0;
        line.positionCount = DotPoints;

        var curve = new AnimationCurve();
        for (int i = 0; i < DotPoints; i++)
        {
            float t = i / (DotPoints - 1f);
            float x = t * 2f - 1f;   // de -1 a 1
            line.SetPosition(i, center + axis * (x * diameter * 0.5f));

            float circle = Mathf.Sqrt(Mathf.Max(0f, 1f - x * x));
            curve.AddKey(t, circle * Random.Range(0.8f, 1.2f));
        }

        line.widthCurve = curve;
        line.widthMultiplier = diameter;
        return line;
    }

    // ---------- Aspecto ----------

    private static float SizeFor(Water water) =>
        water == Water.Low ? 1f : water == Water.Medium ? 1.4f : 2f;

    private void ApplyStyle(LineRenderer line)
    {
        Color color = _color;
        float softness = 0.015f, darkEdge = 0.45f, noise = 0.06f, blooms = 0f;

        if (_water == Water.Medium)
        {
            color = Color.Lerp(color, Color.white, 0.1f);
            color.a = 0.75f;
            softness = 0.14f; darkEdge = 0.05f; noise = 0.1f; blooms = 0.2f;
        }
        else if (_water == Water.High)
        {
            float gray = color.grayscale;
            color = Color.Lerp(color, new Color(gray, gray, gray), 0.6f);
            color = Color.Lerp(color, Color.white, 0.1f);
            color.a = 0.45f;
            softness = 0.18f; darkEdge = 0.1f; noise = 0.2f; blooms = 1f;
        }

        _block.SetColor(ColorId, color);
        _block.SetFloat(SoftnessId, softness);
        _block.SetFloat(BorderWidthId, 0.08f);
        _block.SetFloat(DarkEdgeId, darkEdge);
        _block.SetFloat(BorderNoiseId, noise);
        _block.SetFloat(BloomsId, blooms);
        _block.SetFloat(SeedId, Random.Range(0f, 50f));
        line.SetPropertyBlock(_block);
    }

    // ---------- Lienzo ----------

    private void Stamp(LineRenderer line)
    {
        line.gameObject.layer = _canvasLayer;
        RenderCanvas();
        if (_recycleAfterStamp) ReleaseLine(line);
    }

    private void RenderCanvas()
    {
        var request = new RenderPipeline.StandardRequest();
        if (RenderPipeline.SupportsRenderRequest(_canvasCamera, request))
        {
            request.destination = _canvasTexture;
            RenderPipeline.SubmitRenderRequest(_canvasCamera, request);
        }
        else
        {
            _canvasCamera.Render();
        }
    }
}