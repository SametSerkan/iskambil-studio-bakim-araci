# Aracın logosu: mavi zemin üzerinde iki iskambil kâğıdı ve maça (elle çizilir, ek dosya gerekmez)

# 64 birimlik tasarım ölçüsünde çizilir, istenen boyuta büyütülür
function New-LogoResmi {
    param([int]$Boyut = 64)
    $resim = New-Object System.Drawing.Bitmap($Boyut, $Boyut)
    $g = [System.Drawing.Graphics]::FromImage($resim)
    $g.SmoothingMode = 'AntiAlias'
    $g.ScaleTransform(($Boyut / 64), ($Boyut / 64))

    $alan = New-Object System.Drawing.Rectangle(0, 0, 64, 64)
    $zemin = New-Object System.Drawing.Drawing2D.LinearGradientBrush($alan, [System.Drawing.Color]::FromArgb(92, 156, 255), [System.Drawing.Color]::FromArgb(40, 70, 170), [single]60)
    $yol = New-YuvarlakYol 1 1 62 62 14
    $g.FillPath($zemin, $yol)
    $yol.Dispose(); $zemin.Dispose()

    # Arkadaki kâğıt sağa, öndeki sola eğik
    foreach ($k in @(@(12, [System.Drawing.Color]::FromArgb(240, 110, 115)), @(-8, [System.Drawing.Color]::White))) {
        $durum = $g.Save()
        $g.TranslateTransform(32, 32)
        $g.RotateTransform($k[0])
        $firca = New-Object System.Drawing.SolidBrush $k[1]
        $yol = New-YuvarlakYol -15 -21 30 42 5
        $g.FillPath($firca, $yol)
        $yol.Dispose(); $firca.Dispose()
        $g.Restore($durum)
    }

    # Maça, yazı tipine bağlı kalmadan ortalanır
    $maca = New-Object System.Drawing.Drawing2D.GraphicsPath
    $aile = New-Object System.Drawing.FontFamily('Segoe UI Symbol')
    $maca.AddString([string][char]0x2660, $aile, 0, [single]40, (New-Object System.Drawing.PointF(0, 0)), [System.Drawing.StringFormat]::GenericTypographic)
    $sinir = $maca.GetBounds()
    $kat = 24 / $sinir.Height
    $durum = $g.Save()
    $g.TranslateTransform(32, 32)
    $g.RotateTransform(-8)
    $g.ScaleTransform($kat, $kat)
    $g.TranslateTransform(-($sinir.X + $sinir.Width / 2), -($sinir.Y + $sinir.Height / 2))
    $firca = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(25, 35, 70))
    $g.FillPath($firca, $maca)
    $g.Restore($durum)
    $firca.Dispose(); $maca.Dispose(); $aile.Dispose()

    $g.Dispose()
    return $resim
}

# Pencere ve görev çubuğu simgesi
function New-LogoSimgesi {
    $resim = New-LogoResmi 64
    $simge = [System.Drawing.Icon]::FromHandle($resim.GetHicon())
    $resim.Dispose()
    return $simge
}

# Görev çubuğunda PowerShell simgesi yerine aracın simgesi görünsün
function Set-GorevCubuguKimligi {
    try {
        if (-not ('IskambilStudio.Kimlik' -as [type])) {
            Add-Type -Namespace IskambilStudio -Name Kimlik -MemberDefinition '[DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SetCurrentProcessExplicitAppUserModelID(string id);' -ErrorAction Stop
        }
        [void][IskambilStudio.Kimlik]::SetCurrentProcessExplicitAppUserModelID('IskambilStudio.BakimAraci')
    } catch { }
}
