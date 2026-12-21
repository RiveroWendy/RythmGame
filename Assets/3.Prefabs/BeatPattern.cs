using System;
using UnityEngine;


[CreateAssetMenu(menuName = "Beats/Pattern")]
public class BeatPattern : ScriptableObject
{
    public BeatData[] beats;
}