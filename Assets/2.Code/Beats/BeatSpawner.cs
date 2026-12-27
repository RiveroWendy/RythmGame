using System.Collections;
using System.Linq;
using UnityEngine;
using UnityEngine.Events;
public class BeatSpawner : MonoBehaviour
{
    [SerializeField] private Beat _beatPrefab;
    [SerializeField] private Vector2 _boundX;   // (min, max) en X
    [SerializeField] private Vector2 _boundY;   // (min, max) en Y
    [SerializeField] private BeatPattern[] _patterns; // opcional: patrones hechos a mano
    //[SerializeField] private float _timeBetweenPatterns = 1f;
    [SerializeField] private float _spawnZ = 5f;
    [SerializeField] private float _margin = 1f;
    private Vector2 _minBounds, _maxBounds;
    [SerializeField] private float _pauseBetweenPatterns = 0.7f; // segundos con la pantalla libre
    [SerializeField] private DrawStroke _trazo;
    [SerializeField] private UnityEvent _onSongEnd;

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
        yield return new WaitUntil(() => Conductor.Instance.Started);
        Conductor conductor = Conductor.Instance;
        double startBeat = 4;

        while (true)
        {
            BeatData[] data = ChoosePattern();
            double lastBeat = startBeat + data.Max(b => b.time);
            if (lastBeat * conductor.SecondsPerBeat > conductor.SongEnd) break;

            yield return PlayPattern(data, RandomOrigin(data), startBeat);

            double gapSeconds = Beat.ApproachTime + Beat.HitWindow + _pauseBetweenPatterns;
            startBeat = System.Math.Ceiling(lastBeat + gapSeconds / conductor.SecondsPerBeat);
        }

        yield return new WaitUntil(() => conductor.Finished);
        _onSongEnd.Invoke();
    }
    private BeatData[] ChoosePattern()
    {
        return _patterns[Random.Range(0, _patterns.Length)].beats;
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

    //private IEnumerator PlayPattern(BeatData[] data, Vector2 origin)
    //{
    //    var sorted = data.OrderBy(b => b.time).ToArray();
    //    float start = Time.time;

    //    var chain = sorted.Length > 1 ? new BeatChain(sorted.Length) : null;

    //    for (int i = 0; i < sorted.Length; i++)
    //    {
    //        float wait = sorted[i].time - (Time.time - start);
    //        if (wait > 0) yield return new WaitForSeconds(wait);

    //        Vector3 pos = (Vector3)(origin + sorted[i].position);
    //        pos.z = 5f;
    //        Beat beat = Instantiate(_beatPrefab, pos, Quaternion.identity);
    //        beat.Init(i + 1, chain, i); // número de combo + cadena + índice
    //    }
    //}
    private IEnumerator PlayPattern(BeatData[] data, Vector2 origin, double startBeat)
    {
        var sorted = data.OrderBy(b => b.time).ToArray();
        var chain = sorted.Length > 1 ? new BeatChain(sorted.Length) : null;

        for (int i = 0; i < sorted.Length; i++)
        {
            double hitTime = (startBeat + sorted[i].time) * Conductor.Instance.SecondsPerBeat;
            yield return new WaitUntil(() => Conductor.Instance.SongTime >= hitTime - Beat.ApproachTime);
            if (i == 0) _trazo.CambiarColor();
            Vector3 pos = origin + sorted[i].position;
            pos.z = _spawnZ;
            Beat beat = Instantiate(_beatPrefab, pos, Quaternion.identity);
            beat.Init(i + 1, hitTime, chain, i);
        }
    }
    private float RandomSafe(float min, float max)
    {
        return min > max ? (min + max) / 2f : Random.Range(min, max);
    }
   
}
