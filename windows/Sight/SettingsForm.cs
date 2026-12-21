using System.Globalization;
using Sight.Core;

namespace Sight;

/// <summary>Settings: break interval and length, sound, what turns breaks off, work hours, start at login.</summary>
sealed class SettingsForm : Form
{
    readonly NumericUpDown _interval = new() { Minimum = 1, Maximum = 120, Width = 70 };
    readonly NumericUpDown _length = new() { Minimum = 10, Maximum = 120, Increment = 5, Width = 70 };
    readonly CheckBox _sound = new() { Text = "Gentle sound when a break ends", AutoSize = true };
    readonly CheckBox _youTube = new() { Text = "No breaks while YouTube is open in a browser", AutoSize = true };
    readonly TextBox _apps = new() { Multiline = true, ScrollBars = ScrollBars.Vertical, Width = 380, Height = 130 };
    readonly CheckBox _workHours = new() { Text = "Only remind me during work hours", AutoSize = true };
    readonly CheckBox[] _days = new CheckBox[7];
    readonly DateTimePicker _from = TimePicker(), _to = TimePicker();
    readonly CheckBox _atLogin = new() { Text = "Start Sight when I sign in", AutoSize = true };

    public SettingsForm(SightSettings s, bool startsAtLogin, Action<SightSettings, bool> save)
    {
        Text = "Sight Settings";
        Icon = Store.AppIcon();
        FormBorderStyle = FormBorderStyle.FixedDialog;
        MaximizeBox = MinimizeBox = false;
        StartPosition = FormStartPosition.CenterScreen;
        AutoSize = true;
        AutoSizeMode = AutoSizeMode.GrowAndShrink;
        Font = new Font("Segoe UI", 9.5f);
        Padding = new Padding(16);

        var col = new FlowLayoutPanel { FlowDirection = FlowDirection.TopDown, AutoSize = true, WrapContents = false };
        Controls.Add(col);

        col.Controls.Add(Heading("Breaks"));
        col.Controls.Add(Row(new Label { Text = "Break every", AutoSize = true, Padding = new Padding(0, 6, 0, 0) }, _interval,
                             new Label { Text = "minutes of screen time", AutoSize = true, Padding = new Padding(0, 6, 0, 0) }));
        col.Controls.Add(Row(new Label { Text = "Break length", AutoSize = true, Padding = new Padding(0, 6, 0, 0) }, _length,
                             new Label { Text = "seconds", AutoSize = true, Padding = new Padding(0, 6, 0, 0) }));
        col.Controls.Add(_sound);

        col.Controls.Add(Heading("No breaks while"));
        col.Controls.Add(_youTube);
        col.Controls.Add(new Label { Text = "…any of these apps is open (one per line, start of the program name):", AutoSize = true });
        col.Controls.Add(_apps);

        col.Controls.Add(Heading("Work hours"));
        col.Controls.Add(_workHours);
        var days = new FlowLayoutPanel { AutoSize = true, WrapContents = false };
        var names = CultureInfo.CurrentCulture.DateTimeFormat.AbbreviatedDayNames;   // Sunday first
        for (var i = 0; i < 7; i++)
        {
            _days[i] = new CheckBox { Text = names[i], AutoSize = true };
            days.Controls.Add(_days[i]);
        }
        col.Controls.Add(days);
        col.Controls.Add(Row(new Label { Text = "From", AutoSize = true, Padding = new Padding(0, 6, 0, 0) }, _from,
                             new Label { Text = "to", AutoSize = true, Padding = new Padding(0, 6, 0, 0) }, _to));
        _workHours.CheckedChanged += (_, _) => EnableHours();

        col.Controls.Add(Heading(""));
        col.Controls.Add(_atLogin);

        var ok = new Button { Text = "Save", AutoSize = true, DialogResult = DialogResult.OK };
        var cancel = new Button { Text = "Cancel", AutoSize = true, DialogResult = DialogResult.Cancel };
        col.Controls.Add(Row(ok, cancel));
        AcceptButton = ok;
        CancelButton = cancel;

        // Fill in
        _interval.Value = Math.Clamp(s.IntervalSeconds / 60, 1, 120);
        _length.Value = Math.Clamp(s.BreakSeconds, 10, 120);
        _sound.Checked = s.SoundEnabled;
        _youTube.Checked = s.PauseForYouTube;
        _apps.Text = string.Join(Environment.NewLine, s.PauseApps);
        _workHours.Checked = s.WorkHours.Enabled;
        for (var i = 0; i < 7; i++) _days[i].Checked = s.WorkHours.Days.Contains((DayOfWeek)i);
        _from.Value = DateTime.Today.AddMinutes(s.WorkHours.StartMinute);
        _to.Value = DateTime.Today.AddMinutes(s.WorkHours.EndMinute);
        _atLogin.Checked = startsAtLogin;
        EnableHours();

        ok.Click += (_, _) =>
        {
            var updated = s with
            {
                IntervalSeconds = (int)_interval.Value * 60,
                BreakSeconds = (int)_length.Value,
                SoundEnabled = _sound.Checked,
                PauseForYouTube = _youTube.Checked,
                PauseApps = _apps.Lines.Select(l => l.Trim()).Where(l => l.Length > 0).Distinct().ToList(),
                WorkHours = new WorkHours
                {
                    Enabled = _workHours.Checked,
                    Days = Enumerable.Range(0, 7).Where(i => _days[i].Checked).Select(i => (DayOfWeek)i).ToHashSet(),
                    StartMinute = _from.Value.Hour * 60 + _from.Value.Minute,
                    EndMinute = _to.Value.Hour * 60 + _to.Value.Minute,
                },
            };
            save(updated, _atLogin.Checked);
            Close();
        };
        cancel.Click += (_, _) => Close();
    }

    void EnableHours()
    {
        foreach (var d in _days) d.Enabled = _workHours.Checked;
        _from.Enabled = _to.Enabled = _workHours.Checked;
    }

    static DateTimePicker TimePicker() => new() { Format = DateTimePickerFormat.Time, ShowUpDown = true, Width = 110 };

    static Label Heading(string text) => new()
    {
        Text = text, AutoSize = true, Font = new Font("Segoe UI Semibold", 10f), Padding = new Padding(0, 12, 0, 2),
    };

    static FlowLayoutPanel Row(params Control[] controls)
    {
        var row = new FlowLayoutPanel { AutoSize = true, WrapContents = false };
        row.Controls.AddRange(controls);
        return row;
    }
}
