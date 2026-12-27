using UnityEngine;

public class StartMenu : MonoBehaviour
{
    [SerializeField] private GameObject _panel;   // panel de instrucciones

    private void Start()
    {
        _panel.SetActive(true);
        Cursor.visible = true;   // para poder pulsar el botón
    }

    // se conecta al On Click del botón "Empezar"
    public void Empezar()
    {
        _panel.SetActive(false);
        Conductor.Instance.StartSong();
    }
}
