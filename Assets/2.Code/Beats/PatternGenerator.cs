using UnityEngine;
using System.Collections.Generic;

public static class PatternGenerator
{
    public static BeatData[] Line(Vector2 from, Vector2 to, int count, float interval)
    {
        var list = new List<BeatData>();
        for (int i = 0; i < count; i++)
        {
            float t = count == 1 ? 0 : i / (float)(count - 1);
            list.Add(new BeatData { position = Vector2.Lerp(from, to, t), time = i * interval });
        }
        return list.ToArray();
    }

    public static BeatData[] Circle(float radius, int count, float interval)
    {
        var list = new List<BeatData>();
        for (int i = 0; i < count; i++)
        {
            float angle = i * Mathf.PI * 2f / count;
            list.Add(new BeatData
            {
                position = new Vector2(Mathf.Cos(angle), Mathf.Sin(angle)) * radius,
                time = i * interval
            });
        }
        return list.ToArray();
    }

    public static BeatData[] Zigzag(int count, float stepX, float amplitude, float interval)
    {
        var list = new List<BeatData>();
        for (int i = 0; i < count; i++)
        {
            list.Add(new BeatData
            {
                position = new Vector2(i * stepX, (i % 2 == 0 ? 1 : -1) * amplitude),
                time = i * interval
            });
        }
        return list.ToArray();
    }
}
