using System.Collections;
using TMPro;
using UnityEngine;

public class Countdown : MonoBehaviour
{
    [SerializeField] private TMP_Text _text;

    private IEnumerator Start()
    {
        _text.gameObject.SetActive(false);
        yield return new WaitUntil(() => Conductor.Instance.Started);
        _text.gameObject.SetActive(true);

        while (Conductor.Instance.TimeToStart > 0)
        {
            int numero = Mathf.CeilToInt((float)Conductor.Instance.TimeToStart);
            _text.text = numero.ToString();
            yield return null;
        }

        _text.text = "¡Ya!";
        yield return new WaitForSeconds(0.5f);
        _text.gameObject.SetActive(false);
    }
}