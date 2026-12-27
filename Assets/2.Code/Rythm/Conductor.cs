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
    public bool Finished => SongTime >= SongEnd;
    private void Awake()
    {
        Instance = this;
        _dspStart = AudioSettings.dspTime + _startDelay;
        GetComponent<AudioSource>().PlayScheduled(_dspStart); // desactiva Play On Awake
    }
}