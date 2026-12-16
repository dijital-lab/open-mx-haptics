# Draws the Open MX Haptics icon and writes open-mx-haptics.ico next to this
# script: the contour of a mouse seen from above, its left edge echoing outward. The drawing
# is vector, so each size is rendered on its own rather than scaled down, and
# the small sizes drop the detail that would only turn to mud.
param([string]$Out = (Join-Path $PSScriptRoot 'open-mx-haptics.ico'))

Add-Type -AssemblyName PresentationCore, PresentationFramework, WindowsBase
$M = [Windows.Media.Geometry]
function New-Stroke([string]$path, [double]$width) {
  $pen = New-Object Windows.Media.Pen ([Windows.Media.Brushes]::Black), $width
  $pen.StartLineCap = 'Round'; $pen.EndLineCap = 'Round'; $pen.LineJoin = 'Round'
  $M::Parse($path).GetWidenedPathGeometry($pen)
}
function New-Pill([double]$x, [double]$y, [double]$w, [double]$h) {
  New-Object Windows.Media.RectangleGeometry (New-Object Windows.Rect $x, $y, $w, $h), ($w / 2), ($w / 2)
}

# All coordinates are on a 256 x 256 board.
$body = 'M 62,62 C 62,38 78,22 104,22 C 132,22 150,38 152,64 L 158,152 C 160,202 138,236 102,236 ' +
  'C 78,236 60,224 48,204 C 36,190 22,176 22,154 C 22,134 36,120 52,114 C 58,110 62,104 62,94 Z'

function New-Frame([int]$size) {
  $small = $size -le 24
  # A contour drawing: only the two wheels are solid, so they stand out.
  $line = if ($small) { 22 } elseif ($size -le 32) { 14 } else { 10 }
  $seam = if ($size -le 32) { 9 } else { 6 }
  $parts = @(New-Stroke $body $line)
  if ($small) {
    $parts += (New-Pill 95 46 24 56), (New-Pill 58 138 24 42)
  } else {
    $parts += (New-Stroke 'M 107,24 L 107,40' $seam),                  # between the two buttons
      (New-Stroke 'M 107,108 L 107,113' $seam),
      (New-Stroke 'M 64,103 Q 107,124 153,103' $seam),                 # where the buttons end
      (New-Stroke 'M 66,111 C 69,120 71,128 71,136' $seam), (New-Stroke 'M 64,186 C 65,198 69,206 73,211 C 76,204 78,196 78,186' $seam),            # the thumb rest
      (New-Pill 95 48 24 52),                                          # the scroll wheel
      (New-Pill 62 138 18 42)                                          # the thumb wheel
    if ($size -ge 48) { $parts += (New-Stroke 'M 101,134 L 113,134 L 113,146 L 101,146 Z' 5) }   # the mode button
  }
  $shape = $parts[0]
  foreach ($part in $parts | Select-Object -Skip 1) { $shape = $M::Combine($shape, $part, 'Union', $null) }
  if ($size -ge 48) {
    # The scroll wheel is two discs side by side; the thumb wheel is two drums
    # end to end. Their grooves run front to back.
    $shape = $M::Combine($shape, (New-Stroke 'M 107,53 L 107,95' 4), 'Exclude', $null)
    $shape = $M::Combine($shape, (New-Stroke 'M 60,159 L 82,159' 4), 'Exclude', $null)
    if ($size -ge 128) {
      foreach ($x in 68, 74) { $shape = $M::Combine($shape, (New-Stroke "M $x,143 L $x,153 M $x,165 L $x,175" 2), 'Exclude', $null) }
      # The edge of the thumb pad.
      $shape = $M::Combine($shape, (New-Stroke 'M 56,130 C 44,132 37,143 37,156 C 37,171 47,185 58,198' 4.5), 'Union', $null)
    }
  }

  $fill = New-Object Windows.Media.LinearGradientBrush `
    ([Windows.Media.Color]::FromRgb(0x93, 0xC5, 0xFD)), ([Windows.Media.Color]::FromRgb(0x3B, 0x82, 0xF6)),
    (New-Object Windows.Point 0, 16), (New-Object Windows.Point 0, 242)
  $fill.MappingMode = 'Absolute'

  # The vibration: the mouse's whole left edge, thumb rest included, repeated
  # outward. A shaking thing leaves copies of its own outline, which a ring
  # around it would not show. Each echo: how far out, how much taller, strength.
  $edge = 'M 64,48 C 62,56 62,60 62,62 L 62,94 C 62,104 58,110 52,114 C 36,120 22,134 22,154 ' +
    'C 22,176 36,190 48,204 C 54,214 62,222 72,229'
  $echoes = if ($small) { @(@(34, 1.0, 1.0), @(70, 1.1, 0.75)) }
  else { @(@(25, 1.0, 1.0), @(48, 1.08, 0.8), @(71, 1.16, 0.6)) }
  $width = if ($small) { 22 } elseif ($size -le 32) { 15 } else { 11 }
  $shift = 70   # room on the left for the echoes

  $visual = New-Object Windows.Media.DrawingVisual
  $context = $visual.RenderOpen()
  $context.PushTransform((New-Object Windows.Media.ScaleTransform ($size / 256), ($size / 256)))
  $context.PushTransform((New-Object Windows.Media.TranslateTransform $shift, 0))
  $context.DrawGeometry($fill, $null, $shape)
  foreach ($echo in $echoes) {
    $out, $taller, $strength = $echo
    $move = New-Object Windows.Media.TransformGroup
    $move.Children.Add((New-Object Windows.Media.ScaleTransform 1, $taller, 62, 138))
    $move.Children.Add((New-Object Windows.Media.TranslateTransform (-$out), 0))
    $copy = $M::Parse($edge).Clone()
    $copy.Transform = $move
    $brush = New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]::FromRgb(0x60, 0xA5, 0xFA))
    $brush.Opacity = $strength
    $pen = New-Object Windows.Media.Pen $brush, $width
    $pen.StartLineCap = 'Round'; $pen.EndLineCap = 'Round'; $pen.LineJoin = 'Round'
    $context.DrawGeometry($null, $pen, $copy)
  }
  $context.Close()
  $bitmap = New-Object Windows.Media.Imaging.RenderTargetBitmap $size, $size, 96, 96, ([Windows.Media.PixelFormats]::Pbgra32)
  $bitmap.Render($visual)
  $bitmap
}

function Get-Entry($bitmap) {
  $size = $bitmap.PixelWidth
  $stream = New-Object IO.MemoryStream
  if ($size -ge 256) {
    $encoder = New-Object Windows.Media.Imaging.PngBitmapEncoder
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $encoder.Save($stream)
    return ,$stream.ToArray()
  }
  # Below 256 an icon holds a plain bitmap: header, rows bottom-up, then an empty mask.
  $plain = New-Object Windows.Media.Imaging.FormatConvertedBitmap $bitmap, ([Windows.Media.PixelFormats]::Bgra32), $null, 0
  $pixels = New-Object byte[] ($size * $size * 4)
  $plain.CopyPixels($pixels, $size * 4, 0)
  $writer = New-Object IO.BinaryWriter $stream
  $writer.Write([int]40); $writer.Write([int]$size); $writer.Write([int]($size * 2))
  $writer.Write([int16]1); $writer.Write([int16]32)
  foreach ($zero in 1..6) { $writer.Write([int]0) }
  for ($row = $size - 1; $row -ge 0; $row--) { $writer.Write($pixels, $row * $size * 4, $size * 4) }
  $writer.Write((New-Object byte[] ([Math]::Ceiling($size / 32) * 4 * $size)))
  $writer.Flush()
  ,$stream.ToArray()
}

$sizes = 16, 20, 24, 32, 48, 64, 256
$entries = @($sizes | ForEach-Object { ,(Get-Entry (New-Frame $_)) })
$file = New-Object IO.BinaryWriter ([IO.File]::Create($Out))
$file.Write([int16]0); $file.Write([int16]1); $file.Write([int16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
  $side = [byte]($sizes[$i] % 256)
  $file.Write($side); $file.Write($side); $file.Write([byte]0); $file.Write([byte]0)
  $file.Write([int16]1); $file.Write([int16]32)
  $file.Write([int]$entries[$i].Length); $file.Write([int]$offset)
  $offset += $entries[$i].Length
}
foreach ($entry in $entries) { $file.Write($entry) }
$file.Close()
"Wrote $Out ($((Get-Item $Out).Length) bytes, sizes: $($sizes -join ', '))"
