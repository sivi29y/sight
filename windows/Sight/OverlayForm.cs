using System.Drawing.Drawing2D;

namespace Sight;

/// <summary>
/// The soft break screen on one display. It never takes focus, so typing keeps going
/// to the app you're in.
/// </summary>
sealed class OverlayForm : Form
{
    const int WS_EX_NOACTIVATE = 0x08000000, WS_EX_TOOLWINDOW = 0x00000080, WS_EX_TOPMOST = 0x00000008;

    readonly Func<int> _secondsLeft;
    readonly int _total;
    readonly Button _skip;

    public OverlayForm(Screen screen, int total, Func<int> secondsLeft, Action onSkip)
    {
        _total = total;
        _secondsLeft = secondsLeft;
        FormBorderStyle = FormBorderStyle.None;
        StartPosition = FormStartPosition.Manual;
        Bounds = screen.Bounds;
        BackColor = Color.FromArgb(12, 22, 34);
        ShowInTaskbar = false;
        TopMost = true;
        Opacity = 0;
        DoubleBuffered = true;

        _skip = new Button
        {
            Text = "Skip",
            AutoSize = false,
            Size = new Size(120, 40),
            FlatStyle = FlatStyle.Flat,
            ForeColor = Color.White,
            BackColor = Color.FromArgb(50, 255, 255, 255),
            Font = new Font("Segoe UI", 11f),
            TabStop = false,
        };
        _skip.FlatAppearance.BorderColor = Color.FromArgb(120, 255, 255, 255);
        _skip.Click += (_, _) => onSkip();
        Controls.Add(_skip);
    }

    protected override bool ShowWithoutActivation => true;

    protected override CreateParams CreateParams
    {
        get
        {
            var cp = base.CreateParams;
            cp.ExStyle |= WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | WS_EX_TOPMOST;
            return cp;
        }
    }

    protected override void OnLayout(LayoutEventArgs e)
    {
        base.OnLayout(e);
        _skip.Location = new Point((ClientSize.Width - _skip.Width) / 2, ClientSize.Height / 2 + 150);
    }

    protected override void OnPaint(PaintEventArgs e)
    {
        var g = e.Graphics;
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
        var cx = ClientSize.Width / 2f;
        var cy = ClientSize.Height / 2f;

        using var white = new SolidBrush(Color.White);
        using var dim = new SolidBrush(Color.FromArgb(180, 255, 255, 255));
        using var title = new Font("Segoe UI", 30f, FontStyle.Regular);
        using var sub = new Font("Segoe UI", 14f);
        using var number = new Font("Segoe UI Light", 34f);
        var center = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };

        g.DrawString("Look about 6 m away", title, white, cx, cy - 170, center);
        g.DrawString("Let your eyes rest on something far off.", sub, dim, cx, cy - 115, center);

        var left = _secondsLeft();
        var ring = new RectangleF(cx - 60, cy - 60 + 10, 120, 120);
        using var track = new Pen(Color.FromArgb(40, 255, 255, 255), 6);
        using var arc = new Pen(Color.FromArgb(220, 255, 255, 255), 6) { StartCap = LineCap.Round, EndCap = LineCap.Round };
        g.DrawEllipse(track, ring);
        var sweep = 360f * left / Math.Max(_total, 1);
        if (sweep > 0) g.DrawArc(arc, ring, -90, sweep);
        g.DrawString(left.ToString(), number, white, cx, cy + 10, center);
    }
}

/// <summary>Shows the overlay on every display, counts down, and fades in and out.</summary>
sealed class Overlay
{
    readonly List<OverlayForm> _forms = new();
    readonly System.Windows.Forms.Timer _timer = new() { Interval = 50 };
    DateTime _endsAt;
    Action? _onFinish, _onSkip;
    bool _closing;

    public bool IsShowing => _forms.Count > 0;

    public Overlay() => _timer.Tick += (_, _) => Step();

    public void Show(int seconds, Action onFinish, Action onSkip)
    {
        if (IsShowing) return;
        _onFinish = onFinish;
        _onSkip = onSkip;
        _closing = false;
        _endsAt = DateTime.Now.AddSeconds(seconds);
        foreach (var screen in Screen.AllScreens)
        {
            var f = new OverlayForm(screen, seconds, SecondsLeft, Skip);
            f.Show();
            _forms.Add(f);
        }
        _timer.Start();
    }

    int SecondsLeft() => Math.Max(0, (int)Math.Ceiling((_endsAt - DateTime.Now).TotalSeconds));

    void Step()
    {
        foreach (var f in _forms)
        {
            if (_closing) f.Opacity = Math.Max(0, f.Opacity - 0.08);
            else if (f.Opacity < 0.92) f.Opacity = Math.Min(0.92, f.Opacity + 0.05);
            f.Invalidate();
        }
        if (_closing && _forms.All(f => f.Opacity <= 0))
        {
            _timer.Stop();
            foreach (var f in _forms) f.Close();
            _forms.Clear();
            return;
        }
        if (!_closing && SecondsLeft() == 0)
        {
            var done = _onFinish;
            BeginClose();
            done?.Invoke();
        }
    }

    void Skip()
    {
        var skipped = _onSkip;
        BeginClose();
        skipped?.Invoke();
    }

    void BeginClose()
    {
        _closing = true;
        _onFinish = null;
        _onSkip = null;
    }
}
