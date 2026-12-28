public class BeatChain
{
    public static BeatChain Current { get; private set; } // la cadena en arrastre

    private readonly int _total;
    private int _resolvedCount;   // beats golpeados o fallados
    private bool _dragging;

    public BeatChain(int total) => _total = total;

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
        _resolvedCount++;
        if (_resolvedCount >= _total) Dragging = false; // cadena completada
    }

    // lo estático sobrevive al recargar la escena
    public static void ClearCurrent() => Current = null;
}