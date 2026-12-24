<#
    MyG.ScreenTime tek komutla kurulum. Cocugun PC'sinde YONETICI PowerShell'de:
    irm https://raw.githubusercontent.com/nicewo/MyG.ScreenTime-Releases/main/kur.ps1 | iex
#>
& {
    param([string]$UserName = $env:MYG_SCREENTIME_USER)
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    $dir = 'C:\Program Files\MyG.ScreenTime'
    $me = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
    if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        Write-Host 'PowerShell''i "Yonetici olarak calistir" ile acip tekrar deneyin.' -ForegroundColor Red
        return
    }

    if (-not $UserName) {
        $admins = @()
        try { $admins = @(Get-LocalGroupMember -SID 'S-1-5-32-544' | ForEach-Object { $_.SID.Value }) } catch { }
        # Konuk (Guest) ve Windows'un kendi hesaplari cocugun hesabi sayilmaz
        $users = @(Get-LocalUser | Where-Object { $_.Enabled -and $_.SID.Value -notmatch '-50[134]$' })
        $std = @($users | Where-Object { $admins -notcontains $_.SID.Value })
        if ($admins.Count -and $std.Count -eq 1) { $UserName = $std[0].Name }
        elseif ($users.Count -eq 1) { $UserName = $users[0].Name }
        else {
            # Birden fazla hesap varsa: su an ekranda oturumu acik olan
            $UserName = "$((Get-CimInstance Win32_ComputerSystem).UserName)".Split('\')[-1]
            if (-not $UserName) { $UserName = $env:USERNAME }
        }
        $UserName = "$env:COMPUTERNAME\$UserName"
    }
    Write-Host "Kurulacak hesap: $UserName"

    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $tmp = Join-Path $env:TEMP ('myg-kur-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        Write-Host 'Indiriliyor...'
        $zip = Join-Path $tmp 'p.zip'
        Invoke-WebRequest -UseBasicParsing -OutFile $zip -Uri 'https://github.com/nicewo/MyG.ScreenTime-Releases/releases/latest/download/MyG.ScreenTime-win-x64.zip'
        Expand-Archive -LiteralPath $zip -DestinationPath "$tmp\x"
        Get-Process -Name 'MyG.ScreenTime' -ErrorAction SilentlyContinue | Stop-Process -Force
        Start-Sleep -Seconds 1
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$tmp\x\scripts\install-task.ps1" -UserName $UserName -InstallDir $dir
        if ($LASTEXITCODE -ne 0) { throw 'Koruma gorevi kurulamadi' }
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$dir\scripts\update.ps1" -RegisterOnly
        if ($LASTEXITCODE -ne 0) { throw 'Guncelleme gorevi kurulamadi' }
        Start-ScheduledTask -TaskPath '\MyG.ScreenTime\' -TaskName 'Watchdog' -ErrorAction SilentlyContinue
        Write-Host ('Kuruldu: ' + (Get-Content "$dir\version.txt") + '. Guncellemeler kendiliginden gelir.') -ForegroundColor Green
    }
    finally { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
