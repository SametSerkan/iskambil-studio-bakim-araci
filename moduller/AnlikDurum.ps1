# İşlemci ve bellek kullanımı, en çok yükleyen programlar (yalnızca okur)

# Süreç sayaçları. PerfRaw ilk seferinde birkaç saniye sürdüğü için pencerede arka planda çalıştırılır.
$script:SurecSorgusu = 'SELECT IDProcess,Name,PercentProcessorTime,WorkingSetPrivate,Timestamp_Sys100NS FROM Win32_PerfRawData_PerfProc_Process'

# İki ölçüm arasındaki farktan işlemci yüzdesi çıkar; -Onceki yoksa yalnızca bellek bilinir
function Get-ProgramYuku {
    param($Onceki, $Simdiki, [int]$Cekirdek = [Environment]::ProcessorCount)
    $eski = @{}
    foreach ($s in @($Onceki)) { if ($s) { $eski["$($s.IDProcess)|$($s.Name)"] = $s } }
    $bosta = $null
    $programlar = @{}
    foreach ($s in @($Simdiki)) {
        if ($s.Name -eq '_Total') { continue }
        $pay = 0.0
        $e = $eski["$($s.IDProcess)|$($s.Name)"]
        if ($e -and $s.Timestamp_Sys100NS -gt $e.Timestamp_Sys100NS) {
            $pay = 100 * ([double]$s.PercentProcessorTime - [double]$e.PercentProcessorTime) / ([double]$s.Timestamp_Sys100NS - [double]$e.Timestamp_Sys100NS) / $Cekirdek
        }
        if ($s.Name -eq 'Idle') { if ($e) { $bosta = $pay }; continue }
        # "chrome#1", "chrome#2" aynı programdır
        $ad = $s.Name -replace '#\d+$', ''
        if (-not $programlar.ContainsKey($ad)) { $programlar[$ad] = @{ Ad = $ad; Pay = 0.0; Ram = [int64]0 } }
        $programlar[$ad].Pay += [math]::Max(0, $pay)
        $programlar[$ad].Ram += [int64]$s.WorkingSetPrivate
    }
    $liste = @($programlar.Values |
            ForEach-Object { [pscustomobject]@{ Ad = $_.Ad; Islemci = $(if ($eski.Count) { [int][math]::Round($_.Pay) }); Ram = $_.Ram } } |
            Sort-Object @{ Expression = 'Islemci'; Descending = $true }, @{ Expression = 'Ram'; Descending = $true } |
            Select-Object -First 5)
    $toplam = $null
    if ($null -ne $bosta) { $toplam = [int][math]::Max(0, [math]::Min(100, [math]::Round(100 - $bosta))) }
    return @{ Islemci = $toplam; Programlar = $liste }
}

function Get-BellekDurumu {
    Add-Type -AssemblyName Microsoft.VisualBasic
    $b = New-Object Microsoft.VisualBasic.Devices.ComputerInfo
    $toplam = [double]$b.TotalPhysicalMemory
    $kullanilan = $toplam - [double]$b.AvailablePhysicalMemory
    return @{ Toplam = $toplam; Kullanilan = $kullanilan; Yuzde = [int][math]::Round(100 * $kullanilan / $toplam) }
}
