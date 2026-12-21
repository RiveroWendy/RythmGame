public class BeatChain
{
    public static BeatChain Current;   // la cadena que se está arrastrando ahora

    public int Next;
    public bool Broken;
    private readonly int _total;
    private bool _dragging;

    public BeatChain(int total) { _total = total; }

    public bool Dragging
    {
        get => _dragging;
        set
        {
            _dragging = value;
            if (value) Current = this;
            else if (Current == this) Current = null;
        }
    }

    public void Advance()
    {
        Next++;
        if (Next >= _total) Dragging = false;   // cadena completada
    }

    public void Break()
    {
        Broken = true;
        Dragging = false;
    }
}