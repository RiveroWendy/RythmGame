using System;
using System.Collections;
using TMPro;
using UnityEngine;
using UnityEngine.InputSystem;

public class Beat : MonoBehaviour
{
    [SerializeField] private SpriteRenderer _beatBorder;
    [SerializeField] private SpriteRenderer _fill;
    [SerializeField] private Color _originalColor;
    [SerializeField] private Color _fadedColor;
    [SerializeField] private Color _fillColor;
    [SerializeField] private Color _fillFade;
    [SerializeField] private Color _hitColor = Color.yellow;
    [SerializeField] private TMP_Text _numberText; // opcional
    [SerializeField] private float _fadeDuration = 0.3f;
    [SerializeField] private float _fadeGrow = 1.25f; // cuánto crece al desvanecerse

    public const float ApproachTime = 1.5f;      // cuánto antes aparece
    public const float HitWindow = 0.4f;         // cuánto después se puede golpear
    private const float ScoreWindow = 0.75f;     // error que da 0 de precisión
    private const float DragEarlyWindow = 0.15f; // adelanto permitido al arrastrar
    private const float CueWindow = 0.2f;        // coincide con la zona "preciso"

    public static event Action<float, bool> Golpe; // (precisión 0-100, es beat suelto)
    public static int LastSingleHitFrame = -10;
    public static bool SingleHitRecently => Time.frameCount - LastSingleHitFrame <= 1;

    private SFXController _popSound;
    private Material _borderMat, _fillMat;
    private Vector3 _originalScale, _endScale;
    private BeatChain _chain;
    private bool _hit;
    private double _hitTime;

    private void Awake()
    {
        _borderMat = _beatBorder.material;
        _fillMat = _fill.material;
        _originalScale = new Vector3(1.5f, 1.5f, 1f);
        _endScale = _beatBorder.transform.localScale;
        _beatBorder.transform.localScale = _originalScale;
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
        if (_hit) return;
        if (_chain != null && _chain.Dragging && !IsPressed()) _chain.Dragging = false;

        float remaining = (float)(_hitTime - Conductor.Instance.SongTime);
        float t = Mathf.Clamp01(1f - remaining / ApproachTime);
        _beatBorder.transform.localScale = Vector3.Lerp(_originalScale, _endScale, t);

        bool avisar = Mathf.Abs(remaining) <= CueWindow;
        _beatBorder.color = avisar ? _hitColor : Color.Lerp(_originalColor, _fadedColor, t);
        _fillMat.SetColor("_Color", avisar ? _hitColor : Color.Lerp(_fillColor, _fillFade, t));
        _fillMat.SetFloat("_Aviso", avisar ? 1f : 0f);

        if (remaining < -HitWindow)
        {
            _hit = true;
            _chain?.Advance();   // un fallo también cuenta, así la cadena termina
            StartCoroutine(FadeAndDestroy());
        }
    }

    // Se desvanece creciendo un poco y luego se destruye
    private IEnumerator FadeAndDestroy()
    {
        // sin colliders: un beat que se está yendo no recibe clics
        foreach (var c in GetComponentsInChildren<Collider>()) c.enabled = false;
        foreach (var c in GetComponentsInChildren<Collider2D>()) c.enabled = false;

        Vector3 scale = transform.localScale;
        Color border = _beatBorder.color;
        bool borderTint = _borderMat.HasProperty("_Color");
        Color borderMat = borderTint ? _borderMat.GetColor("_Color") : Color.white;
        Color fill = _fillMat.GetColor("_Color");
        float textAlpha = _numberText ? _numberText.alpha : 0f;

        for (float time = 0f; time < _fadeDuration; time += Time.deltaTime)
        {
            float t = time / _fadeDuration;
            float alpha = 1f - t;

            transform.localScale = scale * Mathf.Lerp(1f, _fadeGrow, t);
            _beatBorder.color = WithAlpha(border, alpha);
            if (borderTint) _borderMat.SetColor("_Color", WithAlpha(borderMat, alpha));
            _fillMat.SetColor("_Color", WithAlpha(fill, alpha));
            if (_numberText) _numberText.alpha = textAlpha * alpha;
            yield return null;
        }

        Destroy(gameObject);
    }

    private static Color WithAlpha(Color color, float factor)
    {
        color.a *= factor;
        return color;
    }

    private void OnDestroy()
    {
        Destroy(_borderMat);
        Destroy(_fillMat);
    }

    private static bool IsPressed()
    {
        return Mouse.current != null && Mouse.current.leftButton.isPressed;
    }

    private void OnMouseDown()
    {
        if (_hit) return;
        if (_chain != null) _chain.Dragging = true;
        Hit();
    }

    private void OnMouseOver()
    {
        if (_hit || _chain == null || !IsPressed()) return;
        if (_hitTime - Conductor.Instance.SongTime > DragEarlyWindow) return;
        _chain.Dragging = true;
        Hit();
    }

    private void Hit()
    {
        _hit = true;
        if (_popSound != null) _popSound.PlayBeat();
        if (_chain != null) _chain.Advance();
        else LastSingleHitFrame = Time.frameCount;

        float diferencia = (float)(Conductor.Instance.SongTime - _hitTime);
        float precision = 100f * Mathf.InverseLerp(ScoreWindow, 0f, Mathf.Abs(diferencia));

        Debug.Log($"[v2] Precisión: {precision:F0} | diferencia: {diferencia:F2}s | ventana: {ScoreWindow}");
        Golpe?.Invoke(precision, _chain == null);

        StartCoroutine(FadeAndDestroy());
    }
}