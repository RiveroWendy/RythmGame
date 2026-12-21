using System;
using UnityEngine;

public static class GameEvents
{
    public static event Action<Vector3, float> BeatHit;      
    public static event Action<Vector3> BeatMissed;
    public static event Action ChainStarted, ChainEnded;

    public static void RaiseBeatHit(Vector3 pos, float score) => BeatHit?.Invoke(pos, score);
    public static void RaiseBeatMissed(Vector3 pos) => BeatMissed?.Invoke(pos);
    public static void RaiseChainStarted() => ChainStarted?.Invoke();
    public static void RaiseChainEnded() => ChainEnded?.Invoke();
}