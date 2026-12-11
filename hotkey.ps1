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
using System.Windows.Forms;
using System.Web.Script.Serialization;

public static class HeadingLevels {
  public static bool TryShift(string source, int offset, out string result) {
    var lines = source.Replace("\r\n", "\n").Replace('\r', '\n').Split('\n');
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
      int level = h.Groups[2].Length + offset;
      if (level < 1 || level > 6) { result = source; return false; }
      lines[i] = h.Groups[1].Value + new string('#', level) + lines[i].Substring(h.Groups[1].Length + h.Groups[2].Length);
    }
    result = String.Join("\n", lines); return true;
  }
}

public class HeadingPanel : Form {
  [DllImport("user32.dll")] static extern uint GetClipboardSequenceNumber();
  readonly NumericUpDown parentLevel = new NumericUpDown();
  readonly Label status = new Label();
  readonly Label adjustment = new Label();
  string original; uint sequence; int extra; bool setting;
  protected override bool ShowWithoutActivation { get { return true; } }
  public HeadingPanel() {
    Text = "墨桥 · 标题层级"; Width = 335; Height = 184; FormBorderStyle = FormBorderStyle.FixedToolWindow;
    StartPosition = FormStartPosition.Manual; TopMost = true; ShowInTaskbar = false;
    var area = Screen.PrimaryScreen.WorkingArea; Location = new System.Drawing.Point(area.Right - Width - 18, area.Bottom - Height - 18);
    var label = new Label { Text = "放在第几级标题下：", Left = 15, Top = 18, AutoSize = true };
    parentLevel.Left = 150; parentLevel.Top = 14; parentLevel.Width = 58; parentLevel.Minimum = 0; parentLevel.Maximum = 5;
    var minus = new Button { Text = "−1 级", Left = 15, Top = 52, Width = 75, Height = 30 };
    var plus = new Button { Text = "+1 级", Left = 95, Top = 52, Width = 75, Height = 30 };
    adjustment.Left = 180; adjustment.Top = 60; adjustment.AutoSize = true;
    status.Left = 15; status.Top = 95; status.Width = 290; status.Height = 43;
    Controls.AddRange(new Control[] { label, parentLevel, minus, plus, adjustment, status });
    parentLevel.ValueChanged += (s,e) => { if (!setting && original != null) Apply(); };
    minus.Click += (s,e) => { extra--; if (!Apply()) extra++; };
    plus.Click += (s,e) => { extra++; if (!Apply()) extra--; };
    FormClosing += (s,e) => { if (e.CloseReason == CloseReason.UserClosing) { e.Cancel = true; Hide(); } };
  }
  public void SetContent(string text, uint clipboardSequence) {
    original = text; sequence = clipboardSequence; extra = 0; setting = true; parentLevel.Value = 0; setting = false;
    adjustment.Text = "额外调整：0"; status.Text = "0 级表示不调整，可直接粘贴。";
  }
  public void OpenPanel() {
    if (original == null) { MessageBox.Show("请先选中内容，按 Ctrl + Shift + C 转换。", "墨桥"); return; }
    if (GetClipboardSequenceNumber() != sequence) { status.Text = "剪贴板已变化，请重新复制内容。"; }
    Show(); Activate();
  }
  bool Apply() {
    if (original == null) return false;
    if (GetClipboardSequenceNumber() != sequence) { status.Text = "剪贴板已变化，请重新复制内容。"; return false; }
    string result; int offset = (int)parentLevel.Value + extra;
    if (!HeadingLevels.TryShift(original, offset, out result)) {
      status.Text = "标题超出 1–6 级，请减小调整。"; return false;
    }
    try { Clipboard.SetText(result, TextDataFormat.UnicodeText); sequence = GetClipboardSequenceNumber(); }
    catch (Exception) { status.Text = "更新剪贴板失败，请重试。"; return false; }
    adjustment.Text = "额外调整：" + (extra > 0 ? "+" : "") + extra;
    status.Text = "已更新，返回 Obsidian 粘贴。"; return true;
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
    headingPanel = new HeadingPanel();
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
