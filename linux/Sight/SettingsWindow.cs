using System.Globalization;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Layout;
using Avalonia.Media;
using Sight.Core;

namespace Sight;

/// <summary>Settings: interval and break length, sound, what turns breaks off, work hours, start at login.</summary>
sealed class SettingsWindow : Window
{
    public SettingsWindow(SightSettings s, bool startsAtLogin, Action<SightSettings, bool> save)
    {
        Title = "Sight Settings";
        Width = 480;
        Height = 760;
        MinHeight = 360;
        CanResize = false;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;

        var interval = new NumericUpDown { Minimum = 1, Maximum = 120, Value = Math.Clamp(s.IntervalSeconds / 60, 1, 120), Width = 130, FormatString = "0" };
        var length = new NumericUpDown { Minimum = 10, Maximum = 120, Increment = 5, Value = Math.Clamp(s.BreakSeconds, 10, 120), Width = 130, FormatString = "0" };
        var sound = new CheckBox { Content = "Gentle sound when a break ends", IsChecked = s.SoundEnabled };
        var calls = new CheckBox { Content = "A video call is live (Zoom, Meet, Teams…)", IsChecked = s.PauseForCalls };
        var youTube = new CheckBox { Content = "YouTube is the window in front and video is playing", IsChecked = s.PauseForYouTube };
        var apps = new TextBox { AcceptsReturn = true, Height = 120, Text = string.Join("\n", s.PauseApps), TextWrapping = TextWrapping.NoWrap };
        var workHours = new CheckBox { Content = "Only remind me during work hours", IsChecked = s.WorkHours.Enabled };
        var names = CultureInfo.CurrentCulture.DateTimeFormat.AbbreviatedDayNames;   // Sunday first
        var days = Enumerable.Range(0, 7)
            .Select(i => new CheckBox { Content = names[i], IsChecked = s.WorkHours.Days.Contains((DayOfWeek)i), MinWidth = 0 })
            .ToArray();
        var from = new TimePicker { SelectedTime = TimeSpan.FromMinutes(s.WorkHours.StartMinute), ClockIdentifier = "24HourClock" };
        var to = new TimePicker { SelectedTime = TimeSpan.FromMinutes(s.WorkHours.EndMinute), ClockIdentifier = "24HourClock" };
        var atLogin = new CheckBox { Content = "Start Sight when I log in", IsChecked = startsAtLogin };

        void EnableHours()
        {
            var on = workHours.IsChecked == true;
            foreach (var d in days) d.IsEnabled = on;
            from.IsEnabled = to.IsEnabled = on;
        }
        workHours.IsCheckedChanged += (_, _) => EnableHours();
        EnableHours();

        var saveButton = new Button { Content = "Save", IsDefault = true };
        var cancel = new Button { Content = "Cancel", IsCancel = true };
        cancel.Click += (_, _) => Close();
        saveButton.Click += (_, _) =>
        {
            var hours = s.WorkHours with
            {
                Enabled = workHours.IsChecked == true,
                Days = Enumerable.Range(0, 7).Where(i => days[i].IsChecked == true).Select(i => (DayOfWeek)i).ToHashSet(),
                StartMinute = (int)(from.SelectedTime ?? TimeSpan.FromHours(9)).TotalMinutes,
                EndMinute = (int)(to.SelectedTime ?? TimeSpan.FromHours(18)).TotalMinutes,
            };
            var updated = s with
            {
                IntervalSeconds = (int)(interval.Value ?? 20) * 60,
                BreakSeconds = (int)(length.Value ?? 20),
                SoundEnabled = sound.IsChecked == true,
                PauseForCalls = calls.IsChecked == true,
                PauseForYouTube = youTube.IsChecked == true,
                PauseApps = (apps.Text ?? "").Split('\n').Select(l => l.Trim()).Where(l => l.Length > 0).ToList(),
                WorkHours = hours,
            };
            save(updated.Sanitized(), atLogin.IsChecked == true);
            Close();
        };

        static TextBlock Heading(string text) => new() { Text = text, FontWeight = FontWeight.SemiBold, Margin = new Thickness(0, 10, 0, 0) };
        static TextBlock Note(string text) => new() { Text = text, TextWrapping = TextWrapping.Wrap, Opacity = 0.7, FontSize = 12 };
        static StackPanel Row(params Control[] items)
        {
            var p = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            foreach (var i in items) { i.VerticalAlignment = VerticalAlignment.Center; p.Children.Add(i); }
            return p;
        }

        var dayRow = new WrapPanel();
        foreach (var d in days) { d.Margin = new Thickness(0, 0, 8, 0); dayRow.Children.Add(d); }

        var buttons = Row(saveButton, cancel);
        buttons.Margin = new Thickness(20, 10, 20, 16);
        DockPanel.SetDock(buttons, Dock.Bottom);
        var scroll = new ScrollViewer
        {
            Content = new StackPanel
            {
                Margin = new Thickness(20),
                Spacing = 8,
                Children =
                {
                    Heading("Breaks"),
                    Row(new TextBlock { Text = "Break every" }, interval, new TextBlock { Text = "minutes of screen time" }),
                    Row(new TextBlock { Text = "Break length" }, length, new TextBlock { Text = "seconds" }),
                    sound,
                    Heading("No breaks while"),
                    calls,
                    youTube,
                    new TextBlock { Text = "…any of these apps is open (one per line, start of the program name):", TextWrapping = TextWrapping.Wrap },
                    apps,
                    Note("A call counts while the camera or microphone is on in a call app or a meeting window. "
                         + "On Wayland, Sight can't see window titles, so a browser counts as a call while it uses the camera, "
                         + "and YouTube can't be told apart from other video."),
                    Heading("Work hours"),
                    workHours,
                    dayRow,
                    Row(new TextBlock { Text = "From", Width = 40 }, from),
                    Row(new TextBlock { Text = "To", Width = 40 }, to),
                    Heading(""),
                    atLogin,
                },
            },
        };
        // Save and Cancel stay in view on short screens; the rest scrolls.
        Content = new DockPanel { Children = { buttons, scroll } };
        Opened += (_, _) =>
        {
            if (Screens.ScreenFromWindow(this) is { } screen)
                Height = Math.Min(Height, screen.WorkingArea.Height / screen.Scaling - 60);
        };
    }
}
