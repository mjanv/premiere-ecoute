#!/usr/bin/env bash
# Launch a built exe on Windows, wait, capture its window to a PNG, kill it.
# usage: tools/shot.sh <exe> <out.png> [wait-seconds] [PLAYER_UI_PREVIEW value]
#   SHOT_CLICK=x,y  clicks there (pixels from the window's top-left) before the capture, to open a menu.
#   SHOT_WINDOW=title  captures the app's window of that title instead (`Soloist`), after the click.
#   The mouse pointer is otherwise moved off the window, so no hover state shows.
#   <exe> is a WSL path (copied to the Windows directory first, see tools/lib.sh) or a Windows path (C:\...) used as is.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
exe=$1; out=$2; wait=${3:-4}; preview=${4:-}
click=${SHOT_CLICK:-}
target=${SHOT_WINDOW:-}
if [[ $exe != [A-Za-z]:* ]]; then
  cp "$exe" "$(win_dir)/ui-shot.exe"
  exe=$(wslpath -w "$(win_dir)/ui-shot.exe")
fi
win_out=$(wslpath -w "$out")
powershell.exe -NoProfile -Command "
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System; using System.Runtime.InteropServices;
public class W { [DllImport(\"user32.dll\")] public static extern bool GetWindowRect(IntPtr h, out R r);
  [DllImport(\"user32.dll\")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport(\"user32.dll\")] public static extern bool SetProcessDPIAware();
  [DllImport(\"user32.dll\")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
  [DllImport(\"user32.dll\")] public static extern bool ShowWindow(IntPtr h, int cmd);
  [DllImport(\"user32.dll\")] public static extern bool SetCursorPos(int x, int y);
  [DllImport(\"user32.dll\", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport(\"user32.dll\")] public static extern void mouse_event(uint f, int x, int y, uint d, UIntPtr e);
  [StructLayout(LayoutKind.Sequential)] public struct R { public int L,T,Rr,B; } }
'@
[void][W]::SetProcessDPIAware()
\$env:PLAYER_UI_PREVIEW = '$preview'
\$p = Start-Process -FilePath '$exe' -PassThru
Start-Sleep -Seconds $wait
\$p.Refresh()
[void][W]::ShowWindow(\$p.MainWindowHandle, 9)
[void][W]::SetWindowPos(\$p.MainWindowHandle, [IntPtr](-1), 0, 0, 0, 0, 3)
[void][W]::SetForegroundWindow(\$p.MainWindowHandle)
Start-Sleep -Milliseconds 500
\$r = New-Object W+R
[void][W]::GetWindowRect(\$p.MainWindowHandle, [ref]\$r)
\$w = \$r.Rr - \$r.L; \$h = \$r.B - \$r.T
if (\$w -le 0) { Write-Host 'no window'; Stop-Process \$p -Force; exit 1 }
\$click = '$click'
if (\$click) {
  \$x, \$y = \$click.Split(',') | ForEach-Object { [int]\$_ }
  [void][W]::SetCursorPos(\$r.L + \$x, \$r.T + \$y)
  Start-Sleep -Milliseconds 200
  [W]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); [W]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds 300
}
\$target = '$target'
if (\$target) {
  \$h = [IntPtr]::Zero
  for (\$i = 0; \$i -lt 40 -and \$h -eq [IntPtr]::Zero; \$i++) { Start-Sleep -Milliseconds 250; \$h = [W]::FindWindow([NullString]::Value, \$target) }
  if (\$h -eq [IntPtr]::Zero) { Write-Host \"no window titled \$target\"; Stop-Process \$p -Force; exit 1 }
  # The main window is kept on top: put the target above it.
  [void][W]::SetWindowPos(\$h, [IntPtr](-1), 0, 0, 0, 0, 3)
  [void][W]::SetForegroundWindow(\$h)
  Start-Sleep -Milliseconds 500
  [void][W]::GetWindowRect(\$h, [ref]\$r)
  \$w = \$r.Rr - \$r.L; \$h = \$r.B - \$r.T
}
[void][W]::SetCursorPos(\$r.Rr + 40, \$r.T + 40)
Start-Sleep -Milliseconds 300
\$bmp = New-Object System.Drawing.Bitmap \$w, \$h
\$g = [System.Drawing.Graphics]::FromImage(\$bmp)
\$g.CopyFromScreen(\$r.L, \$r.T, 0, 0, \$bmp.Size)
\$bmp.Save('$win_out')
Stop-Process \$p -Force
Write-Host \"saved \${w}x\${h}\"
"
