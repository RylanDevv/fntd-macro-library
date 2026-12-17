# Reads enemy labels ("Name" above "hp / max") and the wave number from a picture. Windows PowerShell 5.1.
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Graphics.Imaging.SoftwareBitmap, Windows.Foundation, ContentType = WindowsRuntime]
$null = [Windows.Storage.Streams.InMemoryRandomAccessStream, Windows.Storage.Streams, ContentType = WindowsRuntime]
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class Pre {
  // white text -> black on white; everything else white. Optional integer upscale.
  public static Bitmap White(Bitmap src, int up) { return White(src, up, 225); }
  public static Bitmap White(Bitmap src, int up, int thr) { int W = src.Width, H = src.Height; var d = src.LockBits(new Rectangle(0,0,W,H), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb); byte[] px = new byte[d.Stride*H]; Marshal.Copy(d.Scan0, px, 0, px.Length); src.UnlockBits(d);
    var dst = new Bitmap(W*up, H*up, PixelFormat.Format32bppArgb); var e = dst.LockBits(new Rectangle(0,0,W*up,H*up), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb); byte[] o = new byte[e.Stride*H*up];
    for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { int i = y*d.Stride + x*4; bool w = px[i] > thr && px[i+1] > thr && px[i+2] > thr; byte v = w ? (byte)0 : (byte)255;
      for (int yy = 0; yy < up; yy++) for (int xx = 0; xx < up; xx++) { int j = (y*up+yy)*e.Stride + (x*up+xx)*4; o[j] = v; o[j+1] = v; o[j+2] = v; o[j+3] = 255; } }
    Marshal.Copy(o, 0, e.Scan0, o.Length); dst.UnlockBits(e); return dst; } }
"@
$script:asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Await($op, $type) { $t = $script:asTask.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(-1) | Out-Null; $t.Result }
$script:eng = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
function Ocr-Lines([System.Drawing.Bitmap]$bmp) {
  $ms = New-Object System.IO.MemoryStream; $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Bmp); $bytes = $ms.ToArray(); $ms.Dispose()
  $ras = New-Object Windows.Storage.Streams.InMemoryRandomAccessStream; $w = New-Object Windows.Storage.Streams.DataWriter($ras.GetOutputStreamAt(0)); $w.WriteBytes($bytes); [void](Await ($w.StoreAsync()) ([uint32])); [void](Await ($w.FlushAsync()) ([bool]))
  $dec = Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($ras)) ([Windows.Graphics.Imaging.BitmapDecoder]); $sb = Await ($dec.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
  $res = Await ($script:eng.RecognizeAsync($sb)) ([Windows.Media.Ocr.OcrResult]); $out = @()
  foreach ($l in $res.Lines) { $w0 = @($l.Words)[0]; $r = $w0.BoundingRect; $out += ,@([int][double]$r.X, [int][double]$r.Y, [int][double]$r.Height, $l.Text) }
  $ras.Dispose(); return ,$out }
# returns objects: wave text, and enemies @{name; hp; max}
function Read-Frame([System.Drawing.Bitmap]$frame, [int]$up = 1) {
  $pre = [Pre]::White($frame, $up); $lines = Ocr-Lines $pre; $pre.Dispose()
  $wave = ""; $enemies = @(); $nums = @(); $names = @()
  foreach ($l in $lines) { $t = $l[3].Trim()
    if ($t -match '^[WwNn]ave\s*(\d+)\s*/\s*(\d+)') { $wave = "$($Matches[1])/$($Matches[2])"; continue }
    $t2 = $t -replace '[Oo]', '0' -replace '[Il|]', '1' -replace 'S', '5' -replace 'B', '8'
    if ($t -match '^\s*[\dOoIlSB.,kK]+\s*/\s*[\dOoIlSB.,kK]+\s*$' -and $t2 -match '([\d.,]+[kK]?)\s*/\s*([\d.,]+[kK]?)') { $nums += ,@($l[0], $l[1], $l[2], $Matches[1], $Matches[2]); continue }
    if ($t -match '^[A-Za-z][A-Za-z .''\-]{2,30}$') { $names += ,@($l[0], $l[1], $l[2], $t) } }
  foreach ($n in $nums) { $best = $null; $bd = 99999
    foreach ($m in $names) { $dy = $n[1] - $m[1]; if ($dy -gt 4 -and $dy -lt ($m[2] * 4 + 30)) { $dx = [math]::Abs($n[0] - $m[0]); if ($dx -lt 500 -and ($dy + $dx / 4) -lt $bd) { $bd = $dy + $dx / 4; $best = $m } } }
    if ($best) { $enemies += ,@($best[3], $n[3], $n[4]) } }
  return @{ wave = $wave; enemies = $enemies; rawNames = $names.Count; rawNums = $nums.Count } }

