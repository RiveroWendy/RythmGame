using System.Collections;
using System.Linq;
using UnityEngine;
using UnityEngine.Events;
using UnityEngine.Serialization;

public class BeatSpawner : MonoBehaviour
{
    [Header("Referencias")]
    [SerializeField] private Beat _beatPrefab;
    [SerializeField, FormerlySerializedAs("_trazo")] private DrawStroke _stroke;
    [SerializeField] private BeatPattern[] _patterns;

    [Header("Posición")]
    [SerializeField] private float _spawnZ = 5f;
    [SerializeField] private float _margin = 1f;

    [Header("Tiempos")]
    [SerializeField] private float _pauseBetweenPatterns = 0.7f; // segundos con la pantalla libre

    [Header("Eventos")]
    [SerializeField] private UnityEvent _onSongEnd;

    private const double FirstBeat = 4; // pulso del primer patrón

    private Vector2 _minBounds, _maxBounds;

    private void Start()
    {
        ComputeBounds();
        StartCoroutine(Run());
    }

    // ---------- Partida ----------

    private IEnumerator Run()
    {
        Conductor conductor = Conductor.Instance;
        yield return new WaitUntil(() => conductor.Started);

        double startBeat = FirstBeat;
        while (_patterns.Length > 0)
        {
            BeatData[] pattern = ChoosePattern();
            double lastBeat = startBeat + pattern.Max(b => b.time);

            // no se lanza un patrón que no alcance a tocarse
            if (lastBeat * conductor.SecondsPerBeat > conductor.SongEnd) break;

            yield return PlayPattern(pattern, startBeat);
            startBeat = NextStartBeat(lastBeat);
        }

        yield return new WaitUntil(() => conductor.Finished);
        _onSongEnd.Invoke();
    }

    private IEnumerator PlayPattern(BeatData[] pattern, double startBeat)
    {
        BeatData[] sorted = pattern.OrderBy(b => b.time).ToArray();
        BeatChain chain = sorted.Length > 1 ? new BeatChain(sorted.Length) : null;
        Vector2 origin = RandomOrigin(sorted);
        Conductor conductor = Conductor.Instance;

        for (int i = 0; i < sorted.Length; i++)
        {
            double hitTime = (startBeat + sorted[i].time) * conductor.SecondsPerBeat;
            yield return new WaitUntil(() => conductor.SongTime >= hitTime - Beat.ApproachTime);

            if (i == 0) _stroke.CambiarColor(); // un color por patrón
            SpawnBeat(origin + sorted[i].position, i + 1, hitTime, chain);
        }
    }

    private void SpawnBeat(Vector2 position, int number, double hitTime, BeatChain chain)
    {
        var worldPosition = new Vector3(position.x, position.y, _spawnZ);
        Beat beat = Instantiate(_beatPrefab, worldPosition, Quaternion.identity);
        beat.Init(number, hitTime, chain);
    }

    private BeatData[] ChoosePattern() => _patterns[Random.Range(0, _patterns.Length)].beats;

    // siguiente pulso entero que deja la pantalla libre antes del próximo patrón
    private double NextStartBeat(double lastBeat)
    {
        double gapSeconds = Beat.ApproachTime + Beat.HitWindow + _pauseBetweenPatterns;
        return System.Math.Ceiling(lastBeat + gapSeconds / Conductor.Instance.SecondsPerBeat);
    }

    // ---------- Posición ----------

    private void ComputeBounds()
    {
        Camera cam = Camera.main;
        float distance = _spawnZ - cam.transform.position.z;
        Vector3 bottomLeft = cam.ViewportToWorldPoint(new Vector3(0, 0, distance));
        Vector3 topRight = cam.ViewportToWorldPoint(new Vector3(1, 1, distance));

        var margin = new Vector2(_margin, _margin);
        _minBounds = (Vector2)bottomLeft + margin;
        _maxBounds = (Vector2)topRight - margin;
    }

    // origen tal que todo el patrón quede dentro de la pantalla
    private Vector2 RandomOrigin(BeatData[] pattern)
    {
        float minX = pattern.Min(b => b.position.x), maxX = pattern.Max(b => b.position.x);
        float minY = pattern.Min(b => b.position.y), maxY = pattern.Max(b => b.position.y);

        return new Vector2(
            RandomSafe(_minBounds.x - minX, _maxBounds.x - maxX),
            RandomSafe(_minBounds.y - minY, _maxBounds.y - maxY));
    }

    // si el patrón no cabe, se centra
    private static float RandomSafe(float min, float max) =>
        min > max ? (min + max) / 2f : Random.Range(min, max);
}