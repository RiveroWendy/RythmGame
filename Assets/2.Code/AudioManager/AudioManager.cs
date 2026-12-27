using UnityEngine;

public class AudioManager : MonoBehaviour
{
    [Header("Audio Source")]
    //[SerializeField] private AudioSource _musicSource;
    [SerializeField] private AudioSource _SfxSource;
    [Header("Audio Clip")]
    //[SerializeField] private AudioClip _backgroundMusic; //
    [SerializeField] private AudioClip _clickSFX; //
    public static AudioManager instance;

    private void Awake()
    {
        //if (instance == null)
        //{
        //    instance = this;
        //    DontDestroyOnLoad(gameObject);
        //}
        //else
        //{
        //    Destroy(gameObject);
        //}
    }
    private void Start()
    {
        //if (instance == this)
        //{
        //    PlayMusic();
        //}
    }

    //public void PlayMusic()
    //{
    //    if (_musicSource != null && _backgroundMusic != null)
    //    {
    //        _musicSource.clip = _backgroundMusic;
    //        _musicSource.loop = true;
    //        _musicSource.Play();
    //    }
    //}

    public void PlayClickSound()
    {
        PlaySfx(_clickSFX);
    }


    private void PlaySfx(AudioClip clip)
    {
        if (_SfxSource != null && clip != null)
        {
            _SfxSource.clip = clip;
            _SfxSource.Play();
        }
        Debug.Log(
            $"SFX: {_SfxSource.name} | " +
            $"Active: {_SfxSource.gameObject.activeInHierarchy} | " +
            $"Enabled: {_SfxSource.enabled}"
            );
    }
}