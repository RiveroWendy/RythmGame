using UnityEngine;

[RequireComponent(typeof(AudioSource))]
public class Conductor : MonoBehaviour
{
    [SerializeField] private float _bpm = 120f;
    [SerializeField] private float _offset;          // segundo del primer pulso
    [SerializeField] private float _startDelay = 2f;
    public double TimeToStart => _dspStart - AudioSettings.dspTime;
    private double _dspStart;

    public static Conductor Instance { get; private set; }
    public double SecondsPerBeat => 60.0 / _bpm;
    public double SongTime => AudioSettings.dspTime - _dspStart - _offset;
    public double SongEnd => GetComponent<AudioSource>().clip.length - _offset;
    public bool Finished => Started && SongTime >= SongEnd;
    public bool Started { get; private set; }
    //public bool Finished => Started && SongTime >= SongEnd;

    private void Awake()
    {
        Instance = this;   // la música ya no arranca sola
    }

    public void StartSong()
    {
        if (Started) return;
        Started = true;
        _dspStart = AudioSettings.dspTime + _startDelay;
        GetComponent<AudioSource>().PlayScheduled(_dspStart);
    }
}