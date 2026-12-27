Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Web.Extensions
$code = @'
using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Text.RegularExpressions;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;
using System.Web.Script.Serialization;

public static class HeadingLevels {
  static System.Collections.Generic.List<int> FindHeadings(string[] lines) {
    var headings = new System.Collections.Generic.List<int>();
    string fence = null; bool math = false;
    for (int i = 0; i < lines.Length; i++) {
      var f = Regex.Match(lines[i], @"^\s{0,3}(`{3,}|~{3,})");
      if (f.Success) {
        string mark = f.Groups[1].Value;
        if (fence == null && !math) fence = mark;
        else if (fence != null && mark[0] == fence[0] && mark.Length >= fence.Length) fence = null;
        continue;
      }
      if (fence != null) continue;
      if (Regex.IsMatch(lines[i], @"^\s*\$\$\s*$")) { math = !math; continue; }
      if (math) continue;
      var h = Regex.Match(lines[i], @"^( {0,3}(?:>\s?)*)(#{1,6})(\s+|$)");
      if (!h.Success) continue;
      headings.Add(i);
    }
    return headings;
  }
  static bool ShiftLines(string source, string[] lines, System.Collections.Generic.List<int> headings, int offset, out string result) {
    foreach (int i in headings) {
      var h = Regex.Match(lines[i], @"^( {0,3}(?:>\s?)*)(#{1,6})(\s+|$)");
      int level = h.Groups[2].Length + offset;
      if (level < 1 || level > 6) { result = source; return false; }
      lines[i] = h.Groups[1].Value + new string('#', level) + lines[i].Substring(h.Groups[1].Length + h.Groups[2].Length);
    }
    result = String.Join("\n", lines); return true;
  }
  public static bool TryShift(string source, int offset, out string result) {
    var lines = source.Replace("\r\n", "\n").Replace('\r', '\n').Split('\n');
    return ShiftLines(source, lines, FindHeadings(lines), offset, out result);
  }
  public static bool HasHeadings(string source) {
    return FindHeadings(source.Replace("\r\n", "\n").Replace('\r', '\n').Split('\n')).Count > 0;
  }
  public static bool TryPlace(string source, int parentLevel, int extra, out string result) {
    var lines = source.Replace("\r\n", "\n").Replace('\r', '\n').Split('\n');
    var headings = FindHeadings(lines);
    int highest = 7;
    foreach (int i in headings) {
      var h = Regex.Match(lines[i], @"^( {0,3}(?:>\s?)*)(#{1,6})(\s+|$)");
      highest = Math.Min(highest, h.Groups[2].Length);
    }
    // Zero means keep the original levels; nonzero selects a parent level.
    int offset = (parentLevel == 0 || headings.Count == 0 ? 0 : parentLevel + 1 - highest) + extra;
    return ShiftLines(source, lines, headings, offset, out result);
  }
}

public class SoftButton : Button {
  public Color Fill = Color.FromArgb(238, 231, 247);
  public Color Ink = Color.FromArgb(91, 61, 121);
  bool hover;
  public SoftButton() { FlatStyle = FlatStyle.Flat; FlatAppearance.BorderSize = 0; Cursor = Cursors.Hand; SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer, true); }
  protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
  protected override void OnMouseLeave(EventArgs e) { hover = false; Invalidate(); base.OnMouseLeave(e); }
  protected override void OnPaint(PaintEventArgs e) {
    e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
    e.Graphics.Clear(Parent != null ? Parent.BackColor : BackColor);
    using (var p = new GraphicsPath()) {
      int r = Math.Min((int)Math.Round(14 * e.Graphics.DpiX / 96), Height / 2 - 1); int d = Math.Max(2, r * 2);
      p.AddArc(0, 0, d, d, 180, 90); p.AddArc(Width-d-1, 0, d, d, 270, 90);
      p.AddArc(Width-d-1, Height-d-1, d, d, 0, 90); p.AddArc(0, Height-d-1, d, d, 90, 90); p.CloseFigure();
      using (var brush = new SolidBrush(hover ? ControlPaint.Light(Fill, .12f) : Fill)) e.Graphics.FillPath(brush, p);
    }
    TextRenderer.DrawText(e.Graphics, Text, Font, ClientRectangle, Ink, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);
    if (Focused && ShowFocusCues) ControlPaint.DrawFocusRectangle(e.Graphics, Rectangle.Inflate(ClientRectangle, -5, -5));
  }
}

public static class DisplaySetup {
  [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr context);
  [DllImport("user32.dll")] static extern bool SetProcessDPIAware();
  public static void EnableHighDpi() {
    try { if (SetProcessDpiAwarenessContext(new IntPtr(-4))) return; } catch (EntryPointNotFoundException) { }
    try { SetProcessDPIAware(); } catch (EntryPointNotFoundException) { }
  }
}

public static class AutoHideSettings {
  const string KeyPath = @"Software\InkBridge";
  public const int DefaultSeconds = 3;
  public static int ClampSeconds(int value) { return Math.Max(1, Math.Min(30, value)); }
  public static int DelayMilliseconds(bool enabled, int seconds) { return enabled ? ClampSeconds(seconds) * 1000 : 0; }
  public static void Load(out bool enabled, out int seconds) {
    enabled = false; seconds = DefaultSeconds;
    try {
      using (var key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(KeyPath)) {
        if (key == null) return;
        object flag = key.GetValue("HeadingAutoHide");
        object delay = key.GetValue("HeadingAutoHideSeconds");
        if (flag is int) enabled = (int)flag == 1;
        if (delay is int) seconds = ClampSeconds((int)delay);
      }
    } catch (Exception) { }
  }
  public static bool Save(bool enabled, int seconds) {
    try {
      using (var key = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(KeyPath)) {
        key.SetValue("HeadingAutoHide", enabled ? 1 : 0, Microsoft.Win32.RegistryValueKind.DWord);
        key.SetValue("HeadingAutoHideSeconds", ClampSeconds(seconds), Microsoft.Win32.RegistryValueKind.DWord);
      }
      return true;
    } catch (Exception) { return false; }
  }
}

public sealed class AutoHideScheduler : IDisposable {
  readonly System.Windows.Forms.Timer timer = new System.Windows.Forms.Timer();
  readonly Action hide;
  public AutoHideScheduler(Action hideAction) {
    hide = hideAction;
    timer.Tick += (s,e) => { timer.Stop(); hide(); };
  }
  public bool IsRunning { get { return timer.Enabled; } }
  public int Interval { get { return timer.Interval; } }
  public void Arm(bool enabled, int seconds) {
    timer.Stop();
    int delay = AutoHideSettings.DelayMilliseconds(enabled, seconds);
    if (delay > 0) { timer.Interval = delay; timer.Start(); }
  }
  public void Cancel() { timer.Stop(); }
  public void Dispose() { timer.Stop(); timer.Dispose(); }
}

public class HeadingPanel : Form {
  [DllImport("user32.dll")] static extern uint GetClipboardSequenceNumber();
  [DllImport("user32.dll")] static extern bool ReleaseCapture();
  [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr handle, int message, int wparam, int lparam);
  readonly NumericUpDown parentLevel = new NumericUpDown();
  readonly Label status = new Label();
  readonly Label adjustment = new Label();
  readonly CheckBox autoHide = new CheckBox();
  readonly NumericUpDown autoHideSeconds = new NumericUpDown();
  readonly AutoHideScheduler autoHideTimer;
  Image logo;
  string original; uint sequence; int extra; int lastParent; bool setting;
  protected override bool ShowWithoutActivation { get { return true; } }
  public HeadingPanel(string directory) {
    autoHideTimer = new AutoHideScheduler(() => Hide());
    Text = "墨桥 · 标题层级"; ClientSize = new Size(356, 326); FormBorderStyle = FormBorderStyle.None;
    AutoScaleMode = AutoScaleMode.None; BackColor = Color.FromArgb(250, 248, 252); Font = new Font("Microsoft YaHei UI", 9F);
    StartPosition = FormStartPosition.Manual; TopMost = true; ShowInTaskbar = false;
    var area = Screen.PrimaryScreen.WorkingArea; Location = new System.Drawing.Point(area.Right - Width - 18, area.Bottom - Height - 18);
    var header = new Panel { Dock = DockStyle.Top, Height = 69, BackColor = Color.FromArgb(48, 33, 64) };
    var logoBox = new PictureBox { Left = 17, Top = 15, Width = 39, Height = 39, SizeMode = PictureBoxSizeMode.Zoom };
    try { using (var image = Image.FromFile(Path.Combine(directory, "favicon.png"))) { logo = new Bitmap(image); } logoBox.Image = logo; } catch (Exception) { }
    var title = new Label { Text = "墨桥 · 标题层级", Left = 67, Top = 13, AutoSize = true, ForeColor = Color.White, BackColor = Color.Transparent, Font = new Font("Microsoft YaHei UI", 11F, FontStyle.Bold) };
    var subtitle = new Label { Text = "让补充的内容，恰好归位", Left = 68, Top = 40, AutoSize = true, ForeColor = Color.FromArgb(225, 215, 233), BackColor = Color.Transparent, Font = new Font("Microsoft YaHei UI", 9F) };
    var close = new SoftButton { Text = "×", Left = 311, Top = 16, Width = 29, Height = 29, Fill = Color.FromArgb(72, 54, 90), Ink = Color.White, Font = new Font("Microsoft YaHei UI", 13F) };
    close.Click += (s,e) => { autoHideTimer.Cancel(); Hide(); };
    MouseEventHandler drag = (s,e) => { if (e.Button == MouseButtons.Left) { ReleaseCapture(); SendMessage(Handle, 0xA1, 2, 0); } };
    header.MouseDown += drag; title.MouseDown += drag; subtitle.MouseDown += drag; logoBox.MouseDown += drag;
    header.Controls.AddRange(new Control[] { logoBox, title, subtitle, close });
    var label = new Label { Text = "放在第几级标题下？", Left = 19, Top = 87, AutoSize = true, ForeColor = Color.FromArgb(49, 39, 59), Font = new Font("Microsoft YaHei UI", 10F, FontStyle.Bold) };
    var hint = new Label { Text = "填 2：最高级标题变为三级", Left = 20, Top = 116, AutoSize = true, ForeColor = Color.FromArgb(86, 75, 96), Font = new Font("Microsoft YaHei UI", 9F) };
    parentLevel.Left = 271; parentLevel.Top = 89; parentLevel.Width = 62; parentLevel.Height = 31; parentLevel.Minimum = 0; parentLevel.Maximum = 5;
    parentLevel.Font = new Font("Microsoft YaHei UI", 10F, FontStyle.Bold); parentLevel.ForeColor = Color.FromArgb(86, 55, 119); parentLevel.TextAlign = HorizontalAlignment.Center;
    var minus = new SoftButton { Text = "−  1 级", Left = 19, Top = 150, Width = 93, Height = 39, Font = new Font("Microsoft YaHei UI", 9.5F, FontStyle.Bold) };
    var plus = new SoftButton { Text = "+  1 级", Left = 119, Top = 150, Width = 93, Height = 39, Fill = Color.FromArgb(112, 78, 148), Ink = Color.White, Font = new Font("Microsoft YaHei UI", 9.5F, FontStyle.Bold) };
    adjustment.Left = 222; adjustment.Top = 160; adjustment.AutoSize = true; adjustment.ForeColor = Color.FromArgb(86, 75, 96); adjustment.Font = new Font("Microsoft YaHei UI", 9F);
    autoHide.Text = "调整后自动关闭"; autoHide.Left = 20; autoHide.Top = 207; autoHide.AutoSize = true;
    autoHide.ForeColor = Color.FromArgb(49, 39, 59); autoHide.Font = new Font("Microsoft YaHei UI", 9F);
    autoHideSeconds.Left = 216; autoHideSeconds.Top = 203; autoHideSeconds.Width = 55;
    autoHideSeconds.Minimum = 1; autoHideSeconds.Maximum = 30; autoHideSeconds.TextAlign = HorizontalAlignment.Center;
    autoHideSeconds.Font = new Font("Microsoft YaHei UI", 9F);
    var secondsLabel = new Label { Text = "秒", Left = 278, Top = 207, AutoSize = true, ForeColor = Color.FromArgb(86, 75, 96), Font = new Font("Microsoft YaHei UI", 9F) };
    status.Left = 20; status.Top = 255; status.Width = 318; status.Height = 50; status.ForeColor = Color.FromArgb(86, 70, 101); status.Font = new Font("Microsoft YaHei UI", 9F);
    Controls.AddRange(new Control[] { header, label, hint, parentLevel, minus, plus, adjustment, autoHide, autoHideSeconds, secondsLabel, status });
    float scale; using (var graphics = Graphics.FromHwnd(IntPtr.Zero)) { scale = graphics.DpiX / 96F; }
    if (Math.Abs(scale - 1F) > 0.01F) {
      ScaleChildrenForDpi(this, scale);
      ClientSize = new Size((int)Math.Round(356 * scale), (int)Math.Round(326 * scale));
      Location = new Point(area.Right - Width - 18, area.Bottom - Height - 18);
    }
    UpdateRoundRegion();
    bool enabled; int seconds; AutoHideSettings.Load(out enabled, out seconds);
    autoHide.Checked = enabled; autoHideSeconds.Value = seconds; autoHideSeconds.Enabled = enabled;
    autoHide.CheckedChanged += (s,e) => {
      autoHideTimer.Cancel(); autoHideSeconds.Enabled = autoHide.Checked;
      if (!AutoHideSettings.Save(autoHide.Checked, (int)autoHideSeconds.Value)) status.Text = "保存设置失败，下次启动可能需要重新设置。";
    };
    autoHideSeconds.ValueChanged += (s,e) => {
      autoHideTimer.Cancel();
      if (!AutoHideSettings.Save(autoHide.Checked, (int)autoHideSeconds.Value)) status.Text = "保存设置失败，下次启动可能需要重新设置。";
    };
    parentLevel.ValueChanged += (s,e) => {
      if (setting || original == null) return;
      if (Apply()) lastParent = (int)parentLevel.Value;
      else { setting = true; parentLevel.Value = lastParent; setting = false; }
    };
    minus.Click += (s,e) => { extra--; if (!Apply()) extra++; };
    plus.Click += (s,e) => { extra++; if (!Apply()) extra--; };
    FormClosing += (s,e) => { if (e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; autoHideTimer.Cancel(); Hide(); } };
  }
  static void ScaleChildrenForDpi(Control parent, float factor) {
    foreach (Control child in parent.Controls) {
      int x = (int)Math.Round(child.Left * factor), y = (int)Math.Round(child.Top * factor);
      if (child.AutoSize) child.SetBounds(x, y, 0, 0, BoundsSpecified.Location);
      else child.SetBounds(x, y, (int)Math.Round(child.Width * factor), (int)Math.Round(child.Height * factor));
      if (child is Panel) ScaleChildrenForDpi(child, factor);
    }
  }
  protected override void OnResize(EventArgs e) { base.OnResize(e); UpdateRoundRegion(); }
  protected override void OnHandleCreated(EventArgs e) { base.OnHandleCreated(e); UpdateRoundRegion(); }
  void UpdateRoundRegion() {
    if (!IsHandleCreated || Width < 32 || Height < 32) return;
    using (var shape = new GraphicsPath()) {
      int d; using (var graphics = CreateGraphics()) { d = Math.Max(28, (int)Math.Round(28 * graphics.DpiX / 96)); }
      d = Math.Min(d, Math.Min(Width-1, Height-1));
      shape.AddArc(0,0,d,d,180,90); shape.AddArc(Width-d-1,0,d,d,270,90); shape.AddArc(Width-d-1,Height-d-1,d,d,0,90); shape.AddArc(0,Height-d-1,d,d,90,90); shape.CloseFigure();
      var previous = Region; Region = new Region(shape); if (previous != null) previous.Dispose();
    }
  }
  protected override void Dispose(bool disposing) { if (disposing) { autoHideTimer.Dispose(); if (logo != null) { logo.Dispose(); logo = null; } } base.Dispose(disposing); }
  public void SetContent(string text, uint clipboardSequence) {
    autoHideTimer.Cancel();
    original = text; sequence = clipboardSequence; extra = 0; lastParent = 0; setting = true; parentLevel.Value = 0; setting = false;
    adjustment.Text = "额外调整：0"; status.Text = "0 级表示不调整，可直接粘贴。";
  }
  public void OpenPanel() {
    autoHideTimer.Cancel();
    if (original == null) { MessageBox.Show("请先选中内容，按 Ctrl + Shift + C 转换。", "墨桥"); return; }
    if (GetClipboardSequenceNumber() != sequence) { status.Text = "剪贴板已变化，请重新复制内容。"; }
    Show(); Activate();
  }
  bool Apply() {
    autoHideTimer.Cancel();
    if (original == null) return false;
    if (GetClipboardSequenceNumber() != sequence) { status.Text = "剪贴板已变化，请重新复制内容。"; return false; }
    if (!HeadingLevels.HasHeadings(original)) { status.Text = "这段内容没有可调整的标题。"; return false; }
    string result;
    if (!HeadingLevels.TryPlace(original, (int)parentLevel.Value, extra, out result)) {
      status.Text = "标题超出 1–6 级，请减小调整。"; return false;
    }
    try { Clipboard.SetText(result, TextDataFormat.UnicodeText); sequence = GetClipboardSequenceNumber(); }
    catch (Exception) { status.Text = "更新剪贴板失败，请重试。"; return false; }
    adjustment.Text = "额外调整：" + (extra > 0 ? "+" : "") + extra;
    status.Text = "已更新，返回 Obsidian 粘贴。";
    autoHideTimer.Arm(autoHide.Checked, (int)autoHideSeconds.Value);
    return true;
  }
}

public class InkBridgeHotkey : NativeWindow, IDisposable {
  [DllImport("user32.dll", SetLastError=true)] static extern bool RegisterHotKey(IntPtr h, int id, uint modifiers, uint key);
  [DllImport("user32.dll")] static extern bool UnregisterHotKey(IntPtr h, int id);
  [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
  [DllImport("user32.dll")] static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
  [DllImport("user32.dll")] static extern uint GetClipboardSequenceNumber();
  [DllImport("user32.dll", SetLastError=true)] static extern bool OpenClipboard(IntPtr owner);
  [DllImport("user32.dll")] static extern bool CloseClipboard();
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern uint RegisterClipboardFormat(string format);
  [DllImport("user32.dll")] static extern IntPtr GetClipboardData(uint format);
  [DllImport("kernel32.dll", SetLastError=true)] static extern IntPtr GlobalLock(IntPtr memory);
  [DllImport("kernel32.dll")] static extern bool GlobalUnlock(IntPtr memory);
  [DllImport("kernel32.dll")] static extern UIntPtr GlobalSize(IntPtr memory);
  const int WM_HOTKEY = 0x0312;
  readonly NotifyIcon tray;
  readonly System.Drawing.Icon customIcon;
  readonly System.Windows.Forms.Timer timer;
  readonly string script;
  readonly HeadingPanel headingPanel;
  int stage, ticks;
  uint previous;
  bool registered;
  bool adjustRegistered;
  public InkBridgeHotkey(string directory) {
    script = Path.Combine(directory, "clipboard-convert.js");
    headingPanel = new HeadingPanel(directory);
    CreateHandle(new CreateParams());
    tray = new NotifyIcon();
    string iconPath = Path.Combine(directory, "app-icon.ico");
    if (File.Exists(iconPath)) {
      try { using (var stream = File.OpenRead(iconPath)) { using (var icon = new System.Drawing.Icon(stream)) { customIcon = (System.Drawing.Icon)icon.Clone(); } } }
      catch (Exception) { customIcon = null; }
    }
    tray.Icon = customIcon ?? System.Drawing.SystemIcons.Application;
    tray.Text = "\u58a8\u6865\u5feb\u6377\u952e";
    var menu = new ContextMenuStrip();
    menu.Items.Add("\u9009\u62e9\u56fe\u7247\u4fdd\u5b58\u7684\u4ed3\u5e93", null, (s,e) => ChooseVault(true));
    menu.Items.Add("\u9000\u51fa\u58a8\u6865\u5feb\u6377\u952e", null, (s,e) => Application.Exit());
    tray.ContextMenuStrip = menu;
    timer = new System.Windows.Forms.Timer(); timer.Interval = 100; timer.Tick += Tick;
    registered = RegisterHotKey(Handle, 1, 0x0002 | 0x0004 | 0x4000, 0x43);
    if (!registered) {
      MessageBox.Show("Ctrl + Shift + C \u5df2\u88ab\u5176\u4ed6\u8f6f\u4ef6\u5360\u7528\uff0c\u8bf7\u5173\u95ed\u5360\u7528\u8be5\u5feb\u6377\u952e\u7684\u8f6f\u4ef6\u540e\u91cd\u8bd5\u3002", "\u58a8\u6865");
      return;
    }
    adjustRegistered = RegisterHotKey(Handle, 2, 0x0002 | 0x0004 | 0x4000, 0x56);
    tray.Visible = true;
    if (!adjustRegistered) Tip("Ctrl + Shift + V 已被占用，标题浮窗暂不可用；复制功能仍可使用。");
    else Tip("\u5df2\u542f\u52a8\uff1a\u9009\u4e2d\u5185\u5bb9\u540e\u6309 Ctrl + Shift + C\uff0c\u518d\u6309 Ctrl + V \u7c98\u8d34\u3002");
  }
  public bool Ready { get { return registered; } }
  // CF_HTML is specified as UTF-8, regardless of the Windows ANSI code page.
  // WinForms' HTML text conversion can decode those bytes using the latter.
  static string ReadClipboardHtml() {
    if (!OpenClipboard(IntPtr.Zero)) return "";
    try {
      IntPtr handle = GetClipboardData(RegisterClipboardFormat("HTML Format"));
      if (handle == IntPtr.Zero) return "";
      ulong size = GlobalSize(handle).ToUInt64();
      if (size == 0 || size > Int32.MaxValue) return "";
      IntPtr pointer = GlobalLock(handle);
      if (pointer == IntPtr.Zero) return "";
      try {
        byte[] bytes = new byte[(int)size];
        Marshal.Copy(pointer, bytes, 0, bytes.Length);
        int end = Array.IndexOf(bytes, (byte)0);
        return new UTF8Encoding(false, true).GetString(bytes, 0, end < 0 ? bytes.Length : end);
      } finally { GlobalUnlock(handle); }
    } catch (DecoderFallbackException) { return ""; }
    finally { CloseClipboard(); }
  }
  void Tip(string text) { tray.ShowBalloonTip(2500, "\u58a8\u6865", text, ToolTipIcon.Info); }
  static bool ValidVault(string path) { return !String.IsNullOrEmpty(path) && Directory.Exists(Path.Combine(path, ".obsidian")); }
  static string ChooseVault(bool force) {
    using (var key = Microsoft.Win32.Registry.CurrentUser.OpenSubKey(@"Software\InkBridge")) {
      string saved = key == null ? null : key.GetValue("ImageVault") as string;
      if (!force && ValidVault(saved)) return saved;
    }
    var found = new System.Collections.Generic.List<string>();
    try {
      string config = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "obsidian", "obsidian.json");
      var json = new JavaScriptSerializer().DeserializeObject(File.ReadAllText(config)) as System.Collections.Generic.Dictionary<string,object>;
      var vaults = json["vaults"] as System.Collections.Generic.Dictionary<string,object>;
      foreach (var value in vaults.Values) {
        var item = value as System.Collections.Generic.Dictionary<string,object>;
        object raw; string path = item != null && item.TryGetValue("path", out raw) ? raw as string : null;
        if (ValidVault(path) && !found.Contains(path)) found.Add(path);
      }
    } catch (Exception) { }
    string selected = !force && found.Count == 1 ? found[0] : null;
    if (selected == null) {
      using (var dialog = new FolderBrowserDialog()) {
        dialog.Description = "\u9009\u62e9 Obsidian \u4ed3\u5e93\u6587\u4ef6\u5939\uff0c\u7528\u4e8e\u4fdd\u5b58\u56fe\u7247";
        if (dialog.ShowDialog() != DialogResult.OK) return null;
        selected = dialog.SelectedPath;
      }
      if (!ValidVault(selected)) { MessageBox.Show("\u8bf7\u9009\u62e9\u542b .obsidian \u7684 Obsidian \u4ed3\u5e93\u6587\u4ef6\u5939\u3002", "\u58a8\u6865"); return null; }
    }
    using (var key = Microsoft.Win32.Registry.CurrentUser.CreateSubKey(@"Software\InkBridge")) key.SetValue("ImageVault", selected);
    return selected;
  }
  string RunConverter(System.Collections.Generic.Dictionary<string,string> data, out string error, out int status) {
    var serializer = new JavaScriptSerializer(); serializer.MaxJsonLength = Int32.MaxValue;
    using (var p = new Process()) {
      p.StartInfo.FileName = "node.exe";
      p.StartInfo.Arguments = "\"" + script + "\""; p.StartInfo.UseShellExecute = false; p.StartInfo.CreateNoWindow = true;
      p.StartInfo.RedirectStandardInput = true; p.StartInfo.RedirectStandardOutput = true; p.StartInfo.RedirectStandardError = true;
      p.StartInfo.StandardOutputEncoding = Encoding.UTF8; p.StartInfo.StandardErrorEncoding = Encoding.UTF8;
      p.Start(); byte[] bytes = Encoding.UTF8.GetBytes(serializer.Serialize(data));
      p.StandardInput.BaseStream.Write(bytes, 0, bytes.Length); p.StandardInput.Close();
      string result = p.StandardOutput.ReadToEnd(); error = p.StandardError.ReadToEnd(); p.WaitForExit(); status = p.ExitCode;
      return result;
    }
  }
  protected override void WndProc(ref Message m) {
    if (m.Msg == WM_HOTKEY && m.WParam.ToInt32() == 1 && stage == 0) { stage = 1; ticks = 0; timer.Start(); }
    else if (m.Msg == WM_HOTKEY && m.WParam.ToInt32() == 2 && stage == 0) headingPanel.OpenPanel();
    base.WndProc(ref m);
  }
  void Tick(object sender, EventArgs e) {
    if (++ticks > 50) { timer.Stop(); stage = 0; Tip("\u590d\u5236\u8d85\u65f6\uff0c\u8bf7\u91cd\u8bd5\u3002"); return; }
    if (stage == 1) {
      if ((GetAsyncKeyState(0x10) & 0x8000) != 0 || (GetAsyncKeyState(0x11) & 0x8000) != 0 || (GetAsyncKeyState(0x43) & 0x8000) != 0) return;
      previous = GetClipboardSequenceNumber();
      keybd_event(0x11,0,0,UIntPtr.Zero); keybd_event(0x43,0,0,UIntPtr.Zero);
      keybd_event(0x43,0,2,UIntPtr.Zero); keybd_event(0x11,0,2,UIntPtr.Zero);
      stage = 2; ticks = 0; return;
    }
    if (stage != 2 || GetClipboardSequenceNumber() == previous) return;
    timer.Stop(); stage = 0;
    uint copied = GetClipboardSequenceNumber();
    try {
      string plain = Clipboard.ContainsText(TextDataFormat.UnicodeText) ? Clipboard.GetText(TextDataFormat.UnicodeText) : "";
      string html = ReadClipboardHtml();
      string bitmap = "";
      if (Clipboard.ContainsImage()) using (var picture = Clipboard.GetImage()) using (var buffer = new MemoryStream()) {
        if (picture != null) { picture.Save(buffer, System.Drawing.Imaging.ImageFormat.Png); bitmap = Convert.ToBase64String(buffer.ToArray()); }
      }
      if (String.IsNullOrWhiteSpace(plain) && String.IsNullOrWhiteSpace(html)) { Tip(bitmap.Length > 0 ? "\u56fe\u7247\u5df2\u590d\u5236\uff0c\u53ef\u76f4\u63a5\u5728 Obsidian \u7c98\u8d34\u3002" : "\u6ca1\u6709\u53ef\u8f6c\u6362\u7684\u6587\u672c\u3002"); return; }
      var data = new System.Collections.Generic.Dictionary<string,string>(); data["text"] = plain; data["html"] = html;
      data["bitmap"] = bitmap;
      string error; int status; string result = RunConverter(data, out error, out status);
      if (status != 0 && error.Contains("INKBRIDGE_NEEDS_VAULT")) {
        string vault = ChooseVault(false);
        if (vault == null) { Tip("\u5df2\u4fdd\u7559\u539f\u5185\u5bb9\uff0c\u8bf7\u9009\u62e9\u4ed3\u5e93\u540e\u91cd\u8bd5\u3002"); return; }
        data["vault"] = vault; result = RunConverter(data, out error, out status);
      }
      if (status != 0 && error.Contains("INKBRIDGE_IMAGE_ONLY")) { Tip("\u56fe\u7247\u5df2\u590d\u5236\uff0c\u53ef\u76f4\u63a5\u5728 Obsidian \u7c98\u8d34\u3002"); return; }
      if (status != 0 && error.Contains("INKBRIDGE_IMAGE_UNAVAILABLE")) { Tip("\u90e8\u5206\u56fe\u7247\u65e0\u6cd5\u83b7\u53d6\uff0c\u5df2\u4fdd\u7559\u539f\u5185\u5bb9\u3002"); return; }
      if (status != 0 || String.IsNullOrWhiteSpace(result)) throw new Exception(error);
      if (GetClipboardSequenceNumber() != copied) { Tip("\u526a\u8d34\u677f\u5df2\u53d8\u5316\uff0c\u672a\u8986\u76d6\u65b0\u5185\u5bb9\u3002"); return; }
      Clipboard.SetText(result, TextDataFormat.UnicodeText);
      headingPanel.SetContent(result, GetClipboardSequenceNumber());
      Tip("\u8f6c\u6362\u5b8c\u6210\uff0c\u6309 Ctrl + V \u7c98\u8d34\u3002");
    } catch (Exception) { Tip("\u8f6c\u6362\u5931\u8d25\uff0c\u5df2\u4fdd\u7559\u539f\u590d\u5236\u5185\u5bb9\u3002"); }
  }
  public void Dispose() { timer.Stop(); if (registered) UnregisterHotKey(Handle, 1); if (adjustRegistered) UnregisterHotKey(Handle, 2); headingPanel.Dispose(); tray.Visible = false; tray.Dispose(); if (customIcon != null) customIcon.Dispose(); DestroyHandle(); }
}
'@
Add-Type -TypeDefinition $code -ReferencedAssemblies System.Windows.Forms,System.Drawing,System.Web.Extensions
[DisplaySetup]::EnableHighDpi()
$created = $false
$mutex = New-Object System.Threading.Mutex($true, 'InkBridgeHotkey', [ref]$created)
if (-not $created) { [System.Windows.Forms.MessageBox]::Show('Ink Bridge is already running.') | Out-Null; return }
try {
  $app = [InkBridgeHotkey]::new($PSScriptRoot)
  if ($app.Ready) { [System.Windows.Forms.Application]::Run() }
} finally {
  if ($app) { $app.Dispose() }
  $mutex.ReleaseMutex(); $mutex.Dispose()
}
