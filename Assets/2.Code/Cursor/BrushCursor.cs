using UnityEngine;
using UnityEngine.InputSystem;

public class BrushCursor : MonoBehaviour
{
    [SerializeField] private float _depth = 14f;   // distancia a la cámara
    [SerializeField] private Vector3 _tipOffset;   // ajusta hasta que calce la punta

    private void LateUpdate()
    {
        if (Mouse.current == null) return;
        Vector3 pos = Mouse.current.position.ReadValue();
        pos.z = _depth;
        transform.position = Camera.main.ScreenToWorldPoint(pos) + _tipOffset;
    }
}