$ErrorActionPreference = 'Stop'
$source = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'hotkey.ps1') -Encoding utf8
$match = [regex]::Match($source, '(?s)\$code = @''\r?\n(.*?)\r?\n''@')
if (-not $match.Success) { throw 'Cannot find heading implementation.' }
$test = @'
public static class HeadingTest {
  static void Check(bool ok) { if (!ok) throw new Exception("Heading test failed"); }
  static void Pump(int milliseconds) {
    var clock = System.Diagnostics.Stopwatch.StartNew();
    while (clock.ElapsedMilliseconds < milliseconds) { System.Windows.Forms.Application.DoEvents(); System.Threading.Thread.Sleep(10); }
  }
  [STAThread]
  public static int Main() {
    string text = "# A\n## B\n```js\n# code\n```\n$$\n# math\n$$\n> ### quoted";
    string result;
    Check(HeadingLevels.TryShift(text, 2, out result));
    Check(result.Contains("### A\n#### B"));
    Check(result.Contains("# code") && result.Contains("# math"));
    Check(result.Contains("> ##### quoted"));
    Check(!HeadingLevels.TryShift("###### Deep", 1, out result));
    Check(result == "###### Deep");
    Check(!HeadingLevels.TryShift("# A", -1, out result));
    Check(HeadingLevels.TryShift("### A", -1, out result) && result == "## A");
    string nested = "## A\n## B\n## C\n#### D\n#### E\n```\n# code\n```\n$$\n# math\n$$";
    Check(HeadingLevels.TryPlace(nested, 3, 0, out result));
    Check(result == "#### A\n#### B\n#### C\n###### D\n###### E\n```\n# code\n```\n$$\n# math\n$$");
    Check(HeadingLevels.TryPlace(nested, 3, -1, out result) && result.StartsWith("### A\n### B\n### C\n##### D"));
    Check(!HeadingLevels.TryPlace(nested, 3, 1, out result) && result == nested);
    Check(HeadingLevels.TryPlace("#### A\n##### B", 1, 0, out result) && result == "## A\n### B");
    Check(HeadingLevels.TryPlace("### A", 0, 1, out result) && result == "#### A");
    Check(HeadingLevels.TryPlace("### A", 0, 0, out result) && result == "### A");
    Check(HeadingLevels.TryPlace("plain\n```\n# code\n```", 5, 0, out result) && result == "plain\n```\n# code\n```");
    Check(!HeadingLevels.HasHeadings("plain\n```\n# code\n```\n$$\n# math\n$$"));
    Check(HeadingLevels.HasHeadings("```\n# code\n```\n> ## title"));
    Check(AutoHideSettings.DelayMilliseconds(false, 3) == 0);
    Check(AutoHideSettings.DelayMilliseconds(true, 3) == 3000);
    Check(AutoHideSettings.DelayMilliseconds(true, -1) == 1000);
    Check(AutoHideSettings.DelayMilliseconds(true, 99) == 30000);
    int hides = 0;
    using (var scheduler = new AutoHideScheduler(() => hides++)) {
      scheduler.Arm(false, 1); Check(!scheduler.IsRunning);
      scheduler.Arm(true, 1); Check(scheduler.IsRunning && scheduler.Interval == 1000);
      Pump(400); scheduler.Arm(true, 2); Check(scheduler.Interval == 2000);
      Pump(1100); Check(hides == 0 && scheduler.IsRunning);
      Pump(1100); Check(hides == 1 && !scheduler.IsRunning);
      scheduler.Arm(true, 1); scheduler.Cancel(); Pump(1100); Check(hides == 1);
    }
    return 0;
  }
}
'@
$base = Join-Path ([IO.Path]::GetTempPath()) ('inkbridge-heading-' + [guid]::NewGuid().ToString('N'))
$cs = $base + '.cs'; $exe = $base + '.exe'
try {
  Set-Content -LiteralPath $cs -Value ($match.Groups[1].Value + "`r`n" + $test) -Encoding utf8BOM
  $compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
  & $compiler /nologo /target:exe /reference:System.Windows.Forms.dll /reference:System.Drawing.dll /reference:System.Web.Extensions.dll "/out:$exe" $cs
  if ($LASTEXITCODE -ne 0) { throw 'Heading test compilation failed.' }
  & $exe
  if ($LASTEXITCODE -ne 0) { throw 'Heading test failed.' }
  'Heading tests passed'
} finally {
  Remove-Item -LiteralPath $cs,$exe -Force -ErrorAction SilentlyContinue
}
