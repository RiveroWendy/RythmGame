using System.Collections;
using UnityEngine;

// Agrégalo al GameObject del trazo y llama a Soltar() cuando el trazo termine.
public class GoteoTrazo : MonoBehaviour
{
    [Header("Cantidad")]
    [Range(0f, 1f)] public float probabilidad = 0.15f;   // por punto del trazo
    public float separacionMinima = 0.15f;                // distancia mínima entre gotas (unidades de mundo)

    [Header("Forma y movimiento")]
    public Vector2 largo = new Vector2(0.3f, 1.5f);       // largo final (unidades de mundo)
    public Vector2 duracion = new Vector2(1.5f, 4f);      // segundos en llegar al largo final
    public float retrasoMax = 1f;                         // retraso aleatorio antes de empezar
    [Range(0.2f, 1.2f)] public float anchoRelativo = 0.6f; // ancho de la gota respecto al trazo

    public void Soltar(LineRenderer trazo, Vector3 abajo, float anchoLinea, System.Action alActualizar = null)
    {
        abajo.Normalize();
        bool hay = false;
        Vector3 anterior = Vector3.zero;

        for (int i = 0; i < trazo.positionCount; i++)
        {
            Vector3 p = trazo.GetPosition(i);
            if (hay && (p - anterior).sqrMagnitude < separacionMinima * separacionMinima) continue;
            if (Random.value > probabilidad) continue;

            anterior = p;
            hay = true;
            StartCoroutine(Gotear(trazo, p, abajo, anchoLinea));
        }
    }

    IEnumerator Gotear(LineRenderer trazo, Vector3 origen, Vector3 abajo, float anchoLinea)
    {
        yield return new WaitForSeconds(Random.Range(0f, retrasoMax));

        var go = new GameObject("Gota");
        go.transform.SetParent(transform, true);
        go.layer = gameObject.layer;

        var lr = go.AddComponent<LineRenderer>();
        lr.sharedMaterial = trazo.sharedMaterial;
        lr.colorGradient = trazo.colorGradient;
        lr.useWorldSpace = true;
        lr.numCapVertices = 8;
        lr.positionCount = 2;
        lr.widthMultiplier = anchoLinea * anchoRelativo;
        // Fina arriba y con un bulbo al final
        lr.widthCurve = new AnimationCurve(
            new Keyframe(0f, 0.6f),
            new Keyframe(0.8f, 0.6f),
            new Keyframe(0.95f, 1.1f),
            new Keyframe(1f, 0.9f));
        lr.SetPosition(0, origen);
        lr.SetPosition(1, origen);

        float largoFinal = Random.Range(largo.x, largo.y);
        float dur = Random.Range(duracion.x, duracion.y);

        for (float t = 0f; t < dur; t += Time.deltaTime)
        {
            float k = 1f - Mathf.Pow(1f - t / dur, 3f);   // arranca rápido y frena
            lr.SetPosition(1, origen + abajo * largoFinal * k);
            yield return null;
        }
        lr.SetPosition(1, origen + abajo * largoFinal);
    }
}
