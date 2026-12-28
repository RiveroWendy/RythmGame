using System;
using System.Collections;
using TMPro;
using UnityEngine;
using UnityEngine.InputSystem;

public class Beat : MonoBehaviour
{
    [Header("Referencias")]
    [SerializeField] private SpriteRenderer _beatBorder;
    [SerializeField] private SpriteRenderer _fill;
    [SerializeField] private TMP_Text _numberText; // opcional

    [Header("Colores")]
    [SerializeField] private Color _originalColor;
    [SerializeField] private Color _fadedColor;
    [SerializeField] private Color _fillColor;
    [SerializeField] private Color _fillFade;
    [SerializeField] private Color _hitColor = Color.yellow;

    [Header("Desaparición")]
    [SerializeField] private float _fadeDuration = 0.3f;
    [SerializeField] private float _fadeGrow = 1.25f; // cuánto crece al desvanecerse

    public const float ApproachTime = 1.5f;      // cuánto antes aparece
    public const float HitWindow = 0.4f;         // cuánto después se puede golpear
    private const float ScoreWindow = 0.75f;     // error que da 0 de precisión
    private const float DragEarlyWindow = 0.15f; // adelanto permitido al arrastrar
    private const float CueWindow = 0.2f;        // cuándo avisa que hay que golpear

    private static readonly int ColorId = Shader.PropertyToID("_Color");
    private static readonly int CueId = Shader.PropertyToID("_Aviso");
    private static readonly Vector3 StartScale = new Vector3(1.5f, 1.5f, 1f);

    public static event Action<float, bool> Golpe; // (precisión 0-100, es beat suelto)
    public static int LastSingleHitFrame = -10;
    public static bool SingleHitRecently => Time.frameCount - LastSingleHitFrame <= 1;

    private SFXController _popSound;
    private Material _borderMat, _fillMat;
    private Vector3 _endScale;
    private BeatChain _chain;
    private double _hitTime;
    private bool _resolved; // ya fue golpeado o fallado

    // segundos que faltan para el golpe ideal (negativo = ya pasó)
    private float Remaining => (float)(_hitTime - Conductor.Instance.SongTime);

    private static bool IsPressed => Mouse.current != null && Mouse.current.leftButton.isPressed;

    // ---------- Ciclo de Unity ----------

    private void Awake()
    {
        _borderMat = _beatBorder.material;
        _fillMat = _fill.material;
        _endScale = _beatBorder.transform.localScale;
        _beatBorder.transform.localScale = StartScale;
        _popSound = FindAnyObjectByType<SFXController>();
    }

    public void Init(int number, double hitTime, BeatChain chain = null, int index = 0)
    {
        if (_numberText) _numberText.text = number.ToString();
        _hitTime = hitTime;
        _chain = chain;
    }

    private void Update()
    {
        if (_resolved) return;
        if (_chain != null && _chain.Dragging && !IsPressed) _chain.Dragging = false;

        float remaining = Remaining;
        UpdateVisuals(remaining);
        if (remaining < -HitWindow) Miss();
    }

    private void OnDestroy()
    {
        Destroy(_borderMat);
        Destroy(_fillMat);
    }

    // ---------- Entrada ----------

    private void OnMouseDown()
    {
        if (_resolved) return;
        if (_chain != null) _chain.Dragging = true;
        Hit();
    }

    private void OnMouseOver()
    {
        if (_resolved || _chain == null || !IsPressed) return;
        if (Remaining > DragEarlyWindow) return;
        _chain.Dragging = true;
        Hit();
    }

    // ---------- Resultado ----------

    private void Hit()
    {
        float error = -Remaining;
        float precision = 100f * Mathf.InverseLerp(ScoreWindow, 0f, Mathf.Abs(error));
        Debug.Log($"Precisión: {precision:F0} | diferencia: {error:F2}s");

        if (_popSound) _popSound.PlayBeat();
        if (_chain == null) LastSingleHitFrame = Time.frameCount;
        Golpe?.Invoke(precision, _chain == null);

        Resolve();
    }

    private void Miss() => Resolve();

    // golpeado o fallado, el beat cuenta para la cadena y se va
    private void Resolve()
    {
        _resolved = true;
        _chain?.Advance();
        StartCoroutine(FadeAndDestroy());
    }

    // ---------- Visual ----------

    private void UpdateVisuals(float remaining)
    {
        float t = Mathf.Clamp01(1f - remaining / ApproachTime);
        bool cue = Mathf.Abs(remaining) <= CueWindow;

        _beatBorder.transform.localScale = Vector3.Lerp(StartScale, _endScale, t);
        _beatBorder.color = cue ? _hitColor : Color.Lerp(_originalColor, _fadedColor, t);
        _fillMat.SetColor(ColorId, cue ? _hitColor : Color.Lerp(_fillColor, _fillFade, t));
        _fillMat.SetFloat(CueId, cue ? 1f : 0f);
    }

    private IEnumerator FadeAndDestroy()
    {
        DisableColliders(); // un beat que se está yendo no recibe clics

        Vector3 scale = transform.localScale;
        Color border = _beatBorder.color;
        Color fill = _fillMat.GetColor(ColorId);
        bool tintBorder = _borderMat.HasProperty(ColorId);
        Color borderTint = tintBorder ? _borderMat.GetColor(ColorId) : Color.white;
        float textAlpha = _numberText ? _numberText.alpha : 0f;

        for (float time = 0f; time < _fadeDuration; time += Time.deltaTime)
        {
            float t = time / _fadeDuration;
            float alpha = 1f - t;

            transform.localScale = scale * Mathf.Lerp(1f, _fadeGrow, t);
            _beatBorder.color = WithAlpha(border, alpha);
            _fillMat.SetColor(ColorId, WithAlpha(fill, alpha));
            if (tintBorder) _borderMat.SetColor(ColorId, WithAlpha(borderTint, alpha));
            if (_numberText) _numberText.alpha = textAlpha * alpha;
            yield return null;
        }

        Destroy(gameObject);
    }

    private void DisableColliders()
    {
        foreach (var c in GetComponentsInChildren<Collider>()) c.enabled = false;
        foreach (var c in GetComponentsInChildren<Collider2D>()) c.enabled = false;
    }

    private static Color WithAlpha(Color color, float factor)
    {
        color.a *= factor;
        return color;
    }
}