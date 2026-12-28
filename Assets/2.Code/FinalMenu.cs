using System;
using System.Collections;
using System.IO;
using TMPro;
using UnityEngine;
using UnityEngine.SceneManagement;
using UnityEngine.Serialization;

public class FinalMenu : MonoBehaviour
{
    [Tooltip("Zona que se guarda: la pintura o el marco")]
    [SerializeField, FormerlySerializedAs("_ScreenArea")] private RectTransform _captureArea;
    [Tooltip("Botones, cursor y todo lo que no debe salir en la imagen")]
    [SerializeField, FormerlySerializedAs("_hideCapture")] private GameObject[] _hiddenOnCapture;
    [SerializeField] private TMP_Text _messageText;   // opcional

    private const int JpgQuality = 95;
    private bool _isSaving;

    private void OnEnable() => Cursor.visible = true;

    // ---------- Botones ----------

    public void SaveImageArtwork()
    {
        if (!_isSaving) StartCoroutine(SaveRoutine());
    }

    public void RepeatGame()
    {
        BeatChain.ClearCurrent();   // lo estático no se reinicia al recargar
        SceneManager.LoadScene(SceneManager.GetActiveScene().buildIndex);
    }

    public void QuitGame()
    {
#if UNITY_EDITOR
        UnityEditor.EditorApplication.isPlaying = false;
#else
        Application.Quit();
#endif
    }

    // ---------- Captura ----------

    private IEnumerator SaveRoutine()
    {
        _isSaving = true;
        ShowMessage("");

        // solo se restauran los que estaban visibles
        GameObject[] visible = Array.FindAll(_hiddenOnCapture, o => o && o.activeSelf);
        SetActive(visible, false);

        yield return new WaitForEndOfFrame();   // la pantalla ya está dibujada
        byte[] jpg = CaptureJpg(GetScreenRect());

        SetActive(visible, true);
        SaveFile(jpg);
        _isSaving = false;
    }

    private Rect GetScreenRect()
    {
        Canvas canvas = _captureArea.GetComponentInParent<Canvas>().rootCanvas;
        Camera cam = canvas.renderMode == RenderMode.ScreenSpaceOverlay ? null : canvas.worldCamera;

        var corners = new Vector3[4];
        _captureArea.GetWorldCorners(corners);   // 0 = abajo izquierda, 2 = arriba derecha
        Vector2 min = ClampToScreen(RectTransformUtility.WorldToScreenPoint(cam, corners[0]));
        Vector2 max = ClampToScreen(RectTransformUtility.WorldToScreenPoint(cam, corners[2]));

        return new Rect(Mathf.Floor(min.x), Mathf.Floor(min.y),
                        Mathf.Floor(max.x - min.x), Mathf.Floor(max.y - min.y));
    }

    private static Vector2 ClampToScreen(Vector2 point) =>
        new Vector2(Mathf.Clamp(point.x, 0, Screen.width), Mathf.Clamp(point.y, 0, Screen.height));

    private static byte[] CaptureJpg(Rect area)
    {
        var texture = new Texture2D((int)area.width, (int)area.height, TextureFormat.RGB24, false);
        texture.ReadPixels(area, 0, 0);
        texture.Apply();

        byte[] jpg = texture.EncodeToJPG(JpgQuality);
        Destroy(texture);
        return jpg;
    }

    // ---------- Archivo y mensajes ----------

    private void SaveFile(byte[] jpg)
    {
        try
        {
            string folder = Environment.GetFolderPath(Environment.SpecialFolder.MyPictures);
            if (string.IsNullOrEmpty(folder)) folder = Application.persistentDataPath;
            Directory.CreateDirectory(folder);

            string path = Path.Combine(folder, $"pintura_{DateTime.Now:yyyyMMdd_HHmmss}.jpg");
            File.WriteAllBytes(path, jpg);

            Debug.Log("Imagen guardada en: " + path);
            ShowMessage("¡Imagen guardada!");
        }
        catch (Exception e)
        {
            Debug.LogError("No se pudo guardar: " + e.Message);
            ShowMessage("No se pudo guardar");
        }
    }

    private void ShowMessage(string message)
    {
        if (_messageText) _messageText.text = message;
    }

    private static void SetActive(GameObject[] objects, bool active)
    {
        foreach (GameObject o in objects) o.SetActive(active);
    }
}