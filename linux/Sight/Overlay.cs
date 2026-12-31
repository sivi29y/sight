using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Avalonia.Platform;
using Avalonia.Threading;

namespace Sight;

/// <summary>The soft break screen on every display, with the countdown, Skip and Reset.</summary>
sealed class Overlay
{
    readonly List<Window> _windows = new();
    readonly List<(Ring Ring, TextBlock Seconds)> _counters = new();
    DispatcherTimer? _timer;
    DateTime _endsAt;
    int _total;
    Action? _onFinish, _onSkip, _onRestart;

    public bool IsShowing => _windows.Count > 0;

    public void Show(int seconds, Action onFinish, Action onSkip, Action onRestart)
    {
        if (IsShowing) return;
        _onFinish = onFinish;
        _onSkip = onSkip;
        _onRestart = onRestart;
        _total = seconds;
        _endsAt = DateTime.Now.AddSeconds(seconds);

        // A first window tells us the screens; then one window per screen.
        var first = MakeWindow();
        var screens = first.Screens.All;
        Place(first, screens.Count > 0 ? screens[0] : null);
        for (var i = 1; i < screens.Count; i++) Place(MakeWindow(), screens[i]);
        foreach (var w in _windows) w.Show();

        _timer = new DispatcherTimer(TimeSpan.FromMilliseconds(250), DispatcherPriority.Normal, (_, _) => Update());
        _timer.Start();
        Update();
    }

    void Place(Window w, Screen? screen)
    {
        if (screen != null)
        {
            w.Position = screen.Bounds.Position;
            w.Width = screen.Bounds.Width / screen.Scaling;
            w.Height = screen.Bounds.Height / screen.Scaling;
        }
        // Fullscreen covers panels and docks too.
        w.WindowState = WindowState.FullScreen;
    }

    /// <summary>Debug: the break screen's content, for drawing to an image.</summary>
    public Control PreviewContent(int secondsLeft, int total)
    {
        _total = total;
        _endsAt = DateTime.Now.AddSeconds(secondsLeft);
        var w = MakeWindow();
        _windows.Clear();
        var content = (Control)w.Content!;
        w.Content = null;
        foreach (var (ring, text) in _counters) { text.Text = secondsLeft.ToString(); ring.Fraction = (double)secondsLeft / total; }
        return new Border { Background = w.Background, Child = content };
    }

    Window MakeWindow()
    {
        var ring = new Ring { Width = 120, Height = 120 };
        var seconds = new TextBlock
        {
            FontSize = 44, FontWeight = FontWeight.Light, Foreground = Brushes.White,
            HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center,
        };
        _counters.Add((ring, seconds));

        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal, Spacing = 12, HorizontalAlignment = HorizontalAlignment.Center,
            Children = { MakeButton("Skip", Skip), MakeButton("Reset", Restart) },
        };

        var content = new StackPanel
        {
            Spacing = 28, HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center,
            Children =
            {
                new Eye { Width = 64, Height = 40, HorizontalAlignment = HorizontalAlignment.Center },
                new TextBlock
                {
                    Text = "Look about 6 m away", FontSize = 40, FontWeight = FontWeight.Medium,
                    Foreground = Brushes.White, HorizontalAlignment = HorizontalAlignment.Center,
                },
                new TextBlock
                {
                    Text = "Let your eyes rest on something far off.", FontSize = 18,
                    Foreground = new SolidColorBrush(Color.FromArgb(0xB3, 0xFF, 0xFF, 0xFF)),
                    HorizontalAlignment = HorizontalAlignment.Center,
                },
                new Grid { Width = 120, Height = 120, HorizontalAlignment = HorizontalAlignment.Center, Children = { ring, seconds } },
                buttons,
            },
        };

        var w = new Window
        {
            Title = "Sight break",
            WindowDecorations = WindowDecorations.None,
            Topmost = true,
            ShowInTaskbar = false,
            ShowActivated = false,   // typing keeps going to the app you were in
            CanResize = false,
            Background = new SolidColorBrush(Color.FromArgb(0xD9, 0x10, 0x12, 0x16)),
            TransparencyLevelHint = new[] { WindowTransparencyLevel.AcrylicBlur, WindowTransparencyLevel.Blur, WindowTransparencyLevel.Transparent },
            Content = content,
        };
        _windows.Add(w);
        return w;
    }

    static Button MakeButton(string text, Action action)
    {
        var button = new Button
        {
            Content = text, FontSize = 15, Padding = new Thickness(22, 8),
            Foreground = Brushes.White, Background = new SolidColorBrush(Color.FromArgb(0x33, 0xFF, 0xFF, 0xFF)),
        };
        button.Click += (_, _) => action();
        return button;
    }

    void Update()
    {
        var left = Math.Max(0, (int)Math.Ceiling((_endsAt - DateTime.Now).TotalSeconds));
        foreach (var (ring, text) in _counters)
        {
            text.Text = left.ToString();
            ring.Fraction = _total > 0 ? (double)left / _total : 0;
        }
        if (left <= 0)
        {
            var done = _onFinish;
            Close();
            done?.Invoke();
        }
    }

    void Skip() => End(_onSkip);
    void Restart() => End(_onRestart);

    /// <summary>A button was pressed: close first, then run its action.</summary>
    void End(Action? chosen)
    {
        Close();
        chosen?.Invoke();
    }

    void Close()
    {
        _timer?.Stop();
        _timer = null;
        _onFinish = _onSkip = _onRestart = null;
        foreach (var w in _windows) w.Close();
        _windows.Clear();
        _counters.Clear();
    }
}

/// <summary>The countdown ring.</summary>
sealed class Ring : Control
{
    double _fraction = 1;
    public double Fraction
    {
        get => _fraction;
        set { _fraction = Math.Clamp(value, 0, 1); InvalidateVisual(); }
    }

    public override void Render(DrawingContext ctx)
    {
        var r = Math.Min(Bounds.Width, Bounds.Height) / 2 - 3;
        var c = new Point(Bounds.Width / 2, Bounds.Height / 2);
        ctx.DrawEllipse(null, new Pen(new SolidColorBrush(Color.FromArgb(0x26, 0xFF, 0xFF, 0xFF)), 6), c, r, r);
        if (_fraction <= 0) return;
        var pen = new Pen(new SolidColorBrush(Color.FromArgb(0xD9, 0xFF, 0xFF, 0xFF)), 6, lineCap: PenLineCap.Round);
        if (_fraction >= 0.999) { ctx.DrawEllipse(null, pen, c, r, r); return; }
        var angle = _fraction * 2 * Math.PI;
        var start = new Point(c.X, c.Y - r);
        var end = new Point(c.X + r * Math.Sin(angle), c.Y - r * Math.Cos(angle));
        var g = new StreamGeometry();
        using (var s = g.Open())
        {
            s.BeginFigure(start, false);
            s.ArcTo(end, new Size(r, r), 0, angle > Math.PI, SweepDirection.Clockwise);
            s.EndFigure(false);
        }
        ctx.DrawGeometry(null, pen, g);
    }
}

/// <summary>A simple eye, like the app icon.</summary>
sealed class Eye : Control
{
    public override void Render(DrawingContext ctx)
    {
        double w = Bounds.Width, h = Bounds.Height;
        var pen = new Pen(new SolidColorBrush(Color.FromArgb(0xD9, 0xFF, 0xFF, 0xFF)), 2.5);
        var g = new StreamGeometry();
        using (var s = g.Open())
        {
            s.BeginFigure(new Point(2, h / 2), false);
            s.QuadraticBezierTo(new Point(w / 2, -h * 0.35), new Point(w - 2, h / 2));
            s.QuadraticBezierTo(new Point(w / 2, h * 1.35), new Point(2, h / 2));
            s.EndFigure(true);
        }
        ctx.DrawGeometry(null, pen, g);
        ctx.DrawEllipse(null, pen, new Point(w / 2, h / 2), h * 0.25, h * 0.25);
    }
}
