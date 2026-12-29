param(
    [string]$SourceDir = $PSScriptRoot,
    [string]$GameWin64 = '',
    [switch]$SkipLaunch
)

$ErrorActionPreference = 'Stop'

function Write-Step([string]$Text) {
    Write-Host ""
    Write-Host "== $Text ==" -ForegroundColor Cyan
}

function Test-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Self-elevate once when installing into Program Files (UAC prompt).
if (-not $GameWin64 -and -not (Test-Admin)) {
    $argsList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-SourceDir', "`"$SourceDir`"")
    if ($SkipLaunch) { $argsList += '-SkipLaunch' }
    try {
        $process = Start-Process -FilePath 'powershell.exe' -Verb RunAs -ArgumentList $argsList -Wait -PassThru
        exit $process.ExitCode
    } catch {
        Write-Host "Administrator approval is required to install into the Steam folder." -ForegroundColor Yellow
        Write-Host "No changes were made. Double-click INSTALL-OUTLAW-MENU.bat and click Yes when Windows asks."
        Read-Host "Press Enter to close"
        exit 1
    }
}

try {
    $SourceDir = (Resolve-Path -LiteralPath $SourceDir).Path
    Write-Host "=====================================================" -ForegroundColor Green
    Write-Host "  OUTLAW MENU - ONE-CLICK INSTALLER" -ForegroundColor Green
    Write-Host "=====================================================" -ForegroundColor Green
    Write-Host "Installer folder: $SourceDir"

    $hasFull = Test-Path -LiteralPath (Join-Path $SourceDir 'ue4ss\UE4SS.dll')
    $hasMod = Test-Path -LiteralPath (Join-Path $SourceDir 'ue4ss\Mods\OutlawMenu\Scripts\main.lua')
    if (-not $hasFull -and -not $hasMod) {
        throw "This folder does not contain the Outlaw Menu package. Extract the whole ZIP first, then run INSTALL-OUTLAW-MENU.bat from the extracted folder."
    }

    # 1. Find the Far Far West Win64 folder automatically.
    Write-Step "Finding Far Far West"
    $win64 = ''
    if ($GameWin64) {
        if (Test-Path -LiteralPath (Join-Path $GameWin64 'FarFarWest-Win64-Shipping.exe')) {
            $win64 = (Resolve-Path -LiteralPath $GameWin64).Path
        } else {
            throw "FarFarWest-Win64-Shipping.exe was not found in $GameWin64"
        }
    } else {
        $candidates = New-Object System.Collections.Generic.List[string]
        $steamRoots = New-Object System.Collections.Generic.List[string]
        foreach ($key in @(
                'HKCU:\Software\Valve\Steam',
                'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam',
                'HKLM:\SOFTWARE\Valve\Steam')) {
            try {
                if (Test-Path $key) {
                    $props = Get-ItemProperty -Path $key -ErrorAction SilentlyContinue
                    foreach ($prop in @('SteamPath', 'InstallPath')) {
                        $value = $props.$prop
                        if ($value) {
                            $value = $value -replace '/', '\'
                            if (-not $steamRoots.Contains($value)) { $steamRoots.Add($value) }
                        }
                    }
                }
            } catch { }
        }
        foreach ($defaultSteam in @(
                'C:\Program Files (x86)\Steam',
                'C:\Program Files\Steam',
                'D:\Steam',
                'D:\SteamLibrary',
                'E:\Steam',
                'E:\SteamLibrary')) {
            if ((Test-Path -LiteralPath $defaultSteam) -and -not $steamRoots.Contains($defaultSteam)) {
                $steamRoots.Add($defaultSteam)
            }
        }
        $libraries = New-Object System.Collections.Generic.List[string]
        foreach ($steam in $steamRoots) {
            if (-not $libraries.Contains($steam)) { $libraries.Add($steam) }
            $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
            if (Test-Path -LiteralPath $vdf) {
                try {
                    $text = Get-Content -LiteralPath $vdf -Raw
                    foreach ($m in [regex]::Matches($text, '"path"\s+"([^"]+)"')) {
                        $lib = $m.Groups[1].Value -replace '\\\\', '\'
                        if ((Test-Path -LiteralPath $lib) -and -not $libraries.Contains($lib)) {
                            $libraries.Add($lib)
                        }
                    }
                } catch { }
            }
        }
        foreach ($lib in $libraries) {
            $candidates.Add((Join-Path $lib 'steamapps\common\FarFarWest\FarFarWest\Binaries\Win64'))
        }
        foreach ($candidate in $candidates) {
            if (Test-Path -LiteralPath (Join-Path $candidate 'FarFarWest-Win64-Shipping.exe')) {
                $win64 = (Resolve-Path -LiteralPath $candidate).Path
                break
            }
        }
    }
    if (-not $win64) {
        Write-Host "Could not find Far Far West automatically." -ForegroundColor Yellow
        $entered = Read-Host "Paste the Win64 folder path (the folder containing FarFarWest-Win64-Shipping.exe)"
        $entered = $entered.Trim().Trim('"')
        if ($entered -and (Test-Path -LiteralPath (Join-Path $entered 'FarFarWest-Win64-Shipping.exe'))) {
            $win64 = (Resolve-Path -LiteralPath $entered).Path
        } else {
            throw "FarFarWest-Win64-Shipping.exe was not found there. Nothing was changed."
        }
    }
    Write-Host "Found game folder: $win64" -ForegroundColor Green

    # 2. Close the game if it is running.
    $running = Get-Process -Name 'FarFarWest-Win64-Shipping', 'FarFarWest' -ErrorAction SilentlyContinue
    if ($running) {
        Write-Host "Far Far West is currently running." -ForegroundColor Yellow
        $answer = Read-Host "Close the game and continue? [Y/n]"
        if ($answer -and $answer.Trim().ToLower().StartsWith('n')) {
            Write-Host "Install cancelled. Close the game and run INSTALL-OUTLAW-MENU.bat again."
            exit 0
        }
        $running | ForEach-Object { try { Stop-Process -Id $_.Id -Force -ErrorAction SilentlyContinue } catch { } }
        Start-Sleep -Seconds 2
    }

    # 3. Back up any existing installation.
    Write-Step "Backing up existing files"
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backupRoot = Join-Path $win64 'OutlawMenu-Backups'
    $backup = Join-Path $backupRoot $stamp
    if (Test-Path -LiteralPath $backup) {
        $suffix = 2
        while (Test-Path -LiteralPath ($backup + '-' + $suffix)) { $suffix++ }
        $backup = $backup + '-' + $suffix
    }
    $existingUe4ss = Join-Path $win64 'ue4ss'
    $existingDwm = Join-Path $win64 'dwmapi.dll'
    $existingMod = Join-Path $existingUe4ss 'Mods\OutlawMenu'
    $hadAnything = $false
    if (Test-Path -LiteralPath $existingUe4ss) {
        New-Item -ItemType Directory -Force -Path $backup | Out-Null
        Copy-Item -LiteralPath $existingUe4ss -Destination (Join-Path $backup 'ue4ss') -Recurse -Force
        $hadAnything = $true
    }
    if (Test-Path -LiteralPath $existingDwm) {
        New-Item -ItemType Directory -Force -Path $backup | Out-Null
        Copy-Item -LiteralPath $existingDwm -Destination (Join-Path $backup 'dwmapi.dll') -Force
        $hadAnything = $true
    }
    if ($hadAnything) { Write-Host "Backup saved to: $backup" -ForegroundColor Green }
    else { Write-Host "No previous ue4ss/dwmapi.dll to back up." }

    # Preserve the user's Outlaw Menu settings across an update.
    $savedConfig = $null
    $oldConfigPath = Join-Path $existingMod 'config.txt'
    if (Test-Path -LiteralPath $oldConfigPath) {
        $savedConfig = Get-Content -LiteralPath $oldConfigPath -Raw
        Write-Host "Keeping your existing Outlaw Menu settings (config.txt)."
    }

    # 4. Install the mod files.
    Write-Step "Installing Outlaw Menu"
    $destMod = Join-Path $win64 'ue4ss\Mods\OutlawMenu'
    if ($hasFull) {
        Write-Host "Installing complete package (Outlaw Menu + UE4SS)..."
        if (Test-Path -LiteralPath $existingUe4ss) { Remove-Item -LiteralPath $existingUe4ss -Recurse -Force }
        Copy-Item -LiteralPath (Join-Path $SourceDir 'ue4ss') -Destination $win64 -Recurse -Force
        Copy-Item -LiteralPath (Join-Path $SourceDir 'dwmapi.dll') -Destination (Join-Path $win64 'dwmapi.dll') -Force
    } else {
        Write-Host "Installing mod-only package into your existing UE4SS..."
        if (-not (Test-Path -LiteralPath (Join-Path $win64 'ue4ss\UE4SS.dll'))) {
            throw "UE4SS is not installed in $win64\ue4ss. Use the WithUE4SS package instead."
        }
        if (Test-Path -LiteralPath $destMod) { Remove-Item -LiteralPath $destMod -Recurse -Force }
        $modsDir = Join-Path $win64 'ue4ss\Mods'
        New-Item -ItemType Directory -Force -Path $modsDir | Out-Null
        Copy-Item -LiteralPath (Join-Path $SourceDir 'ue4ss\Mods\OutlawMenu') -Destination $modsDir -Recurse -Force
    }
    if ($savedConfig -ne $null -and (Test-Path -LiteralPath $destMod)) {
        Set-Content -LiteralPath (Join-Path $destMod 'config.txt') -Value $savedConfig -Encoding ascii
    }

    # 5. Verify the installed mod.
    Write-Step "Verifying installation"
    $required = @(
        'enabled.txt',
        'Scripts\main.lua',
        'Scripts\Noclip.lua',
        'Scripts\World.lua',
        'Scripts\Teleport.lua',
        'Scripts\Cheats.lua',
        'Scripts\Aimbot.lua',
        'Scripts\SelfRevive.lua'
    )
    $missing = @()
    foreach ($item in $required) {
        if (-not (Test-Path -LiteralPath (Join-Path $destMod $item))) { $missing += $item }
    }
    if ($missing.Count -gt 0) {
        throw "Installation check failed - missing: $($missing -join ', '). Your backup is at $backup"
    }
    $version = ''
    try {
        $mainText = Get-Content -LiteralPath (Join-Path $destMod 'Scripts\main.lua') -Raw
        if ($mainText -match "local VERSION = '([^']+)'") { $version = $Matches[1] }
    } catch { }
    Write-Host "Verified Outlaw Menu v$version at $destMod" -ForegroundColor Green
    Write-Host ""
    Write-Host "SUCCESS! Outlaw Menu is installed." -ForegroundColor Green
    Write-Host "In game press F8 or Insert to open the menu."
    Write-Host "Default keys: Noclip N, Combat Noclip toggle H, Teleport-to-Look J (rebind in SETTINGS / TELEPORT)."
    if ($hadAnything) { Write-Host "Previous files backup: $backup" }

    if (-not $SkipLaunch) {
        Write-Host ""
        $launch = Read-Host "Launch Far Far West now? [Y/n]"
        if (-not $launch -or -not $launch.Trim().ToLower().StartsWith('n')) {
            try { Start-Process 'steam://rungameid/3124540' } catch { Write-Host "Could not launch Steam automatically. Launch Far Far West from Steam." }
        }
    }
} catch {
    Write-Host ""
    Write-Host "INSTALL FAILED: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "Your existing files were not deleted (backup path is shown above if one was made)."
    exit 1
}
