using UnityEngine;
using UnityEngine.SceneManagement;
public class FinalMenu : MonoBehaviour
{
    private void OnEnable()
    {
        Cursor.visible = true;   // por si la flecha estaba oculta durante la partida
    }

    public void Repetir()
    {
        BeatChain.Current = null;   // lo estático no se reinicia al recargar
        SceneManager.LoadScene(SceneManager.GetActiveScene().buildIndex);
    }

    public void Salir()
    {
#if UNITY_EDITOR
        UnityEditor.EditorApplication.isPlaying = false;
#else
        Application.Quit();
#endif
    }
}
