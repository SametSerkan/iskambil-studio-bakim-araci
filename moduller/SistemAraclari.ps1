# Sistem bilgisi, güç planı, servisler

function Show-SistemBilgisi {
    Write-Adim 'Sistem bilgisi'
    try {
        $os  = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        $cs  = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        $cpu = Get-CimInstance -ClassName Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1
        $gpu = @(Get-CimInstance -ClassName Win32_VideoController -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
        $calisma = (Get-Date) - $os.LastBootUpTime
        $ramToplam = [double]$cs.TotalPhysicalMemory
        $ramBos    = [double]$os.FreePhysicalMemory * 1KB

        Write-Satir 'Bilgisayar adı' $env:COMPUTERNAME
        Write-Satir 'Kullanıcı' ([Security.Principal.WindowsIdentity]::GetCurrent().Name)
        Write-Satir 'İşletim sistemi' ("{0} (sürüm {1}, derleme {2})" -f $os.Caption, $os.Version, $os.BuildNumber)
        Write-Satir 'Mimari' $os.OSArchitecture
        Write-Satir 'Üretici / Model' ("{0} / {1}" -f $cs.Manufacturer, $cs.Model)
        if ($cpu) { Write-Satir 'İşlemci' ("{0} ({1} çekirdek, {2} iş parçacığı)" -f $cpu.Name.Trim(), $cpu.NumberOfCores, $cpu.NumberOfLogicalProcessors) }
        Write-Satir 'Bellek (RAM)' ("{0} toplam, {1} boş" -f (Format-Boyut $ramToplam), (Format-Boyut $ramBos))
        if ($gpu.Count) { Write-Satir 'Ekran kartı' ($gpu -join ', ') }
        Write-Satir 'Açık kalma süresi' ("{0} gün {1} saat {2} dakika" -f $calisma.Days, $calisma.Hours, $calisma.Minutes)
    } catch {
        Write-Hata "Sistem bilgisi alınamadı: $($_.Exception.Message)"
    }
    Write-Host ''
    Write-Bilgi 'Daha ayrıntılı donanım raporu için Hızlı Erişim > DirectX Tanı Aracı kullanılabilir.'
}

function Show-DiskAlani {
    Write-Adim 'Disk alanı'
    Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType=3' -ErrorAction SilentlyContinue |
        Select-Object @{ n = 'Sürücü'; e = { $_.DeviceID } },
                      @{ n = 'Etiket'; e = { $_.VolumeName } },
                      @{ n = 'Toplam'; e = { Format-Boyut $_.Size } },
                      @{ n = 'Boş'; e = { Format-Boyut $_.FreeSpace } },
                      @{ n = 'Boş %'; e = { if ($_.Size) { '{0:N0}%' -f ($_.FreeSpace / $_.Size * 100) } else { '-' } } } |
        Format-Table -AutoSize | Out-Host
}

function Set-GucPlani {
    param([string]$Kaynak, [string]$Kopya, [string]$Ad)
    # Önce planın kendisini, olmazsa daha önce oluşturulmuş kopyasını, o da yoksa yeni kopya oluşturup etkinleştir
    & powercfg.exe /setactive $Kaynak 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) {
        & powercfg.exe /setactive $Kopya 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) {
            & powercfg.exe -duplicatescheme $Kaynak $Kopya 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) { & powercfg.exe /setactive $Kopya 2>&1 | Out-Null }
        }
    }
    if ($LASTEXITCODE -eq 0) { Write-Basari "Güç planı etkinleştirildi: $Ad" }
    else { Write-Hata "$Ad planı etkinleştirilemedi (bu cihaz desteklemiyor olabilir)." }
}

function Show-GucPlaniMenusu {
    Write-Host ''
    Invoke-Harici -Dosya 'powercfg.exe' -Arguman '/getactivescheme'
    Write-Host ''
    Write-Menu -CikisMetni 'Vazgeç' -Ogeler @(
        @{ N = '1'; Ad = 'Yüksek Performans'; Aciklama = 'En yüksek hız, daha fazla elektrik tüketimi' }
        @{ N = '2'; Ad = 'Nihai Performans'; Aciklama = 'Masaüstü bilgisayarlar için en üst seviye performans' }
        @{ N = '3'; Ad = 'Dengeli'; Aciklama = 'Windows''un önerdiği, hız ve tasarruf dengesi' }
        @{ N = '4'; Ad = 'Güç Tasarrufu'; Aciklama = 'Pil ömrünü uzatır, performans düşer' }
        @{ N = '5'; Ad = 'Planları listele'; Aciklama = 'Bilgisayardaki tüm güç planlarını gösterir' }
    )
    $secim = Read-Secim
    switch ($secim) {
        '1' { Set-GucPlani -Kaynak '8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c' -Kopya 'c0de0001-0000-4000-8000-000000000001' -Ad 'Yüksek Performans' }
        '2' { Set-GucPlani -Kaynak 'e9a42b02-d5df-448d-aa00-03f14749eb61' -Kopya 'c0de0002-0000-4000-8000-000000000002' -Ad 'Nihai Performans' }
        '3' { Set-GucPlani -Kaynak '381b4222-f694-41f0-9685-ff5bb260df2e' -Kopya 'c0de0003-0000-4000-8000-000000000003' -Ad 'Dengeli' }
        '4' { Set-GucPlani -Kaynak 'a1841308-3541-4fab-bc81-f71556f20b4a' -Kopya 'c0de0004-0000-4000-8000-000000000004' -Ad 'Güç Tasarrufu' }
        '5' { Invoke-Harici -Dosya 'powercfg.exe' -Arguman '/list' }
        default { }
    }
}

function Restart-Gezgin {
    Write-Adim 'Windows Gezgini (Explorer) yeniden başlatılıyor'
    Get-Process -Name explorer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    for ($i = 0; $i -lt 10; $i++) {
        Start-Sleep -Milliseconds 500
        if (Get-Process -Name explorer -ErrorAction SilentlyContinue) { break }
    }
    if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) { Start-Process -FilePath 'explorer.exe' }
    Write-Basari 'Explorer yeniden başlatıldı.'
}

function Sync-Saat {
    Write-Adim 'Saat, zaman sunucusuyla eşitleniyor'
    try {
        $s = Get-Service -Name w32time -ErrorAction Stop
        if ($s.StartType -eq 'Disabled') { Set-Service -Name w32time -StartupType Manual -ErrorAction Stop }
        if ($s.Status -ne 'Running') { Start-Service -Name w32time -ErrorAction Stop }
    } catch {
        Write-Hata "Windows Saat hizmeti başlatılamadı: $($_.Exception.Message)"
        return
    }
    Invoke-Harici -Dosya 'w32tm.exe' -Arguman '/resync /force'
    if ($script:SonKod -ne 0) {
        Write-Uyari 'İlk deneme başarısız, zaman ayarları güncellenip tekrar deneniyor.'
        Invoke-Harici -Dosya 'w32tm.exe' -Arguman '/config /update'
        Invoke-Harici -Dosya 'w32tm.exe' -Arguman '/resync /force'
    }
    Write-Sonuc 'Saat eşitleme'
}

function Show-ServisYonetimi {
    $ara = (Read-Host '  Servis adı veya görünen adının bir kısmı (örn: spooler, update, bluetooth)').Trim()
    if (-not $ara) { Write-Uyari 'Arama terimi girilmedi.'; return }
    $servisler = @(Get-Service -ErrorAction SilentlyContinue |
                   Where-Object { $_.Name -like "*$ara*" -or $_.DisplayName -like "*$ara*" } |
                   Sort-Object DisplayName)
    if ($servisler.Count -eq 0) { Write-Uyari "`"$ara`" ile eşleşen servis bulunamadı."; return }
    if ($servisler.Count -gt 30) { Write-Uyari "$($servisler.Count) sonuç bulundu, ilk 30 gösteriliyor. Daha belirgin bir ad deneyin." }

    $servisler = @($servisler | Select-Object -First 30)
    for ($i = 0; $i -lt $servisler.Count; $i++) {
        $s = $servisler[$i]
        $renk = 'Gray'; if ($s.Status -eq 'Running') { $renk = 'Green' }
        Write-Host ('  {0,2}. {1,-45} [{2}]' -f ($i + 1), $s.DisplayName, $s.Status) -ForegroundColor $renk
    }
    $n = 0
    $giris = Read-Host '  Servis numarası'
    if (-not ([int]::TryParse($giris, [ref]$n) -and $n -ge 1 -and $n -le $servisler.Count)) { Write-Uyari 'Geçersiz seçim.'; return }
    $servis = $servisler[$n - 1]

    Write-Host ''
    Write-Satir 'Servis' "$($servis.DisplayName) ($($servis.Name))"
    Write-Satir 'Durum' $servis.Status
    Write-Satir 'Başlangıç türü' $servis.StartType
    Write-Host ''
    Write-Menu -CikisMetni 'Vazgeç' -Ogeler @(
        @{ N = '1'; Ad = 'Başlat'; Aciklama = 'Durmuş servisi çalıştırır' }
        @{ N = '2'; Ad = 'Durdur'; Aciklama = 'Çalışan servisi kapatır' }
        @{ N = '3'; Ad = 'Yeniden başlat'; Aciklama = 'Servisi kapatıp yeniden açar, takılmalarda işe yarar' }
    )
    $islem = Read-Secim
    try {
        switch ($islem) {
            '1' { Start-Service -Name $servis.Name -ErrorAction Stop; Write-Basari "$($servis.DisplayName) başlatıldı." }
            '2' {
                if (Read-Onay "$($servis.DisplayName) durdurulsun mu?") {
                    Stop-Service -Name $servis.Name -Force -ErrorAction Stop
                    Write-Basari "$($servis.DisplayName) durduruldu."
                }
            }
            '3' { Restart-Service -Name $servis.Name -Force -ErrorAction Stop; Write-Basari "$($servis.DisplayName) yeniden başlatıldı." }
            default { }
        }
    } catch {
        Write-Hata "İşlem başarısız: $($_.Exception.Message)"
    }
}
