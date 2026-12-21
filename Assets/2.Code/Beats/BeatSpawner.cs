using System.Collections;
using System.Linq;
using UnityEngine;
using static UnityEditor.PlayerSettings;

public class BeatSpawner : MonoBehaviour
{
    [SerializeField] private Beat _beatPrefab;
    [SerializeField] private Vector2 _boundX;   // (min, max) en X
    [SerializeField] private Vector2 _boundY;   // (min, max) en Y
    [SerializeField] private BeatPattern[] _patterns; // opcional: patrones hechos a mano
    [SerializeField] private float _timeBetweenPatterns = 1f;
    [SerializeField] private float _spawnZ = 5f;
    [SerializeField] private float _margin = 1f;
    private Vector2 _minBounds, _maxBounds;
    private void Start()
    {
        ComputeBounds();
        StartCoroutine(Run());
    }

    private void ComputeBounds()
    {
        Camera cam = Camera.main;
        float dist = _spawnZ - cam.transform.position.z; // distancia a lo largo del eje de la cámara

        Vector3 bottomLeft = cam.ViewportToWorldPoint(new Vector3(0, 0, dist));
        Vector3 topRight = cam.ViewportToWorldPoint(new Vector3(1, 1, dist));

        _minBounds = new Vector2(bottomLeft.x + _margin, bottomLeft.y + _margin);
        _maxBounds = new Vector2(topRight.x - _margin, topRight.y - _margin);
    }
    private IEnumerator Run()
    {
        while (true)
        {
            BeatData[] data = ChoosePattern();
            Vector2 origin = RandomOrigin(data);
            yield return PlayPattern(data, origin);
            yield return new WaitForSeconds(_timeBetweenPatterns);
        }
    }

    private BeatData[] ChoosePattern()
    {
        int r = Random.Range(0, 3 + _patterns.Length);
        switch (r)
        {
            case 0: return PatternGenerator.Line(new Vector2(-3, 0), new Vector2(3, 0), 5, 0.4f);
            case 1: return PatternGenerator.Circle(2f, 8, 0.3f);
            case 2: return PatternGenerator.Zigzag(6, 1f, 1f, 0.35f);
            default: return _patterns[r - 3].beats;
        }
    }

    // Elige un origen tal que TODO el patrón quede dentro de los límites
    private Vector2 RandomOrigin(BeatData[] data)
    {
        float minX = data.Min(b => b.position.x), maxX = data.Max(b => b.position.x);
        float minY = data.Min(b => b.position.y), maxY = data.Max(b => b.position.y);

        return new Vector2(
            RandomSafe(_minBounds.x - minX, _maxBounds.x - maxX),
            RandomSafe(_minBounds.y - minY, _maxBounds.y - maxY));
    }

    private IEnumerator PlayPattern(BeatData[] data, Vector2 origin)
    {
        var sorted = data.OrderBy(b => b.time).ToArray();
        float start = Time.time;

        var chain = sorted.Length > 1 ? new BeatChain(sorted.Length) : null;

        for (int i = 0; i < sorted.Length; i++)
        {
            float wait = sorted[i].time - (Time.time - start);
            if (wait > 0) yield return new WaitForSeconds(wait);

            Vector3 pos = (Vector3)(origin + sorted[i].position);
            pos.z = 5f;
            Beat beat = Instantiate(_beatPrefab, pos, Quaternion.identity);
            beat.Init(i + 1, chain, i); // número de combo + cadena + índice
        }
    }
    private float RandomSafe(float min, float max)
    {
        return min > max ? (min + max) / 2f : Random.Range(min, max);
    }
   
}
