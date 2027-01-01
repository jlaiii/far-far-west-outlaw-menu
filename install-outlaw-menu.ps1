[CmdletBinding()]
param(
    [string]$SourceDir = '',
    [string]$GameWin64 = '',
    [switch]$SkipLaunch,
    [switch]$NoPause,
    [switch]$Diagnose
)

$ErrorActionPreference = 'Stop'

$script:LogFile = Join-Path $env:TEMP 'OutlawMenu-Install.log'
$script:InstallerTitle = 'OUTLAW MENU - ONE-CLICK INSTALLER / DOCTOR'
$script:ExpectedBuild = '0.4.0.2 (CL 5353)'
$script:BackupPath = ''
$script:InstallStarted = $false
$script:RequiredModFiles = @(
    'enabled.txt',
    'Scripts\main.lua',
    'Scripts\Util.lua',
    'Scripts\CanvasView.lua',
    'Scripts\MousePanel.lua',
    'Scripts\Cheats.lua',
    'Scripts\Noclip.lua',
    'Scripts\World.lua',
    'Scripts\Teleport.lua',
    'Scripts\Aimbot.lua',
    'Scripts\SelfRevive.lua',
    'Scripts\DropLoop.lua',
    'Scripts\Players.lua'
)

function Write-Log([string]$Message, [string]$Level = 'INFO') {
    try {
        $stamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
        Add-Content -LiteralPath $script:LogFile -Value ("[{0}] [{1}] {2}" -f $stamp, $Level, $Message) -Encoding UTF8
    } catch { }
}

function Say([string]$Message, [string]$Color = 'Gray') {
    Write-Host $Message -ForegroundColor $Color
    Write-Log $Message
}

function Step([string]$Text) {
    Write-Host ""
    Write-Host "== $Text ==" -ForegroundColor Cyan
    Write-Log "== $Text =="
}

function Quote-PS([string]$Value) {
    return "'" + $Value.Replace("'", "''") + "'"
}

function Test-Admin {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        $principal = New-Object Security.Principal.WindowsPrincipal($identity)
        return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch {
        return $false
    }
}

function Normalize-Dir([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    $p = $Path.Trim().Trim('"')
    if ($p -eq '') { return '' }
    try {
        if (Test-Path -LiteralPath $p) {
            $p = (Resolve-Path -LiteralPath $p).Path
        } else {
            $p = [System.IO.Path]::GetFullPath($p)
        }
    } catch { }
    if ($p.Length -gt 3) {
        $p = $p.TrimEnd('\', '/')
    } elseif ($p -match '^[A-Za-z]:[\\/]$') {
        $p = $p.Substring(0, 2) + '\'
    }
    return $p
}

if (-not $SourceDir) {
    if ($PSScriptRoot) { $SourceDir = $PSScriptRoot }
    elseif ($MyInvocation.MyCommand.Path) { $SourceDir = Split-Path -Parent $MyInvocation.MyCommand.Path }
}
$SourceDir = Normalize-Dir $SourceDir
if ($SourceDir) { Write-Log "source=$SourceDir" }

# ---------------------------------------------------------------------------
# Relaunch as Administrator safely.
#
# Old v0.5.7-v0.5.22 installer bug: the .bat passed %~dp0 (which ends in a
# trailing backslash) as -SourceDir, and the old self-elevation wrapped it as
# -SourceDir "C:\...\folder\" . Windows parses \" as an escaped quote, so the
# elevated child received a path containing a literal quote and PowerShell
# failed with "Illegal characters in path." We now trim trailing separators and
# pass the whole command as -EncodedCommand, so spaces, &, ', [ ], Unicode and
# trailing backslashes all survive UAC unchanged.
# ---------------------------------------------------------------------------
$alreadyElevated = $false
if (-not $Diagnose -and -not $GameWin64 -and -not (Test-Admin)) {
    $scriptPath = $PSCommandPath
    if (-not $scriptPath) { $scriptPath = $MyInvocation.MyCommand.Path }
    $inner = "& " + (Quote-PS $scriptPath) + " -SourceDir " + (Quote-PS $SourceDir)
    if ($SkipLaunch) { $inner += " -SkipLaunch" }
    if ($NoPause) { $inner += " -NoPause" }
    $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($inner))
    try {
        $winPs = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        if (-not (Test-Path -LiteralPath $winPs)) { $winPs = 'powershell.exe' }
        $proc = Start-Process -FilePath $winPs -Verb RunAs -ArgumentList @(
            '-NoLogo', '-NoProfile', '-ExecutionPolicy', 'Bypass',
            '-EncodedCommand', $encoded
        ) -Wait -PassThru
        exit $proc.ExitCode
    } catch {
        Write-Host ""
        Write-Host "Administrator approval is required to install into the Steam game folder." -ForegroundColor Yellow
        Write-Host "No changes were made. Double-click INSTALL-OUTLAW-MENU.bat and click Yes when Windows asks."
        if (-not $NoPause) { try { Read-Host "Press Enter to close this window" | Out-Null } catch { } }
        exit 1
    }
} elseif (-not $Diagnose -and -not $GameWin64 -and (Test-Admin)) {
    $alreadyElevated = $true
}

function Test-Win64Dir([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return $false }
    return (Test-Path -LiteralPath (Join-Path $Path 'FarFarWest-Win64-Shipping.exe') -PathType Leaf)
}

function Find-Win64FromRoot([string]$Root) {
    if ([string]::IsNullOrWhiteSpace($Root)) { return '' }
    $rootPath = Normalize-Dir $Root
    if (-not (Test-Path -LiteralPath $rootPath -PathType Container)) { return '' }
    $exeName = 'FarFarWest-Win64-Shipping.exe'
    $direct = @(
        $rootPath,
        (Join-Path $rootPath 'Binaries\Win64'),
        (Join-Path $rootPath 'FarFarWest\Binaries\Win64'),
        (Join-Path $rootPath 'FarFarWest\FarFarWest\Binaries\Win64'),
        (Join-Path $rootPath 'steamapps\common\FarFarWest\FarFarWest\Binaries\Win64'),
        (Join-Path $rootPath 'common\FarFarWest\FarFarWest\Binaries\Win64')
    )
    foreach ($dir in $direct) {
        if (Test-Path -LiteralPath (Join-Path $dir $exeName) -PathType Leaf) {
            return (Normalize-Dir $dir)
        }
    }
    # Bounded search below a user-picked folder (Win64 / FarFarWest / common / SteamLibrary).
    $queue = New-Object 'System.Collections.Generic.Queue[object]'
    $queue.Enqueue(@($rootPath, 0))
    while ($queue.Count -gt 0) {
        $item = $queue.Dequeue()
        $dir = [string]$item[0]
        $depth = [int]$item[1]
        if ($depth -ge 7) { continue }
        $subs = @()
        try { $subs = [System.IO.Directory]::GetDirectories($dir) } catch { continue }
        foreach ($sub in $subs) {
            if (Test-Path -LiteralPath (Join-Path $sub $exeName) -PathType Leaf) {
                return (Normalize-Dir $sub)
            }
            $leaf = Split-Path -Leaf $sub
            if ($leaf -match '^(?i)(FarFarWest|Binaries|Win64|steamapps|common|SteamLibrary|Steam)$') {
                $queue.Enqueue(@($sub, ($depth + 1)))
            }
        }
    }
    return ''
}

function Add-UniqueRoot([string]$Path) {
    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    $p = $Path.Trim().Trim('"')
    if (-not $p) { return }
    try { $p = $p -replace '/', '\' } catch { }
    if ($script:GameRoots -notcontains $p) { $script:GameRoots += $p }
}

function Find-GameWin64 {
    $script:GameRoots = @()
    $libraries = @()

    # 1. A running Far Far West process knows its own folder.
    try {
        foreach ($proc in @(Get-Process -Name 'FarFarWest-Win64-Shipping' -ErrorAction SilentlyContinue)) {
            try {
                if ($proc.Path) {
                    $dir = Split-Path -Parent $proc.Path
                    if (Test-Win64Dir $dir) { return (Normalize-Dir $dir) }
                    Add-UniqueRoot (Split-Path -Parent (Split-Path -Parent $dir))
                }
            } catch { }
        }
    } catch { }

    # 2. Steam registry roots.
    foreach ($key in @(
            'HKCU:\Software\Valve\Steam',
            'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam',
            'HKLM:\SOFTWARE\Valve\Steam',
            'HKCU:\Software\Valve\Steam\Apps\3124540')) {
        try {
            if (Test-Path -LiteralPath $key) {
                $props = Get-ItemProperty -Path $key -ErrorAction SilentlyContinue
                foreach ($name in @('SteamPath', 'InstallPath', 'InstallLocation')) {
                    $value = $props.$name
                    if ($value) { Add-UniqueRoot ([string]$value) }
                }
            }
        } catch { }
    }

    # 3. Windows "Steam App 3124540" uninstall entry (InstallLocation).
    foreach ($key in @(
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\Steam App 3124540',
            'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Steam App 3124540',
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\Steam App 3124540')) {
        try {
            if (Test-Path -LiteralPath $key) {
                $props = Get-ItemProperty -Path $key -ErrorAction SilentlyContinue
                if ($props.InstallLocation) { Add-UniqueRoot ([string]$props.InstallLocation) }
            }
        } catch { }
    }

    # 4. Common Steam install locations on every fixed drive.
    $drives = @()
    try { $drives = @(Get-PSDrive -PSProvider FileSystem -ErrorAction SilentlyContinue | ForEach-Object { $_.Root }) } catch { }
    foreach ($drive in $drives) {
        foreach ($rel in @('Steam', 'SteamLibrary', 'Games\Steam', 'Games\SteamLibrary',
                'Program Files (x86)\Steam', 'Program Files\Steam')) {
            try { Add-UniqueRoot (Join-Path $drive $rel) } catch { }
        }
    }
    foreach ($fixed in @('C:\Program Files (x86)\Steam', 'C:\Program Files\Steam', 'D:\Steam', 'D:\SteamLibrary', 'E:\Steam', 'E:\SteamLibrary')) {
        Add-UniqueRoot $fixed
    }

    # 5. Parse Steam libraryfolders.vdf from every candidate Steam root.
    foreach ($steam in @($script:GameRoots)) {
        if (-not (Test-Path -LiteralPath $steam -PathType Container)) { continue }
        if ($libraries -notcontains $steam) { $libraries += $steam }
        $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf -PathType Leaf) {
            try {
                $text = Get-Content -LiteralPath $vdf -Raw -ErrorAction Stop
                foreach ($m in [regex]::Matches($text, '"path"\s+"([^"]+)"')) {
                    $lib = $m.Groups[1].Value -replace '\\\\', '\'
                    if ((Test-Path -LiteralPath $lib -PathType Container) -and ($libraries -notcontains $lib)) {
                        $libraries += $lib
                    }
                }
            } catch { }
        }
    }

    foreach ($lib in $libraries) {
        if (Test-Path -LiteralPath $lib -PathType Container) {
            $direct = Join-Path $lib 'steamapps\common\FarFarWest\FarFarWest\Binaries\Win64'
            if (Test-Win64Dir $direct) { return (Normalize-Dir $direct) }
            $found = Find-Win64FromRoot (Join-Path $lib 'steamapps\common\FarFarWest')
            if ($found) { return $found }
            $found = Find-Win64FromRoot $lib
            if ($found) { return $found }
        }
    }
    foreach ($root in @($script:GameRoots)) {
        if (Test-Path -LiteralPath $root -PathType Container) {
            $found = Find-Win64FromRoot $root
            if ($found) { return $found }
        }
    }
    return ''
}

function Select-GameFolderInteractively {
    $picked = ''
    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
        $dialog.Description = 'Select the Far Far West folder (or Win64 folder containing FarFarWest-Win64-Shipping.exe)'
        $dialog.ShowNewFolderButton = $false
        if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $picked = $dialog.SelectedPath
        }
    } catch { }
    if (-not $picked) {
        try {
            $typed = Read-Host 'Paste the Win64 folder path (the folder containing FarFarWest-Win64-Shipping.exe)'
            if ($typed) { $picked = $typed.Trim().Trim('"') }
        } catch { }
    }
    if (-not $picked) { return '' }
    $found = Find-Win64FromRoot $picked
    if ($found) { return $found }
    return ''
}

function Resolve-GameFolder([string]$Requested) {
    if ($Requested) {
        $found = Find-Win64FromRoot $Requested
        if ($found) { return $found }
        throw "FarFarWest-Win64-Shipping.exe was not found in or under: $Requested"
    }
    $found = Find-GameWin64
    if ($found) { return $found }
    Write-Host ""
    Write-Host "Could not find Far Far West automatically." -ForegroundColor Yellow
    Write-Host "Select your Far Far West folder in the window that opens (or paste its path)." -ForegroundColor Yellow
    $picked = Select-GameFolderInteractively
    if ($picked) { return $picked }
    throw "FarFarWest-Win64-Shipping.exe was not found. Extract the full ZIP, make sure Far Far West is installed through Steam, and run INSTALL-OUTLAW-MENU.bat again."
}

function Get-GameVersionInfo([string]$Win64Dir) {
    try {
        $exe = Join-Path $Win64Dir 'FarFarWest-Win64-Shipping.exe'
        $info = (Get-Item -LiteralPath $exe).VersionInfo
        if ($info.ProductVersion) { return [string]$info.ProductVersion }
        if ($info.FileVersion) { return [string]$info.FileVersion }
    } catch { }
    return ''
}

function Get-ModVersion([string]$ModDir) {
    try {
        $main = Join-Path $ModDir 'Scripts\main.lua'
        if (Test-Path -LiteralPath $main -PathType Leaf) {
            $text = Get-Content -LiteralPath $main -Raw -ErrorAction Stop
            if ($text -match "local VERSION = '([^']+)'") { return [string]$Matches[1] }
        }
    } catch { }
    return ''
}

function Assert-PackageComplete([string]$SourceDir, [bool]$Full) {
    # Preflight the source package before touching the game folder, so a
    # half-extracted/corrupted ZIP never leaves the game in a partly updated state.
    $modRoot = Join-Path $SourceDir 'ue4ss\Mods\OutlawMenu'
    $missing = @()
    foreach ($item in $script:RequiredModFiles) {
        if (-not (Test-Path -LiteralPath (Join-Path $modRoot $item) -PathType Leaf)) { $missing += "ue4ss\Mods\OutlawMenu\$item" }
    }
    if ($Full) {
        foreach ($item in @('dwmapi.dll', 'ue4ss\UE4SS.dll', 'ue4ss\UE4SS-settings.ini', 'ue4ss\UE4SS_Signatures\StaticConstructObject.lua')) {
            if (-not (Test-Path -LiteralPath (Join-Path $SourceDir $item) -PathType Leaf)) { $missing += $item }
        }
    }
    if ($missing.Count -gt 0) {
        throw ("The Outlaw Menu package looks incomplete (missing: {0}). Right-click the downloaded ZIP, choose Extract All..., open the extracted folder, and run INSTALL-OUTLAW-MENU.bat again. If the problem continues, download the archive again." -f ($missing -join ', '))
    }
}

function Show-Doctor([string]$Win64Dir) {
    Say "$($script:InstallerTitle) (doctor)" 'Cyan'
    $report = New-Object System.Collections.Generic.List[string]
    function Add-Line([string]$Status, [string]$Text) {
        $line = "[$Status] $Text"
        if ($Status -eq 'OK') { Write-Host $line -ForegroundColor Green }
        elseif ($Status -eq 'FAIL') { Write-Host $line -ForegroundColor Red }
        else { Write-Host $line -ForegroundColor Yellow }
        $report.Add($line) | Out-Null
        Write-Log $line
    }

    $issues = 0
    $gameExe = Join-Path $Win64Dir 'FarFarWest-Win64-Shipping.exe'
    if (Test-Path -LiteralPath $gameExe -PathType Leaf) {
        Add-Line 'OK' "Game folder: $Win64Dir"
        $ver = Get-GameVersionInfo $Win64Dir
        if ($ver) {
            if ($ver -match '5353' -or $ver -match '0\.4\.0\.2') {
                Add-Line 'OK' "Game executable: $ver (supported build 0.4.0.2 / CL 5353)"
            } else {
                Add-Line 'WARN' "Game executable reports $ver - Outlaw Menu is tested on 0.4.0.2 (CL 5353). If the menu is broken, the game may have updated."
            }
        }
    } else {
        Add-Line 'FAIL' "Game executable missing in $Win64Dir"
        $issues++
    }

    $dwm = Join-Path $Win64Dir 'dwmapi.dll'
    if (Test-Path -LiteralPath $dwm -PathType Leaf) {
        Add-Line 'OK' "UE4SS loader proxy: dwmapi.dll present"
    } else {
        Add-Line 'FAIL' "dwmapi.dll is missing - use the WithUE4SS package and run INSTALL-OUTLAW-MENU.bat"
        $issues++
    }
    $ue4ssDir = Join-Path $Win64Dir 'ue4ss'
    $ue4ssDll = Join-Path $ue4ssDir 'UE4SS.dll'
    if (Test-Path -LiteralPath $ue4ssDll -PathType Leaf) {
        Add-Line 'OK' "UE4SS core: ue4ss\UE4SS.dll present"
    } else {
        Add-Line 'FAIL' "ue4ss\UE4SS.dll is missing - use the WithUE4SS package and run INSTALL-OUTLAW-MENU.bat"
        $issues++
    }
    $settings = Join-Path $ue4ssDir 'UE4SS-settings.ini'
    if (Test-Path -LiteralPath $settings -PathType Leaf) {
        Add-Line 'OK' "UE4SS settings: ue4ss\UE4SS-settings.ini present"
    } else {
        Add-Line 'FAIL' "ue4ss\UE4SS-settings.ini is missing - run INSTALL-OUTLAW-MENU.bat to repair"
        $issues++
    }
    $sig = Join-Path $ue4ssDir 'UE4SS_Signatures\StaticConstructObject.lua'
    if (Test-Path -LiteralPath $sig -PathType Leaf) {
        Add-Line 'OK' "UE4SS signatures: StaticConstructObject.lua present"
    } else {
        Add-Line 'FAIL' "UE4SS 0.4.0.2 signatures are missing - use the WithUE4SS package and run INSTALL-OUTLAW-MENU.bat"
        $issues++
    }

    $modDir = Join-Path $ue4ssDir 'Mods\OutlawMenu'
    if (Test-Path -LiteralPath $modDir -PathType Container) {
        $modVersion = Get-ModVersion $modDir
        $scriptCount = 0
        try { $scriptCount = @(Get-ChildItem -LiteralPath (Join-Path $modDir 'Scripts') -Filter '*.lua' -File -ErrorAction SilentlyContinue).Count } catch { }
        if ($modVersion) {
            Add-Line 'OK' "Mod files: OutlawMenu v$modVersion ($scriptCount Lua scripts)"
        } else {
            Add-Line 'FAIL' "OutlawMenu folder exists but Scripts\main.lua has no readable version - reinstall"
            $issues++
        }
    } else {
        Add-Line 'FAIL' "Mod not installed: ue4ss\Mods\OutlawMenu is missing - run INSTALL-OUTLAW-MENU.bat"
        $issues++
    }

    $enabled = Join-Path $modDir 'enabled.txt'
    if (Test-Path -LiteralPath $enabled -PathType Leaf) {
        $enabledText = ''
        try { $enabledText = (Get-Content -LiteralPath $enabled -Raw -ErrorAction Stop).Trim() } catch { }
        if ($enabledText -match 'OutlawMenu') {
            Add-Line 'OK' "Mod enabled: enabled.txt = '$enabledText'"
        } else {
            Add-Line 'FAIL' "enabled.txt does not name OutlawMenu - run INSTALL-OUTLAW-MENU.bat to repair"
            $issues++
        }
    } else {
        Add-Line 'FAIL' "enabled.txt is missing from the OutlawMenu folder - run INSTALL-OUTLAW-MENU.bat to repair"
        $issues++
    }

    $config = Join-Path $modDir 'config.txt'
    if (Test-Path -LiteralPath $config -PathType Leaf) {
        Add-Line 'OK' "Saved mod settings: config.txt present"
    } else {
        Add-Line 'INFO' "Saved mod settings: no config.txt yet (defaults are used until you press SAVE MOD SETTINGS)"
    }

    $ueLog = Join-Path $ue4ssDir 'UE4SS.log'
    if (Test-Path -LiteralPath $ueLog -PathType Leaf) {
        try {
            $logText = Get-Content -LiteralPath $ueLog -Raw -ErrorAction Stop
            if (($logText -match "Mod 'OutlawMenu' has enabled\.txt, starting mod") -or
                ($logText -match "Starting Lua mod 'OutlawMenu'") -or
                ($logText -match '\[OutlawMenu\]')) {
                Add-Line 'OK' "UE4SS log: OutlawMenu was started by UE4SS"
            } else {
                Add-Line 'FAIL' "UE4SS log does not show OutlawMenu starting - launch the game once; if still missing, repair or check antivirus"
                $issues++
            }
            if ($logText -match 'Outlaw Menu v[\d\.]+ loaded') {
                Add-Line 'OK' "UE4SS log: Outlaw Menu loaded successfully (menu: Insert / F8)"
            } else {
                Add-Line 'WARN' "UE4SS log has no 'Outlaw Menu loaded' line yet - start the game and open the menu once, then run this doctor again"
            }
        } catch {
            Add-Line 'WARN' "Could not read UE4SS.log: $($_.Exception.Message)"
        }
    } else {
        Add-Line 'WARN' "ue4ss\UE4SS.log not found - launch the game once, then run this doctor again"
    }

    try {
        $latestCrash = Get-ChildItem -LiteralPath $ue4ssDir -Filter 'crash_*.dmp' -File -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($latestCrash) {
            Add-Line 'INFO' ("Latest UE4SS crash dump: {0} ({1})" -f $latestCrash.Name, $latestCrash.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'))
        }
    } catch { }

    $running = @(Get-Process -Name 'FarFarWest-Win64-Shipping', 'FarFarWest' -ErrorAction SilentlyContinue)
    if ($running.Count -gt 0) {
        Add-Line 'INFO' "Far Far West is running (public menu opens with Insert or F8)"
    }

    if ($issues -gt 0) {
        Add-Line 'FAIL' "$issues issue(s) found. Double-click INSTALL-OUTLAW-MENU.bat to repair automatically (it backs up first and keeps config.txt)."
    } else {
        Add-Line 'OK' "No blocking installation problems found. If the menu still does not open: launch the game, press F8/Insert, and check the UE4SS log lines above."
    }

    $reportPath = ''
    try {
        $desktop = [Environment]::GetFolderPath('Desktop')
        if ($desktop -and (Test-Path -LiteralPath $desktop)) {
            $reportPath = Join-Path $desktop 'OutlawMenu-Diagnostics.txt'
        }
    } catch { }
    if (-not $reportPath) { $reportPath = Join-Path $env:TEMP 'OutlawMenu-Diagnostics.txt' }
    try {
        $header = @(
            "Outlaw Menu Doctor",
            "Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')",
            "Game folder: $Win64Dir",
            "Installer log: $($script:LogFile)",
            ""
        )
        Set-Content -LiteralPath $reportPath -Value ($header + $report.ToArray()) -Encoding UTF8
        Write-Host ""
        Write-Host "Diagnostics report saved to: $reportPath" -ForegroundColor Cyan
    } catch {
        Write-Host "Could not save diagnostics report: $($_.Exception.Message)" -ForegroundColor Yellow
    }

    # Ready-to-share issue report ZIP: diagnostics + game/mod logs + config +
    # latest in-game debug report + newest crash dump (if any).
    $issueZipPath = ''
    try {
        $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
        $issueDir = Join-Path $env:TEMP "OutlawMenu-Issue-Report-$stamp"
        New-Item -ItemType Directory -Path $issueDir -Force | Out-Null
        if (Test-Path -LiteralPath $reportPath -PathType Leaf) {
            Copy-Item -LiteralPath $reportPath -Destination (Join-Path $issueDir 'OutlawMenu-Diagnostics.txt') -Force
        }
        $copyList = @(
            @{ Path = (Join-Path $ue4ssDir 'UE4SS.log'); Name = 'UE4SS.log' },
            @{ Path = (Join-Path $modDir 'actions.log'); Name = 'actions.log' },
            @{ Path = (Join-Path $modDir 'actions-prev.log'); Name = 'actions-prev.log' },
            @{ Path = (Join-Path $modDir 'last-crash.txt'); Name = 'last-crash.txt' },
            @{ Path = (Join-Path $modDir 'diagnostics-last.txt'); Name = 'diagnostics-last.txt' },
            @{ Path = (Join-Path $modDir 'diagnostics-prev.txt'); Name = 'diagnostics-prev.txt' },
            @{ Path = (Join-Path $modDir 'config.txt'); Name = 'config.txt' },
            @{ Path = $script:LogFile; Name = 'OutlawMenu-Install.log' }
        )
        foreach ($item in $copyList) {
            if ($item.Path -and (Test-Path -LiteralPath $item.Path -PathType Leaf)) {
                try { Copy-Item -LiteralPath $item.Path -Destination (Join-Path $issueDir $item.Name) -Force } catch { }
            }
        }
        try {
            $debugDir = Join-Path $modDir 'debug-reports'
            if (Test-Path -LiteralPath $debugDir -PathType Container) {
                $latestDebug = Get-ChildItem -LiteralPath $debugDir -File -ErrorAction SilentlyContinue |
                    Sort-Object LastWriteTime -Descending | Select-Object -First 1
                if ($latestDebug) {
                    Copy-Item -LiteralPath $latestDebug.FullName -Destination (Join-Path $issueDir $latestDebug.Name) -Force
                }
            }
        } catch { }
        try {
            $latestCrash = Get-ChildItem -LiteralPath $ue4ssDir -Filter 'crash_*.dmp' -File -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending | Select-Object -First 1
            if ($latestCrash) {
                Copy-Item -LiteralPath $latestCrash.FullName -Destination (Join-Path $issueDir $latestCrash.Name) -Force
            }
        } catch { }
        $issueReadme = @(
            "Outlaw Menu issue report",
            "Generated: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')",
            "Mod version: $modVersion",
            "Game folder: $Win64Dir",
            "",
            "Send this ZIP to the Outlaw Menu developer (GitHub issue or Nexus Mods page 153).",
            "It contains the doctor report, UE4SS/Outlaw Menu logs, config.txt if present,",
            "the latest in-game debug report if captured, and the latest crash dump if present.",
            "Nothing is uploaded automatically."
        )
        Set-Content -LiteralPath (Join-Path $issueDir 'HOW-TO-SHARE.txt') -Value $issueReadme -Encoding UTF8
        $desktopZip = $null
        try {
            $desktop = [Environment]::GetFolderPath('Desktop')
            if ($desktop -and (Test-Path -LiteralPath $desktop)) {
                $desktopZip = Join-Path $desktop "OutlawMenu-Issue-Report-$stamp.zip"
            }
        } catch { }
        if (-not $desktopZip) { $desktopZip = Join-Path $env:TEMP "OutlawMenu-Issue-Report-$stamp.zip" }
        Compress-Archive -Path (Join-Path $issueDir '*') -DestinationPath $desktopZip -Force -ErrorAction Stop
        try { Remove-Item -LiteralPath $issueDir -Recurse -Force -ErrorAction SilentlyContinue } catch { }
        $issueZipPath = $desktopZip
        Write-Host ""
        Write-Host "Issue report ZIP saved to: $desktopZip" -ForegroundColor Cyan
        Write-Host "Send that ZIP for support - it contains the logs, config, diagnostics and latest crash dump." -ForegroundColor Cyan
    } catch {
        Write-Host "Could not create issue report ZIP: $($_.Exception.Message)" -ForegroundColor Yellow
        Write-Log "issue report zip failed: $($_.Exception.Message)" 'WARN'
    }
    Write-Host ""
    Write-Host "For help: GitHub github.com/jlaiii/far-far-west-outlaw-menu (issues) or Nexus Mods page 153 (comments)."
    if ($issues -gt 0) { return 1 }
    return 0
}

# ---------------------------------------------------------------------------
# Doctor mode (-Diagnose) is read-only: no UAC needed, no files changed.
# ---------------------------------------------------------------------------
if ($Diagnose) {
    try {
        $win64 = Resolve-GameFolder $GameWin64
        $code = Show-Doctor $win64
        if (-not $NoPause) { try { Read-Host "Press Enter to close this window" | Out-Null } catch { } }
        exit $code
    } catch {
        Write-Host ""
        Write-Host "DOCTOR FAILED: $($_.Exception.Message)" -ForegroundColor Red
        if (-not $NoPause) { try { Read-Host "Press Enter to close this window" | Out-Null } catch { } }
        exit 1
    }
}

try {
    Write-Log "=============================================================="
    Write-Log "Installer start; elevated=$alreadyElevated; SourceDir=$SourceDir"
    Write-Host "=====================================================" -ForegroundColor Green
    Write-Host "  OUTLAW MENU - ONE-CLICK INSTALLER" -ForegroundColor Green
    Write-Host "=====================================================" -ForegroundColor Green
    Write-Host "  Nothing is copied by hand. The installer:"
    Write-Host "   - finds Far Far West automatically"
    Write-Host "   - backs up existing files first (and keeps your settings)"
    Write-Host "   - installs Outlaw Menu and verifies every required file"
    Write-Host "  If Windows asks for administrator permission, click Yes."
    Write-Host "=====================================================" -ForegroundColor Green
    if ($SourceDir) { Write-Host "Installer folder: $SourceDir" }

    $mainLuaInSource = if ($SourceDir) { Join-Path $SourceDir 'ue4ss\Mods\OutlawMenu\Scripts\main.lua' } else { '' }
    $hasFull = if ($SourceDir) { Test-Path -LiteralPath (Join-Path $SourceDir 'ue4ss\UE4SS.dll') -PathType Leaf } else { $false }
    $hasMod = if ($mainLuaInSource) { Test-Path -LiteralPath $mainLuaInSource -PathType Leaf } else { $false }
    if (-not $hasFull -and -not $hasMod) {
        throw "This folder does not contain the Outlaw Menu package. Right-click the downloaded ZIP, choose Extract All..., open the extracted folder, then double-click INSTALL-OUTLAW-MENU.bat. (Do not run the installer from inside the ZIP preview window.)"
    }
    $packageVersion = if ($hasMod) { Get-ModVersion (Join-Path $SourceDir 'ue4ss\Mods\OutlawMenu') } else { '' }
    if ($hasFull) {
        Say "Package: WithUE4SS (Recommended) - installs UE4SS + Outlaw Menu$(if ($packageVersion) { ' v' + $packageVersion } else { '' })" 'Cyan'
    } else {
        Say "Package: ModOnly - installs Outlaw Menu only$(if ($packageVersion) { ' v' + $packageVersion } else { '' }) into your existing UE4SS" 'Cyan'
    }
    Assert-PackageComplete $SourceDir $hasFull
    Write-Log "package: full=$hasFull modOnly=$hasMod version=$packageVersion; preflight OK"

    Step "1 of 5 - Finding Far Far West"
    $win64 = Resolve-GameFolder $GameWin64
    Say "Found game folder: $win64" 'Green'
    $gameVersion = Get-GameVersionInfo $win64
    if ($gameVersion) {
        Say "Game executable version: $gameVersion"
        if ($gameVersion -notmatch '5353' -and $gameVersion -notmatch '0\.4\.0\.2') {
            Say "WARNING: Outlaw Menu is tested on Far Far West 0.4.0.2 (CL 5353). If the game updated, a newer mod release may be required." 'Yellow'
        }
    }

    $sourceNorm = Normalize-Dir $SourceDir
    $win64Norm = Normalize-Dir $win64
    if ($sourceNorm -ieq $win64Norm) {
        throw "Do not extract the package directly into the Win64 game folder and run the installer from there. Extract the ZIP to a separate folder such as Downloads\OutlawMenu, then run INSTALL-OUTLAW-MENU.bat from that folder. (Manual install is still possible; see README-FIRST.txt.)"
    }

    Step "2 of 5 - Closing Far Far West"
    $running = @(Get-Process -Name 'FarFarWest-Win64-Shipping', 'FarFarWest' -ErrorAction SilentlyContinue)
    if ($running.Count -gt 0) {
        Say "Far Far West is currently running." 'Yellow'
        $answer = Read-Host "Close Far Far West and continue? [Y/n] (press Enter = yes)"
        if ($answer -and $answer.Trim().ToLower().StartsWith('n')) {
            Say "Install cancelled. Close Far Far West and run INSTALL-OUTLAW-MENU.bat again." 'Yellow'
            exit 0
        }
        foreach ($proc in $running) {
            try { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue } catch { }
        }
        Start-Sleep -Seconds 2
        $stillRunning = @(Get-Process -Name 'FarFarWest-Win64-Shipping', 'FarFarWest' -ErrorAction SilentlyContinue)
        if ($stillRunning.Count -gt 0) {
            throw "Far Far West is still running. Close it in Task Manager, then run INSTALL-OUTLAW-MENU.bat again."
        }
    } else {
        Say "Game is not running."
    }

    Step "3 of 5 - Backing up existing files"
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
    $script:BackupPath = $backup
    if ($hadAnything) { Say "Backup saved to: $backup" 'Green' }
    else { Say "No previous ue4ss or dwmapi.dll to back up." }

    # Preserve the user's Outlaw Menu settings across an update.
    $savedConfig = $null
    $oldConfigPath = Join-Path $existingMod 'config.txt'
    if (Test-Path -LiteralPath $oldConfigPath -PathType Leaf) {
        $savedConfig = Get-Content -LiteralPath $oldConfigPath -Raw
        Say "Keeping your existing Outlaw Menu settings (config.txt)."
    }

    # For a full install, remember any unrelated UE4SS mods so the fresh UE4SS
    # folder does not delete them (the full backup above still has everything).
    $otherModEntries = @()
    $existingMods = Join-Path $existingUe4ss 'Mods'
    if ($hasFull -and (Test-Path -LiteralPath $existingMods -PathType Container)) {
        $builtinNames = @('BPML_GenericFunctions', 'BPModLoaderMod', 'CheatManagerEnablerMod',
            'ConsoleCommandsMod', 'ConsoleEnablerMod', 'Keybinds', 'LineTraceMod', 'SplitScreenMod',
            'OutlawMenu', 'shared', 'mods.txt', 'mods.json')
        try {
            foreach ($entry in @(Get-ChildItem -LiteralPath $existingMods -Force -ErrorAction SilentlyContinue)) {
                if ($builtinNames -notcontains $entry.Name) { $otherModEntries += $entry.Name }
            }
        } catch { }
    }

    Step "4 of 5 - Installing Outlaw Menu"
    $destMod = Join-Path $win64 'ue4ss\Mods\OutlawMenu'
    $script:InstallStarted = $true
    if ($hasFull) {
        Say "Installing complete package (Outlaw Menu + UE4SS)..."
        if (Test-Path -LiteralPath $existingUe4ss) {
            Remove-Item -LiteralPath $existingUe4ss -Recurse -Force
        }
        Copy-Item -LiteralPath (Join-Path $SourceDir 'ue4ss') -Destination $win64 -Recurse -Force
        Copy-Item -LiteralPath (Join-Path $SourceDir 'dwmapi.dll') -Destination $win64 -Force
        if ($otherModEntries.Count -gt 0) {
            $newMods = Join-Path $win64 'ue4ss\Mods'
            foreach ($name in $otherModEntries) {
                $src = Join-Path (Join-Path $backup 'ue4ss\Mods') $name
                if (Test-Path -LiteralPath $src) {
                    try {
                        Copy-Item -LiteralPath $src -Destination $newMods -Recurse -Force
                        Say "Kept other UE4SS mod: $name"
                    } catch {
                        Say "Could not restore other UE4SS mod '$name' (backup kept at $backup): $($_.Exception.Message)" 'Yellow'
                    }
                }
            }
        }
    } else {
        Say "Installing mod-only package into your existing UE4SS..."
        if (-not (Test-Path -LiteralPath (Join-Path $win64 'ue4ss\UE4SS.dll') -PathType Leaf)) {
            throw "UE4SS is not installed in $win64\ue4ss. This is the ModOnly package. Download the WithUE4SS package (Recommended) and run its INSTALL-OUTLAW-MENU.bat, or install UE4SS first."
        }
        if (Test-Path -LiteralPath $destMod) { Remove-Item -LiteralPath $destMod -Recurse -Force }
        $modsDir = Join-Path $win64 'ue4ss\Mods'
        New-Item -ItemType Directory -Force -Path $modsDir | Out-Null
        Copy-Item -LiteralPath (Join-Path $SourceDir 'ue4ss\Mods\OutlawMenu') -Destination $modsDir -Recurse -Force
    }
    if ($savedConfig -ne $null -and (Test-Path -LiteralPath $destMod)) {
        Set-Content -LiteralPath (Join-Path $destMod 'config.txt') -Value $savedConfig -Encoding ASCII
    }

    # Clear the Windows "downloaded from the internet" mark on installed files.
    try {
        Get-ChildItem -LiteralPath $destMod -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
            try { Unblock-File -LiteralPath $_.FullName -ErrorAction SilentlyContinue } catch { }
        }
        if ($hasFull) {
            try { Unblock-File -LiteralPath (Join-Path $win64 'dwmapi.dll') -ErrorAction SilentlyContinue } catch { }
            try { Unblock-File -LiteralPath (Join-Path $win64 'ue4ss\UE4SS.dll') -ErrorAction SilentlyContinue } catch { }
        }
    } catch { }

    Step "5 of 5 - Verifying installation"
    $required = $script:RequiredModFiles
    $missing = @()
    foreach ($item in $required) {
        if (-not (Test-Path -LiteralPath (Join-Path $destMod $item) -PathType Leaf)) { $missing += $item }
    }
    if ($missing.Count -gt 0) {
        throw "Installation check failed - missing: $($missing -join ', '). Your backup is at $backup"
    }
    $enabledText = (Get-Content -LiteralPath (Join-Path $destMod 'enabled.txt') -Raw).Trim()
    if ($enabledText -notmatch 'OutlawMenu') {
        throw "Installation check failed - enabled.txt does not name OutlawMenu. Your backup is at $backup"
    }
    $version = Get-ModVersion $destMod
    if (-not $version) { throw "Installation check failed - could not read the mod version from main.lua. Your backup is at $backup" }
    if ($hasFull) {
        if (-not (Test-Path -LiteralPath (Join-Path $win64 'ue4ss\UE4SS.dll') -PathType Leaf)) {
            throw "Installation check failed - ue4ss\UE4SS.dll is missing."
        }
        if (-not (Test-Path -LiteralPath (Join-Path $win64 'dwmapi.dll') -PathType Leaf)) {
            throw "Installation check failed - dwmapi.dll is missing."
        }
    }
    Write-Log "Verified Outlaw Menu v$version at $destMod (full=$hasFull)"
    Say "Verified Outlaw Menu v$version at $destMod" 'Green'
    Write-Host ""
    Write-Host "=====================================================" -ForegroundColor Green
    Write-Host "  SUCCESS! Outlaw Menu v$version is installed." -ForegroundColor Green
    Write-Host "=====================================================" -ForegroundColor Green
    Write-Host "WHAT TO DO NEXT"
    Write-Host "  1. Launch Far Far West from Steam (or let this installer launch it)."
    Write-Host "  2. Wait for the bottom-left notice: OUTLAW MENU v$version LOADED."
    Write-Host "  3. Press F8 or Insert to open the menu."
    Write-Host "  Menu not showing? Double-click DIAGNOSE-OUTLAW-MENU.bat and share the ZIP it creates."
    if ($hadAnything) { Write-Host "Previous files backup: $backup" }
    Write-Host "Installer log: $($script:LogFile)"

    if (-not $SkipLaunch) {
        Write-Host ""
        $launch = Read-Host "Launch Far Far West now? [Y/n] (press Enter = yes)"
        if (-not $launch -or -not $launch.Trim().ToLower().StartsWith('n')) {
            try {
                Start-Process 'steam://rungameid/3124540'
                Write-Host "Launching Far Far West through Steam..."
            } catch {
                Write-Host "Could not launch Steam automatically. Open Steam and launch Far Far West." 'Yellow'
            }
        } else {
            Write-Host "Okay - launch Far Far West from Steam when you are ready."
        }
    }
    if (-not $NoPause) {
        Write-Host ""
        try { Read-Host "Press Enter to close this window" | Out-Null } catch { }
    }
    exit 0
} catch {
    Write-Host ""
    Write-Host "INSTALL FAILED: $($_.Exception.Message)" -ForegroundColor Red
    if ($script:InstallStarted -and $script:BackupPath -and (Test-Path -LiteralPath $script:BackupPath)) {
        Write-Host "Your previous files are backed up at: $($script:BackupPath)" -ForegroundColor Yellow
        Write-Host "Run INSTALL-OUTLAW-MENU.bat again to retry. To restore manually, copy that backup's ue4ss folder and dwmapi.dll back into:" -ForegroundColor Yellow
        Write-Host "  $win64" -ForegroundColor Yellow
    } elseif ($script:InstallStarted) {
        Write-Host "The install did not complete. Run INSTALL-OUTLAW-MENU.bat again." -ForegroundColor Yellow
    } else {
        Write-Host "No game files were changed." -ForegroundColor Yellow
    }
    Write-Host "Installer log: $($script:LogFile)"
    Write-Log ("FAILED: " + $_.Exception.Message + " | backup=" + $script:BackupPath + " | " + $_.ScriptStackTrace) 'ERROR'
    if (-not $NoPause) { try { Read-Host "Press Enter to close this window" | Out-Null } catch { } }
    exit 1
}
