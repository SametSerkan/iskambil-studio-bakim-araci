# Ağ işlemleri

function ConvertTo-AltAgMaskesi {
    param([int]$Onek)
    $bitler = ('1' * $Onek).PadRight(32, '0')
    return ((0..3 | ForEach-Object { [Convert]::ToInt32($bitler.Substring($_ * 8, 8), 2) }) -join '.')
}

function ConvertTo-OnekUzunlugu {
    param([string]$Maske)
    $parcalar = $Maske.Split('.')
    if ($parcalar.Count -ne 4) { return -1 }
    $ikili = ''
    foreach ($p in $parcalar) {
        $n = 0
        if (-not [int]::TryParse($p, [ref]$n) -or $n -lt 0 -or $n -gt 255) { return -1 }
        $ikili += [Convert]::ToString($n, 2).PadLeft(8, '0')
    }
    if ($ikili -notmatch '^1+0*$') { return -1 }
    return $ikili.TrimEnd('0').Length
}

function Test-IPv4 {
    param([string]$Deger)
    $ip = $null
    return ($Deger -match '^\d{1,3}(\.\d{1,3}){3}$' -and [System.Net.IPAddress]::TryParse($Deger, [ref]$ip))
}

# Geçerli IPv4 döndürür; 'iptal' yazılırsa $null, boş bırakılabiliyorsa ''
function Read-IPAdresi {
    param([string]$Soru, [string]$Varsayilan, [switch]$BosOlabilir)
    while ($true) {
        $ek = ''
        if ($Varsayilan) { $ek = " [$Varsayilan]" }
        $giris = (Read-Host "  $Soru$ek").Trim()
        if ($giris -eq 'iptal') { return $null }
        if (-not $giris -and $Varsayilan) { return $Varsayilan }
        if (-not $giris -and $BosOlabilir) { return '' }
        if (Test-IPv4 $giris) { return $giris }
        Write-Uyari "Geçersiz IPv4 adresi. Örnek: 192.168.1.50 (vazgeçmek için 'iptal' yazın)"
    }
}

function Select-AgKarti {
    $kartlar = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object Status -eq 'Up' | Sort-Object Name)
    if ($kartlar.Count -eq 0) {
        Write-Uyari 'Bağlı (aktif) ağ kartı bulunamadı.'
        return $null
    }
    if ($kartlar.Count -eq 1) {
        Write-Bilgi "Ağ kartı: $($kartlar[0].Name) ($($kartlar[0].InterfaceDescription))"
        return $kartlar[0]
    }
    Write-Host '  Aktif ağ kartları:'
    for ($i = 0; $i -lt $kartlar.Count; $i++) {
        Write-Host ('    {0}. {1}  ({2})' -f ($i + 1), $kartlar[$i].Name, $kartlar[$i].InterfaceDescription)
    }
    $giris = Read-Host '  Ağ kartı numarası'
    $n = 0
    if ([int]::TryParse($giris, [ref]$n) -and $n -ge 1 -and $n -le $kartlar.Count) { return $kartlar[$n - 1] }
    Write-Uyari 'Geçersiz seçim.'
    return $null
}

function Show-AgBilgisi {
    Write-Adim 'Ağ bilgileri'
    $kartlar = @(Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object Status -eq 'Up' | Sort-Object Name)
    if ($kartlar.Count -eq 0) { Write-Uyari 'Bağlı (aktif) ağ kartı bulunamadı.'; return }
    foreach ($k in $kartlar) {
        $ipler = @(Get-NetIPAddress -InterfaceIndex $k.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue)
        $gw    = @(Get-NetRoute -InterfaceIndex $k.ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | ForEach-Object { $_.NextHop })
        $dns   = @((Get-DnsClientServerAddress -InterfaceIndex $k.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses)
        $dhcp  = (Get-NetIPInterface -InterfaceIndex $k.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).Dhcp

        Write-Host ''
        Write-Host ("  {0}  ({1})" -f $k.Name, $k.InterfaceDescription) -ForegroundColor White
        Write-Satir 'MAC adresi' $k.MacAddress
        Write-Satir 'Bağlantı hızı' $k.LinkSpeed
        foreach ($a in $ipler) {
            Write-Satir 'IPv4 adresi' ('{0}/{1}  (maske {2})' -f $a.IPAddress, $a.PrefixLength, (ConvertTo-AltAgMaskesi $a.PrefixLength))
        }
        $gwMetin  = '-'; if ($gw.Count)  { $gwMetin  = $gw -join ', ' }
        $dnsMetin = '-'; if ($dns.Count) { $dnsMetin = $dns -join ', ' }
        $tur = 'Elle (statik)'; if ("$dhcp" -eq 'Enabled') { $tur = 'Otomatik (DHCP)' }
        Write-Satir 'Varsayılan ağ geçidi' $gwMetin
        Write-Satir 'DNS sunucuları' $dnsMetin
        Write-Satir 'Adres türü' $tur
        Write-Log ("Ağ: {0} | MAC {1} | IP {2} | GW {3} | DNS {4} | {5}" -f $k.Name, $k.MacAddress, (($ipler | ForEach-Object { $_.IPAddress }) -join ','), $gwMetin, $dnsMetin, $tur)
    }
}

function Invoke-InternetSorunGiderici {
    Write-Uyari 'İşlem sırasında internet bağlantısı kısa süreliğine kesilecek.'
    Write-Uyari 'TCP/IP sıfırlaması elle girilmiş (statik) IP ayarlarını da sıfırlayabilir.'
    if (-not (Read-Onay 'Devam edilsin mi?')) { return }
    Invoke-OnlemNoktasi 'İnternet sorun giderici öncesi'
    Invoke-Harici -Dosya 'ipconfig.exe' -Arguman '/flushdns' -Aciklama 'DNS önbelleği temizleniyor'
    Invoke-Harici -Dosya 'ipconfig.exe' -Arguman '/release' -Aciklama 'IP adresi bırakılıyor'
    Invoke-Harici -Dosya 'ipconfig.exe' -Arguman '/renew'   -Aciklama 'IP adresi yenileniyor'
    Invoke-Harici -Dosya 'netsh.exe'    -Arguman 'winsock reset' -Aciklama 'Winsock sıfırlanıyor'
    Invoke-Harici -Dosya 'netsh.exe'    -Arguman 'int ip reset'  -Aciklama 'TCP/IP sıfırlanıyor'
    Write-Host ''
    Write-Basari 'İnternet sorun giderici tamamlandı.'
    Write-Uyari 'Değişikliklerin tam etkili olması için bilgisayarı yeniden başlatın.'
    if (Read-Onay 'Bilgisayar şimdi yeniden başlatılsın mı?') {
        Write-Log 'Kullanıcı yeniden başlatmayı onayladı.'
        Restart-Computer -Force
    }
}

function Test-InternetBaglantisi {
    Write-Adim 'İnternet bağlantısı test ediliyor'
    $rota = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1
    $modem = $false
    if ($rota) {
        $modem = Test-Connection -ComputerName $rota.NextHop -Count 2 -Quiet -ErrorAction SilentlyContinue
        Write-Satir "Modem/ağ geçidi ($($rota.NextHop))" $(if ($modem) { 'Ulaşılıyor' } else { 'ULAŞILAMIYOR' })
    } else {
        Write-Satir 'Modem/ağ geçidi' 'Tanımlı değil'
    }
    $internet = Test-Connection -ComputerName '8.8.8.8' -Count 2 -Quiet -ErrorAction SilentlyContinue
    Write-Satir 'İnternet (8.8.8.8)' $(if ($internet) { 'Ulaşılıyor' } else { 'ULAŞILAMIYOR' })
    $dnsOk = $false
    try { $null = [System.Net.Dns]::GetHostAddresses('www.microsoft.com'); $dnsOk = $true } catch { }
    Write-Satir 'DNS çözümleme' $(if ($dnsOk) { 'Çalışıyor' } else { 'ÇALIŞMIYOR' })
    Write-Host ''

    if ($internet -and $dnsOk) {
        Write-Basari 'İnternet bağlantısı sorunsuz.'
    } elseif ($internet -and -not $dnsOk) {
        Write-Uyari 'İnternet var ama DNS çalışmıyor. DNS sunucusunu değiştirmek genellikle çözer.'
        if (Read-Onay "DNS önbelleği temizlenip DNS Google (8.8.8.8) yapılsın mı?") {
            $k = Select-AgKarti
            if ($k) {
                try {
                    Set-DnsClientServerAddress -InterfaceIndex $k.ifIndex -ServerAddresses @('8.8.8.8', '8.8.4.4') -ErrorAction Stop
                    Invoke-Harici -Dosya 'ipconfig.exe' -Arguman '/flushdns'
                    Write-Basari "DNS sunucusu 8.8.8.8 / 8.8.4.4 olarak ayarlandı."
                } catch { Write-Hata "DNS ayarlanamadı: $($_.Exception.Message)" }
            }
        }
    } elseif ($rota -and -not $modem) {
        Write-Uyari 'Modeme/ağ geçidine ulaşılamıyor. Kabloyu, Wi-Fi bağlantısını veya modemi kontrol edin.'
        if (Read-Onay 'İnternet sorun giderici çalıştırılsın mı?') { Invoke-InternetSorunGiderici }
    } else {
        Write-Uyari 'Modeme ulaşılıyor ama internete çıkılamıyor. Sorun modem veya servis sağlayıcıda olabilir.'
        if (Read-Onay 'İnternet sorun giderici çalıştırılsın mı?') { Invoke-InternetSorunGiderici }
    }
}

function Set-StatikIP {
    $k = Select-AgKarti
    if (-not $k) { return }
    $i = $k.ifIndex
    $mevcut    = Get-NetIPAddress -InterfaceIndex $i -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
    $mevcutGw  = Get-NetRoute -InterfaceIndex $i -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty NextHop
    $mevcutDns = @((Get-DnsClientServerAddress -InterfaceIndex $i -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses)

    Write-Host ''
    Write-Bilgi "Boş bırakılan alanlarda [köşeli parantez] içindeki mevcut değer kullanılır. Vazgeçmek için 'iptal' yazın."
    $varsayilanIP = ''
    if ($mevcut) { $varsayilanIP = $mevcut.IPAddress }
    $ip = Read-IPAdresi -Soru 'Yeni IP adresi' -Varsayilan $varsayilanIP
    if (-not $ip) { Write-Bilgi 'İşlem iptal edildi.'; return }

    $varsayilanOnek = 24
    if ($mevcut) { $varsayilanOnek = [int]$mevcut.PrefixLength }
    $mGiris = (Read-Host ("  Alt ağ maskesi veya önek [{0}]" -f (ConvertTo-AltAgMaskesi $varsayilanOnek))).Trim()
    if (-not $mGiris) { $onek = $varsayilanOnek }
    elseif ($mGiris -match '^\d{1,2}$' -and [int]$mGiris -ge 1 -and [int]$mGiris -le 32) { $onek = [int]$mGiris }
    else {
        $onek = ConvertTo-OnekUzunlugu $mGiris
        if ($onek -lt 1) { Write-Hata 'Geçersiz alt ağ maskesi.'; return }
    }

    $gw = Read-IPAdresi -Soru 'Varsayılan ağ geçidi' -Varsayilan $mevcutGw -BosOlabilir
    if ($null -eq $gw) { Write-Bilgi 'İşlem iptal edildi.'; return }

    $varsayilanDns = '8.8.8.8,8.8.4.4'
    if ($mevcutDns.Count) { $varsayilanDns = $mevcutDns -join ',' }
    $dGiris = (Read-Host "  DNS sunucuları, virgülle ayırın [$varsayilanDns]").Trim()
    if (-not $dGiris) { $dGiris = $varsayilanDns }
    $dnsListe = @($dGiris -split '[,; ]+' | Where-Object { $_ })
    foreach ($d in $dnsListe) {
        if (-not (Test-IPv4 $d)) { Write-Hata "Geçersiz DNS adresi: $d"; return }
    }

    Write-Host ''
    Write-Satir 'Ağ kartı' $k.Name
    Write-Satir 'IP adresi' "$ip/$onek ($(ConvertTo-AltAgMaskesi $onek))"
    Write-Satir 'Ağ geçidi' $(if ($gw) { $gw } else { '-' })
    Write-Satir 'DNS' ($dnsListe -join ', ')
    Write-Host ''
    if (-not (Read-Onay 'Bu ayarlar uygulansın mı? Bağlantı birkaç saniye kesilebilir.')) { return }

    try {
        Set-NetIPInterface -InterfaceIndex $i -AddressFamily IPv4 -Dhcp Disabled -ErrorAction Stop
        Get-NetIPAddress -InterfaceIndex $i -AddressFamily IPv4 -ErrorAction SilentlyContinue | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
        Get-NetRoute -InterfaceIndex $i -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Remove-NetRoute -Confirm:$false -ErrorAction SilentlyContinue
        $p = @{ InterfaceIndex = $i; IPAddress = $ip; PrefixLength = $onek; AddressFamily = 'IPv4'; ErrorAction = 'Stop' }
        if ($gw) { $p.DefaultGateway = $gw }
        New-NetIPAddress @p | Out-Null
        Set-DnsClientServerAddress -InterfaceIndex $i -ServerAddresses $dnsListe -ErrorAction Stop
        Write-Basari "Statik IP ayarlandı: $ip/$onek, ağ geçidi $gw, DNS $($dnsListe -join ', ')"
    } catch {
        Write-Hata "IP ayarlanamadı: $($_.Exception.Message)"
        Write-Uyari 'Bağlantı koptuysa Ağ bölümünden "Otomatik IP''ye dön" seçeneğini kullanın.'
    }
}

function Set-OtomatikIP {
    $k = Select-AgKarti
    if (-not $k) { return }
    if (-not (Read-Onay "$($k.Name) için IP ve DNS otomatik (DHCP) yapılsın mı?")) { return }
    $i = $k.ifIndex
    try {
        Get-NetRoute -InterfaceIndex $i -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Remove-NetRoute -Confirm:$false -ErrorAction SilentlyContinue
        Get-NetIPAddress -InterfaceIndex $i -AddressFamily IPv4 -PrefixOrigin Manual -ErrorAction SilentlyContinue | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
        Set-NetIPInterface -InterfaceIndex $i -AddressFamily IPv4 -Dhcp Enabled -ErrorAction Stop
        Set-DnsClientServerAddress -InterfaceIndex $i -ResetServerAddresses -ErrorAction Stop
        Invoke-Harici -Dosya 'ipconfig.exe' -Arguman "/renew `"$($k.Name)`"" -Aciklama 'IP adresi yenileniyor'
        Write-Basari "$($k.Name) otomatik (DHCP) ayara alındı."
    } catch {
        Write-Hata "DHCP ayarlanamadı: $($_.Exception.Message)"
    }
}

function Set-DNSSunucusu {
    $k = Select-AgKarti
    if (-not $k) { return }
    Write-Host ''
    Write-Menu -CikisMetni 'Vazgeç' -Ogeler @(
        @{ N = '1'; Ad = 'Otomatik'; Aciklama = 'DNS adresini modemden alır (Windows varsayılanı)' }
        @{ N = '2'; Ad = 'Google'; Aciklama = '8.8.8.8 / 8.8.4.4 - hızlı ve güvenilir' }
        @{ N = '3'; Ad = 'Cloudflare'; Aciklama = '1.1.1.1 / 1.0.0.1 - hızlı ve gizlilik odaklı' }
        @{ N = '4'; Ad = 'Elle gir'; Aciklama = 'Kendi DNS adreslerinizi yazarsınız' }
    )
    $secim = Read-Secim
    if (-not $secim -or $secim -eq '0') { return }
    $liste = $null
    switch ($secim) {
        '1' { $liste = 'OTOMATIK' }
        '2' { $liste = @('8.8.8.8', '8.8.4.4') }
        '3' { $liste = @('1.1.1.1', '1.0.0.1') }
        '4' {
            $g = Read-Host '  DNS sunucuları (virgülle ayırın)'
            $liste = @($g -split '[,; ]+' | Where-Object { $_ })
            foreach ($d in $liste) { if (-not (Test-IPv4 $d)) { Write-Hata "Geçersiz DNS adresi: $d"; return } }
            if ($liste.Count -eq 0) { Write-Uyari 'DNS girilmedi.'; return }
        }
        default { Write-Uyari 'Geçersiz seçim.'; return }
    }
    try {
        if ($liste -eq 'OTOMATIK') {
            Set-DnsClientServerAddress -InterfaceIndex $k.ifIndex -ResetServerAddresses -ErrorAction Stop
            Write-Basari 'DNS otomatik (DHCP) yapıldı.'
        } else {
            Set-DnsClientServerAddress -InterfaceIndex $k.ifIndex -ServerAddresses $liste -ErrorAction Stop
            Write-Basari "DNS ayarlandı: $($liste -join ', ')"
        }
        Invoke-Harici -Dosya 'ipconfig.exe' -Arguman '/flushdns'
    } catch {
        Write-Hata "DNS ayarlanamadı: $($_.Exception.Message)"
    }
}

function Invoke-Ping {
    $hedef = (Read-Host '  Hedef IP veya adres [8.8.8.8]').Trim()
    if (-not $hedef) { $hedef = '8.8.8.8' }
    if ($hedef -notmatch '^[A-Za-z0-9\.\-:]+$') { Write-Uyari 'Geçersiz hedef.'; return }
    Invoke-Harici -Dosya 'ping.exe' -Arguman "-n 4 $hedef" -Aciklama "Ping: $hedef"
}

function Get-IslemAdlari {
    $tablo = @{}
    Get-Process -ErrorAction SilentlyContinue | ForEach-Object { $tablo[[int]$_.Id] = $_.ProcessName }
    return $tablo
}

function Show-AktifBaglantilar {
    Write-Adim 'Kurulu (aktif) TCP bağlantıları'
    $islemler = Get-IslemAdlari
    $baglantilar = @(Get-NetTCPConnection -State Established -ErrorAction SilentlyContinue)
    if ($baglantilar.Count -eq 0) { Write-Bilgi 'Aktif bağlantı yok.'; return }
    $baglantilar | Sort-Object OwningProcess, RemoteAddress |
        Select-Object @{ n = 'Program'; e = { $islemler[[int]$_.OwningProcess] } },
                      @{ n = 'PID'; e = { $_.OwningProcess } },
                      LocalAddress, LocalPort, RemoteAddress, RemotePort |
        Format-Table -AutoSize | Out-Host
    Write-Log "Aktif bağlantı sayısı: $($baglantilar.Count)"
}
