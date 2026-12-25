# Geri yükleme noktaları

function ConvertFrom-WmiTarih {
    param($Deger)
    if ($Deger -is [datetime]) { return $Deger }
    try { return [Management.ManagementDateTimeConverter]::ToDateTime("$Deger") } catch { return $null }
}

function Get-GeriYuklemeNoktalari {
    return @(Get-CimInstance -Namespace 'root/default' -ClassName SystemRestore -ErrorAction SilentlyContinue |
             Sort-Object SequenceNumber -Descending)
}

function New-GeriYuklemeNoktasi {
    param([string]$Aciklama = 'İskambil Studio - elle oluşturuldu', [switch]$Otomatik, [switch]$TekrarDeneme)
    Write-Adim 'Geri yükleme noktası oluşturuluyor'
    $son = Get-GeriYuklemeNoktalari | Select-Object -First 1
    $sonZaman = $null
    if ($son) { $sonZaman = ConvertFrom-WmiTarih $son.CreationTime }
    if ($Otomatik -and $sonZaman -and ((Get-Date) - $sonZaman).TotalHours -lt 24) {
        Write-Bilgi ("Son 24 saatte oluşturulmuş bir geri yükleme noktası zaten var ({0:dd.MM.yyyy HH:mm})." -f $sonZaman)
        return $true
    }

    # Windows normalde 24 saatte bir noktaya izin verir; bu sınırı geçici olarak kaldır
    $anahtar = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore'
    $eski = (Get-ItemProperty -Path $anahtar -Name SystemRestorePointCreationFrequency -ErrorAction SilentlyContinue).SystemRestorePointCreationFrequency
    $kod = -1
    $hataMesaji = ''
    try {
        New-ItemProperty -Path $anahtar -Name SystemRestorePointCreationFrequency -Value 0 -PropertyType DWord -Force -ErrorAction Stop | Out-Null
        $r = Invoke-CimMethod -Namespace 'root/default' -ClassName SystemRestore -MethodName CreateRestorePoint `
                -Arguments @{ Description = $Aciklama; RestorePointType = [uint32]12; EventType = [uint32]100 } -ErrorAction Stop
        $kod = [int]$r.ReturnValue
    } catch {
        $hataMesaji = $_.Exception.Message
    } finally {
        if ($null -eq $eski) { Remove-ItemProperty -Path $anahtar -Name SystemRestorePointCreationFrequency -ErrorAction SilentlyContinue }
        else { New-ItemProperty -Path $anahtar -Name SystemRestorePointCreationFrequency -Value $eski -PropertyType DWord -Force -ErrorAction SilentlyContinue | Out-Null }
    }

    if ($kod -eq 0) {
        Write-Basari "Geri yükleme noktası oluşturuldu: $Aciklama"
        return $true
    }

    $ek = ''
    if ($hataMesaji) { $ek = " ($hataMesaji)" }
    Write-Uyari "Geri yükleme noktası oluşturulamadı; Sistem Koruması kapalı olabilir.$ek"
    if ($Otomatik) {
        Write-Uyari 'İşleme geri yükleme noktası olmadan devam ediliyor.'
        return $false
    }
    if (-not $TekrarDeneme -and (Read-Onay "$env:SystemDrive sürücüsü için Sistem Koruması açılıp tekrar denensin mi?")) {
        try {
            Invoke-CimMethod -Namespace 'root/default' -ClassName SystemRestore -MethodName Enable `
                -Arguments @{ Drive = "$env:SystemDrive\" } -ErrorAction Stop | Out-Null
            Write-Basari 'Sistem Koruması açıldı.'
            return (New-GeriYuklemeNoktasi -Aciklama $Aciklama -TekrarDeneme)
        } catch {
            Write-Hata "Sistem Koruması açılamadı: $($_.Exception.Message)"
        }
    }
    return $false
}

# Riskli işlemlerden önce sessizce nokta oluşturur (24 saatte bir)
function Invoke-OnlemNoktasi {
    param([string]$Aciklama)
    [void](New-GeriYuklemeNoktasi -Aciklama "İskambil Studio: $Aciklama" -Otomatik)
}

function Show-GeriYuklemeNoktalari {
    Write-Adim 'Geri yükleme noktaları'
    $liste = Get-GeriYuklemeNoktalari
    if ($liste.Count -eq 0) {
        Write-Uyari 'Hiç geri yükleme noktası yok (Sistem Koruması kapalı olabilir).'
        return
    }
    $liste | Select-Object -First 15 |
        Select-Object @{ n = 'Tarih'; e = { '{0:dd.MM.yyyy HH:mm}' -f (ConvertFrom-WmiTarih $_.CreationTime) } },
                      @{ n = 'Açıklama'; e = { $_.Description } } |
        Format-Table -AutoSize | Out-Host
    Write-Bilgi "Toplam $($liste.Count) geri yükleme noktası var."
    if (Read-Onay 'Bilgisayarı bu noktalardan birine döndürmek için Sistem Geri Yükleme açılsın mı?') {
        Open-Hedef -Dosya (Join-Path $script:Sys32 'rstrui.exe')
    }
}
