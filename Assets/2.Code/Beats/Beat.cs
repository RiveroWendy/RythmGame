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
    private Vector3 _originalScale;
    private Vector3 _endScale;
    [SerializeField] private TMP_Text _numberText; // opcional
    private const float Duration = 1.5f;
    private BeatChain _chain;
    private int _index;
    private bool _hit;
    private float _spawnTime;

    public static int LastSingleHitFrame = -10;
    public static bool SingleHitRecently => Time.frameCount - LastSingleHitFrame <= 1;
    void Start()
    {
        _spawnTime = Time.time;
        InitializeAll();
        StartCoroutine(AlphaBeat());
    }
    private void Update()
    {
        if (_chain != null && _chain.Dragging && !IsPressed())
            _chain.Break();
    }
    public void Init(int number, BeatChain chain = null, int index = 0)
    {
        if (_numberText) _numberText.text = number.ToString();
        _chain = chain;
        _index = index;
    }
    private void InitializeAll() {
        //_beatBorder = GetComponentInChildren<SpriteRenderer>();
        _originalScale = new Vector3(1.5f, 1.5f, 1f);
        _endScale = _beatBorder.transform.localScale;
        _beatBorder.transform.localScale = _originalScale;
    }

    private IEnumerator AlphaBeat() 
    {
        for (float i = 0; i < Duration; i += Time.deltaTime)
        {
            if (_hit) yield break;
            float t = i / Duration;
            _beatBorder.transform.localScale = Vector3.Lerp(_originalScale, _endScale, t);
            _beatBorder.color = Color.Lerp(_originalColor, _fadedColor, t);
            _fill.color = Color.Lerp(_fillColor, _fillFade, t);
            yield return null;
        }

        if (!_hit)
        {
            _chain?.Break();   // un miss rompe la cadena
            Destroy(gameObject);
        }
    }
    private static bool IsPressed()
    {
        return Mouse.current != null && Mouse.current.leftButton.isPressed;
    }
    private void OnMouseDown()
    {
        if (_hit) return;

        if (_chain == null)
        {
            Hit();                          // beat suelto: clic normal
        }
        else if (_index == 0 && !_chain.Broken)
        {
            _chain.Dragging = true;         // primer beat: empieza el arrastre
            Hit();
        }
    }

    private void OnMouseOver()
    {
        if (_hit || _chain == null) return;

        if (_chain.Dragging && IsPressed() && _chain.Next == _index)
            Hit();
    }

    private void Hit()
    {
        _hit = true;
        if (_chain != null) _chain.Advance();
        else LastSingleHitFrame = Time.frameCount;   // beat suelto

        float t = (Time.time - _spawnTime) / Duration;
        float score = Mathf.Clamp01(1f - Mathf.Abs(1f - t)) * 100f;
        Debug.Log("Precisión: " + score);

        Destroy(gameObject);
    }
}
