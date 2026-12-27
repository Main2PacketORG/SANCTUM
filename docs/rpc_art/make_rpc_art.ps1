Add-Type -AssemblyName System.Drawing

$root = "C:\Users\SnyX\Desktop\Terror"
$ui = Join-Path $root "assets\ui"
$bg = [System.Drawing.Image]::FromFile((Join-Path $ui "menu_bg.png"))
$shot = [System.Drawing.Image]::FromFile("C:\Users\SnyX\AppData\Local\Temp\opencode\new_enemy_shot.png")

function New-Canvas([int]$w, [int]$h) {
    $bmp = New-Object System.Drawing.Bitmap($w, $h)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    return @{ bmp = $bmp; g = $g }
}

function Save-Canvas($c, [string]$path) {
    $c.g.Dispose()
    $c.bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $c.bmp.Dispose()
}

function Draw-Cover($g, $img, [int]$x, [int]$y, [int]$w, [int]$h) {
    $g.DrawImage($img, (New-Object System.Drawing.Rectangle($x, $y, $w, $h)), 0, 0, $img.Width, $img.Height, [System.Drawing.GraphicsUnit]::Pixel)
}

# 1) banner 1024x576 (happy 16:9 source is 1672x941)
$c = New-Canvas 1024 576
Draw-Cover $c.g $bg 0 0 1024 576
Save-Canvas $c (Join-Path $ui "rpc_banner.png")

# 2) square art helper: crop region then resize to 1024x1024
function Make-Square($src, [int]$sx, [int]$sy, [int]$sw, [int]$sh, [string]$path, [bool]$withTitle) {
    $c = New-Canvas 1024 1024
    $c.g.DrawImage($src, (New-Object System.Drawing.Rectangle(0, 0, 1024, 1024)), $sx, $sy, $sw, $sh, [System.Drawing.GraphicsUnit]::Pixel)
    if ($withTitle) {
        # bottom gradient
        $rect = New-Object System.Drawing.Rectangle(0, 760, 1024, 264)
        $brush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, [System.Drawing.Color]::FromArgb(0,0,0,0), [System.Drawing.Color]::FromArgb(245,4,4,6), [System.Drawing.Drawing2D.LinearGradientMode]::Vertical)
        $c.g.FillRectangle($brush, $rect)
        $brush.Dispose()
        # title
        $font = New-Object System.Drawing.Font("Georgia", 128, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $sf = New-Object System.Drawing.StringFormat
        $sf.Alignment = [System.Drawing.StringAlignment]::Center
        $sf.LineAlignment = [System.Drawing.StringAlignment]::Center
        $shadow = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(220, 0, 0, 0))
        $c.g.DrawString("SANCTUM", $font, $shadow, (New-Object System.Drawing.RectangleF(8, 852, 1024, 140)), $sf)
        $white = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 238, 232, 224))
        $c.g.DrawString("SANCTUM", $font, $white, (New-Object System.Drawing.RectangleF(0, 842, 1024, 140)), $sf)
        $red = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(220, 150, 18, 22), 4)
        $c.g.DrawLine($red, 372, 978, 652, 978)
        $sub = New-Object System.Drawing.Font("Segoe UI", 24, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $soft = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(215, 170, 160, 155))
        $c.g.DrawString("UM HOSPITAL ONDE NINGUEM DEVERIA ENTRAR", $sub, $soft, (New-Object System.Drawing.RectangleF(0, 986, 1024, 34)), $sf)
        $font.Dispose(); $sub.Dispose(); $sf.Dispose(); $shadow.Dispose(); $white.Dispose(); $soft.Dispose(); $red.Dispose()
    }
    Save-Canvas $c $path
}

# 3) app icon / logo: square crop of menu_bg centered on the creature + title
Make-Square $bg 420 0 900 941 (Join-Path $ui "rpc_icon.png") $true

# 4) in-game large image: square crop of the gameplay screenshot (creature + flashlight)
Make-Square $shot 330 130 700 700 (Join-Path $ui "rpc_hospital.png") $false

# 5) creature close-up from the same shot
Make-Square $shot 470 260 520 520 (Join-Path $ui "rpc_creature.png") $false

$bg.Dispose(); $shot.Dispose()
Write-Output "RPC ART OK"
Get-ChildItem (Join-Path $ui "rpc_*.png") | ForEach-Object { $im = [System.Drawing.Image]::FromFile($_.FullName); "$($_.Name) $($im.Width)x$($im.Height)"; $im.Dispose() }
