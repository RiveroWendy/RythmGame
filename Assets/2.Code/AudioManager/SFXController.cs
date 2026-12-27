using UnityEngine;

public class SFXController : MonoBehaviour
{
    [SerializeField] private AudioManager _audioManager;
    public void PlayBeat()
    {
        _audioManager.PlayClickSound();
    }

    
}
