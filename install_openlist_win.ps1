# OpenList Windows 一键安装与管理脚本
# 用法（PowerShell）：
#   irm https://raw.githubusercontent.com/xiyingruyi/openlist/main/install_openlist_win.ps1 | iex

if ($PSVersionTable.PSVersion.Major -lt 5) {
    Write-Host "需要 PowerShell 5.1 或更高版本。" -ForegroundColor Red
    exit 1
}

$ErrorActionPreference = 'Stop'

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch {}

try {
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $OutputEncoding = New-Object System.Text.UTF8Encoding($false)
} catch {}

$ManagerDir = if ($env:OPENLIST_MANAGER_DIR) { $env:OPENLIST_MANAGER_DIR } else { Join-Path $env:USERPROFILE '.openlist-manager' }
$BinDir = Join-Path $ManagerDir 'bin'
$ManagerPath = Join-Path $ManagerDir 'openlist-menu.ps1'
$CmdEntryPath = Join-Path $BinDir 'openlist.cmd'

New-Item -ItemType Directory -Path $ManagerDir -Force | Out-Null
New-Item -ItemType Directory -Path $BinDir -Force | Out-Null

$LegacyTokenPath = Join-Path $ManagerDir 'api-token'
if (Test-Path -LiteralPath $LegacyTokenPath) {
    Remove-Item -LiteralPath $LegacyTokenPath -Force -ErrorAction SilentlyContinue
}

$MenuScriptContent = @'
#Requires -Version 5.1

$ErrorActionPreference = 'Continue'

# 本地管理脚本版本（上传 GitHub 后，选「更新脚本」才会同步到别人机器）
$ScriptVersion = "2026.12.28.3"

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch {}

try {
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $OutputEncoding = New-Object System.Text.UTF8Encoding($false)
} catch {}

$AppName = "OpenList"
$ManagerDir = if ($env:OPENLIST_MANAGER_DIR) { $env:OPENLIST_MANAGER_DIR } else { Join-Path $env:USERPROFILE '.openlist-manager' }
$BinDir = Join-Path $ManagerDir 'bin'
$ManagerPath = Join-Path $ManagerDir 'openlist-menu.ps1'
$CmdEntryPath = Join-Path $BinDir 'openlist.cmd'
$AppDir = Join-Path $ManagerDir 'app'
$TmpDir = Join-Path $ManagerDir 'tmp'
$AppBin = Join-Path $AppDir 'openlist.exe'
$VersionFile = Join-Path $AppDir 'version.txt'
$ArchivePath = Join-Path $TmpDir 'openlist.zip'
$ExtractDir = Join-Path $TmpDir 'extract'
$Md5ListPath = Join-Path $TmpDir 'md5.txt'

$LocalOpenListRoot = Join-Path $env:LOCALAPPDATA 'OpenList'
$DataDir = if ($env:OPENLIST_DATA_DIR) { $env:OPENLIST_DATA_DIR } else { Join-Path $LocalOpenListRoot 'data' }
$RunDir = if ($env:OPENLIST_RUN_DIR) { $env:OPENLIST_RUN_DIR } else { Join-Path $LocalOpenListRoot 'run' }
$LogDir = if ($env:OPENLIST_LOG_DIR) { $env:OPENLIST_LOG_DIR } else { Join-Path $LocalOpenListRoot 'logs' }
$LogPath = Join-Path $LogDir 'openlist.log'
$RuntimeLogDir = Join-Path $DataDir 'log'
$RuntimeLogPath = Join-Path $RuntimeLogDir 'log.log'
$PidPath = Join-Path $RunDir 'openlist.pid'

$AutostartFlag = if ($env:OPENLIST_AUTOSTART_FLAG) { $env:OPENLIST_AUTOSTART_FLAG } else { Join-Path $ManagerDir 'autostart.on' }
$TaskName = if ($env:OPENLIST_TASK_NAME) { $env:OPENLIST_TASK_NAME } else { 'OpenListServer' }
$RunRegPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$RunRegName = $TaskName

$InstallerUrl = 'https://raw.githubusercontent.com/xiyingruyi/openlist/main/install_openlist_win.ps1'
$GitHubRepo = 'OpenListTeam/OpenList'
$GitHubApi = "https://api.github.com/repos/$GitHubRepo"
$GitHubReleases = "https://github.com/$GitHubRepo/releases"
$MinArchiveBytes = 1048576
# 日志超过该大小则轮转（50MB）
$LogMaxBytes = 52428800
$UserAgent = "OpenList-Windows-Manager/$ScriptVersion"

function Write-Msg {
    param(
        [Parameter(Mandatory = $true)][string]$Color,
        [Parameter(Mandatory = $true)][string]$Message
    )
    Write-Host $Message -ForegroundColor $Color
}

function Test-IsInteractive {
    try {
        return (-not [Console]::IsInputRedirected) -and (-not [Console]::IsOutputRedirected) -and ($Host.Name -ne 'ServerRemoteHost')
    } catch {
        return $true
    }
}

function Pause-Return {
    Write-Host ""
    if (Test-IsInteractive) {
        Write-Host -NoNewline "按任意键返回主菜单..."
        try {
            $null = [Console]::ReadKey($true)
            Write-Host ""
            return
        } catch {}
    }
    try {
        $null = Read-Host "按回车键返回主菜单"
    } catch {}
}

function Read-UserInput {
    param([Parameter(Mandatory = $true)][string]$Prompt)
    Write-Host -NoNewline $Prompt
    try {
        $line = [Console]::ReadLine()
        if ($null -eq $line) { return $null }
        return $line
    } catch {
        return (Read-Host)
    }
}

function Read-SecretInput {
    param([Parameter(Mandatory = $true)][string]$Prompt)
    if (Test-IsInteractive) {
        try {
            Write-Host -NoNewline $Prompt
            $sec = Read-Host -AsSecureString
            if ($null -eq $sec) { return "" }
            $bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
            try {
                return [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
            } finally {
                [System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
            }
        } catch {}
    }
    return (Read-UserInput -Prompt $Prompt)
}

function Ensure-Dirs {
    foreach ($dir in @($ManagerDir, $BinDir, $AppDir, $TmpDir, $DataDir, $RunDir, $LogDir)) {
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }
    }
}

function Write-Utf8NoBom {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Content
    )
    $enc = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Content, $enc)
}

function Get-PowerShellExePath {
    $pwsh = Get-Command 'pwsh.exe' -ErrorAction SilentlyContinue
    if ($pwsh -and $pwsh.Source) {
        return $pwsh.Source
    }
    $winPs = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (Test-Path -LiteralPath $winPs) {
        return $winPs
    }
    return 'powershell.exe'
}

function Get-WindowsPowerShellExePath {
    $winPs = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (Test-Path -LiteralPath $winPs) {
        return $winPs
    }
    return (Get-PowerShellExePath)
}

function Get-DetectedArch {
    $arch = $null
    try {
        $arch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
    } catch {}

    if (-not $arch) {
        if ($env:PROCESSOR_ARCHITEW6432) {
            $arch = $env:PROCESSOR_ARCHITEW6432
        } else {
            $arch = $env:PROCESSOR_ARCHITECTURE
        }
    }

    switch -Regex ($arch) {
        '^(X64|AMD64)$' { return 'amd64' }
        '^ARM64$'       { return 'arm64' }
        '^(X86|386)$'   { return '386' }
        default {
            Write-Msg 'Red' "暂不支持当前架构：$arch"
            return $null
        }
    }
}

function Get-AssetName {
    $arch = Get-DetectedArch
    if (-not $arch) { return $null }

    $osVer = [Environment]::OSVersion.Version
    if ($osVer.Major -eq 6 -and $osVer.Minor -le 1) {
        if ($arch -eq 'amd64' -or $arch -eq '386') {
            return "openlist-windows7-$arch.zip"
        }
    }
    return "openlist-windows-$arch.zip"
}

function Get-DownloadUrl {
    param([string]$Tag = "")
    $name = Get-AssetName
    if (-not $name) { return $null }
    if ($Tag) {
        return "$GitHubReleases/download/$Tag/$name"
    }
    return "$GitHubReleases/latest/download/$name"
}

function Read-ConfigJson {
    $cfgPath = Join-Path $DataDir 'config.json'
    if (-not (Test-Path -LiteralPath $cfgPath)) { return $null }
    try {
        $raw = [System.IO.File]::ReadAllText($cfgPath, [System.Text.Encoding]::UTF8)
        return ($raw | ConvertFrom-Json)
    } catch {
        return $null
    }
}

function Get-HttpPort {
    $cfg = Read-ConfigJson
    if ($cfg) {
        $port = $null
        if ($cfg.scheme -and $null -ne $cfg.scheme.http_port) {
            $port = $cfg.scheme.http_port
        } elseif ($null -ne $cfg.http_port) {
            $port = $cfg.http_port
        }
        $portInt = 0
        if ($null -ne $port -and [int]::TryParse("$port", [ref]$portInt) -and $portInt -gt 0) {
            return $portInt
        }
    }
    return 5244
}

function Get-ConsoleUrl {
    $cfg = Read-ConfigJson
    if ($cfg) {
        $httpPort = 5244
        $httpsPort = -1
        $forceHttps = $false

        $rawHttp = if ($cfg.scheme -and $null -ne $cfg.scheme.http_port) { $cfg.scheme.http_port } else { $cfg.http_port }
        $tmp = 0
        if ($null -ne $rawHttp -and [int]::TryParse("$rawHttp", [ref]$tmp)) {
            $httpPort = $tmp
        }
        if ($cfg.scheme -and $null -ne $cfg.scheme.https_port) {
            if ([int]::TryParse("$($cfg.scheme.https_port)", [ref]$tmp)) {
                $httpsPort = $tmp
            }
        }
        if ($cfg.scheme -and $null -ne $cfg.scheme.force_https) {
            $forceHttps = [bool]$cfg.scheme.force_https
        }

        if ($httpsPort -gt 0 -and ($forceHttps -or $httpPort -le 0)) {
            return "https://127.0.0.1:$httpsPort"
        }
        if ($httpPort -gt 0) {
            return "http://127.0.0.1:$httpPort"
        }
    }
    return "http://127.0.0.1:$(Get-HttpPort)"
}

function Normalize-Version {
    param([string]$Raw)
    if (-not $Raw) { return "" }
    $clean = $Raw -replace "`r", ""
    if ($clean -match '([0-9]+(?:\.[0-9]+){1,3})') {
        return $Matches[1]
    }
    return ""
}

function Convert-VersionToSortKey {
    param([string]$Version)
    $parts = @($Version -split '\.')
    $a = if ($parts.Count -ge 1 -and $parts[0] -match '^\d+$') { [int]$parts[0] } else { 0 }
    $b = if ($parts.Count -ge 2 -and $parts[1] -match '^\d+$') { [int]$parts[1] } else { 0 }
    $c = if ($parts.Count -ge 3 -and $parts[2] -match '^\d+$') { [int]$parts[2] } else { 0 }
    $d = if ($parts.Count -ge 4 -and $parts[3] -match '^\d+$') { [int]$parts[3] } else { 0 }
    return ('{0:D5}{1:D5}{2:D5}{3:D5}' -f $a, $b, $c, $d)
}

function Test-VersionNewer {
    param(
        [Parameter(Mandatory = $true)][string]$Newer,
        [Parameter(Mandatory = $true)][string]$Older
    )
    return (Convert-VersionToSortKey $Newer) -gt (Convert-VersionToSortKey $Older)
}

function Read-BinaryVersion {
    if (-not (Test-Path -LiteralPath $AppBin)) { return "" }
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $AppBin
        $psi.Arguments = 'version'
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
        $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
        $proc = [System.Diagnostics.Process]::Start($psi)
        $stdout = $proc.StandardOutput.ReadToEnd()
        $null = $proc.StandardError.ReadToEnd()
        $null = $proc.WaitForExit(5000)
        $lines = $stdout -split "`r?`n"
        $matchLine = $lines | Where-Object { $_ -match '^\s*Version:' } | Select-Object -First 1
        if (-not $matchLine) {
            $matchLine = $lines | Where-Object { $_ -imatch 'Version:' -and $_ -inotmatch 'Go Version' } | Select-Object -First 1
        }
        return (Normalize-Version $matchLine)
    } catch {
        return ""
    }
}

function Write-VersionFile {
    param([string]$Version)
    if ($Version) {
        Write-Utf8NoBom -Path $VersionFile -Content "$Version`n"
    }
}

function Get-LocalVersion {
    $binVer = Read-BinaryVersion
    if ($binVer) {
        if (Test-Path -LiteralPath $VersionFile) {
            $fileVer = Normalize-Version (Get-Content -LiteralPath $VersionFile -Raw -ErrorAction SilentlyContinue)
            if ($fileVer -ne $binVer) {
                Write-VersionFile $binVer
            }
        } else {
            Write-VersionFile $binVer
        }
        return $binVer
    }

    if (Test-Path -LiteralPath $VersionFile) {
        $fileVer = Normalize-Version (Get-Content -LiteralPath $VersionFile -Raw -ErrorAction SilentlyContinue)
        if ($fileVer) { return $fileVer }
    }

    return ""
}

function Get-CachedLocalVersion {
    if (Test-Path -LiteralPath $VersionFile) {
        $fileVer = Normalize-Version (Get-Content -LiteralPath $VersionFile -Raw -ErrorAction SilentlyContinue)
        if ($fileVer) { return $fileVer }
    }
    return (Get-LocalVersion)
}

function Get-LatestTag {
    $headers = @{
        'User-Agent' = $UserAgent
        'Accept'     = 'application/vnd.github+json'
    }

    try {
        $resp = Invoke-RestMethod -Uri "$GitHubApi/releases/latest" -Headers $headers -TimeoutSec 20 -UseBasicParsing -ErrorAction Stop
        if ($resp -and $resp.tag_name) {
            return "$($resp.tag_name)".Trim()
        }
    } catch {}

    # API 限流或失败时通过 releases/latest 重定向提取 tag
    try {
        $req = [System.Net.HttpWebRequest]::Create("$GitHubReleases/latest")
        $req.UserAgent = $UserAgent
        $req.Timeout = 20000
        $req.AllowAutoRedirect = $true
        $webResp = $req.GetResponse()
        try {
            $finalUrl = $webResp.ResponseUri.AbsoluteUri
            if ($finalUrl -match 'tag/([^/\s]+)') {
                return $Matches[1].Trim()
            }
        } finally {
            $webResp.Close()
        }
    } catch {}

    return ""
}

function Assert-Installed {
    if (-not (Test-Path -LiteralPath $AppBin)) {
        Write-Msg 'Red' "未检测到 OpenList，请先安装。"
        return $false
    }
    return $true
}

function Get-ProcessMeta {
    param([int]$ProcessId)
    try {
        return (Get-CimInstance -ClassName Win32_Process -Filter "ProcessId = $ProcessId" -ErrorAction Stop)
    } catch {
        try {
            return (Get-WmiObject -Class Win32_Process -Filter "ProcessId = $ProcessId" -ErrorAction Stop)
        } catch {
            return $null
        }
    }
}

function Test-PidLooksLikeOpenList {
    param([int]$ProcessId)
    if ($ProcessId -le 0) { return $false }

    $proc = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue
    if (-not $proc) { return $false }

    $meta = Get-ProcessMeta -ProcessId $ProcessId
    if ($meta) {
        $exePath = "$($meta.ExecutablePath)"
        $cmdLine = "$($meta.CommandLine)"
        if ($cmdLine) {
            if (($cmdLine -imatch '\sserver(\s|$)') -and (
                ($exePath -and $exePath.Equals($AppBin, [System.StringComparison]::OrdinalIgnoreCase)) -or
                ($cmdLine -imatch 'openlist')
            )) {
                return $true
            }
            return $false
        }
        if ($exePath -and $exePath.Equals($AppBin, [System.StringComparison]::OrdinalIgnoreCase)) {
            return $true
        }
    }

    if ($proc.ProcessName -ieq 'openlist') {
        return $true
    }
    return $false
}

function Find-PidByListenPort {
    $httpPort = Get-HttpPort

    # 优先使用 Get-NetTCPConnection
    try {
        $conns = Get-NetTCPConnection -LocalPort $httpPort -State Listen -ErrorAction Stop
        foreach ($c in $conns) {
            $candidate = [int]$c.OwningProcess
            if (Test-PidLooksLikeOpenList -ProcessId $candidate) {
                return $candidate
            }
        }
    } catch {}

    # 兜底解析 netstat -ano -p TCP
    try {
        $lines = & netstat.exe -ano -p TCP 2>$null
        foreach ($line in $lines) {
            if ($line -match "^\s*TCP\s+\S+:$httpPort\s+\S+\s+LISTENING\s+(\d+)\s*$") {
                $candidate = [int]$Matches[1]
                if (Test-PidLooksLikeOpenList -ProcessId $candidate) {
                    return $candidate
                }
            }
        }
    } catch {}

    return $null
}

function Find-OpenListServerPids {
    $pids = New-Object System.Collections.Generic.List[int]
    $list = $null
    try {
        $list = Get-CimInstance -ClassName Win32_Process -Filter "Name = 'openlist.exe'" -ErrorAction Stop
    } catch {
        try {
            $list = Get-WmiObject -Class Win32_Process -Filter "Name = 'openlist.exe'" -ErrorAction Stop
        } catch {}
    }

    if ($list) {
        $listenPid = Find-PidByListenPort
        foreach ($item in $list) {
            $exePath = "$($item.ExecutablePath)"
            $cmdLine = "$($item.CommandLine)"
            $pidVal = [int]$item.ProcessId
            $isTarget = $false
            if ($exePath -and $exePath.Equals($AppBin, [System.StringComparison]::OrdinalIgnoreCase)) {
                $isTarget = $true
            } elseif ($cmdLine -and ($cmdLine -imatch '\sserver(\s|$)')) {
                $isTarget = $true
            } elseif ((-not $exePath) -and (-not $cmdLine) -and $listenPid -and ($pidVal -eq $listenPid)) {
                # 跨权限层级查询时 WMI 的 ExecutablePath/CommandLine 可能为空，结合监听端口兜底
                $isTarget = $true
            }
            if ($isTarget) {
                if ($pidVal -gt 0 -and -not $pids.Contains($pidVal)) {
                    $pids.Add($pidVal)
                }
            }
        }
    }
    return @($pids)
}

function Get-RunningPid {
    if (Test-Path -LiteralPath $PidPath) {
        $rawPid = (Get-Content -LiteralPath $PidPath -Raw -ErrorAction SilentlyContinue)
        $pidInt = 0
        if ($rawPid -and [int]::TryParse($rawPid.Trim(), [ref]$pidInt)) {
            if (Test-PidLooksLikeOpenList -ProcessId $pidInt) {
                return $pidInt
            }
        }
    }

    $portPid = Find-PidByListenPort
    if ($portPid) {
        try { Write-Utf8NoBom -Path $PidPath -Content "$portPid`n" } catch {}
        return $portPid
    }

    $serverPids = Find-OpenListServerPids
    if ($serverPids.Count -gt 0) {
        $firstPid = $serverPids[0]
        try { Write-Utf8NoBom -Path $PidPath -Content "$firstPid`n" } catch {}
        return $firstPid
    }

    return $null
}

function Test-IsRunning {
    return ($null -ne (Get-RunningPid))
}

function Clear-StalePid {
    if (-not (Test-IsRunning)) {
        if (Test-Path -LiteralPath $PidPath) {
            Remove-Item -LiteralPath $PidPath -Force -ErrorAction SilentlyContinue
        }
    }
}

function Test-TaskSchedulerAutostart {
    try {
        $task = Get-ScheduledTask -TaskName $TaskName -ErrorAction Stop
        return ($null -ne $task)
    } catch {
        try {
            $null = & schtasks.exe /Query /TN $TaskName 2>$null
            return ($LASTEXITCODE -eq 0)
        } catch {
            return $false
        }
    }
}

function Test-RegistryAutostart {
    try {
        $props = Get-ItemProperty -Path $RunRegPath -Name $RunRegName -ErrorAction Stop
        return ($null -ne $props.$RunRegName -and "$($props.$RunRegName)".Length -gt 0)
    } catch {
        return $false
    }
}

function Get-AutostartMode {
    if (Test-TaskSchedulerAutostart) { return 'task' }
    if (Test-RegistryAutostart) { return 'registry' }
    return 'none'
}

function Test-AutostartConfigured {
    return ((Get-AutostartMode) -ne 'none') -or (Test-Path -LiteralPath $AutostartFlag)
}

function Invoke-LogRotationIfNeeded {
    if (-not (Test-Path -LiteralPath $LogPath)) { return }
    try {
        $info = Get-Item -LiteralPath $LogPath -ErrorAction Stop
        if ($info.Length -gt $LogMaxBytes) {
            Write-Msg 'Yellow' "日志约 $($info.Length) 字节，超过阈值，正在轮转..."
            $bak = "$LogPath.1"
            if (Test-Path -LiteralPath $bak) {
                Remove-Item -LiteralPath $bak -Force -ErrorAction SilentlyContinue
            }
            Move-Item -LiteralPath $LogPath -Destination $bak -Force -ErrorAction SilentlyContinue
            Write-Utf8NoBom -Path $LogPath -Content ""
        }
    } catch {}
}

function Show-InitialPassword {
    param([int]$StartLine = 0)
    $initialPassword = ""
    $serverStarted = $false

    for ($i = 1; $i -le 6; $i++) {
        if (Test-Path -LiteralPath $LogPath) {
            try {
                $lines = @(Get-Content -LiteralPath $LogPath -Encoding UTF8 -ErrorAction SilentlyContinue)
                if ($StartLine -gt 0 -and $lines.Count -gt $StartLine) {
                    $lines = $lines[$StartLine..($lines.Count - 1)]
                } elseif ($StartLine -gt 0) {
                    $lines = @()
                }
                foreach ($line in $lines) {
                    if ($line -match 'initial password is:\s*(.+)$') {
                        $initialPassword = $Matches[1].Trim()
                    }
                    if ($line -match 'start HTTP server') {
                        $serverStarted = $true
                    }
                }
            } catch {}
        }
        if ($initialPassword -or ($serverStarted -and $i -ge 2)) { break }
        Start-Sleep -Seconds 1
    }

    if (-not $initialPassword -and $StartLine -eq 0 -and (Test-Path -LiteralPath "$LogPath.1")) {
        try {
            $lines = @(Get-Content -LiteralPath "$LogPath.1" -Encoding UTF8 -ErrorAction SilentlyContinue)
            foreach ($line in $lines) {
                if ($line -match 'initial password is:\s*(.+)$') {
                    $initialPassword = $Matches[1].Trim()
                }
            }
        } catch {}
    }

    if ($initialPassword) {
        Write-Msg 'Green' "首次启动已生成默认管理员信息："
        Write-Host -NoNewline "用户名："
        Write-Host "admin" -ForegroundColor Green
        Write-Host -NoNewline "初始密码："
        Write-Host $initialPassword -ForegroundColor Green
    } else {
        Write-Msg 'Cyan' "说明：新版 OpenList 首次启动默认不生成随机初始密码（改为网页初始化向导）。"
        Write-Msg 'Cyan' "你可以在下方直接为默认管理员 admin 设置密码（设置后直接登录，不再弹初始化向导），"
        Write-Msg 'Cyan' "也可以选择 N 跳过，稍后打开网页控制台时自行设置管理员用户名和密码。"
    }
}

function Invoke-OpenListAdminSet {
    param([Parameter(Mandatory = $true)][string]$Password)

    # 通过 ProcessStartInfo 精确传参，并注入 OPENLIST_ADMIN_PASSWORD（兼容 OpenList v4.2+ 首次未创建 admin 时自动初始化）
    $escapedData = ($DataDir.TrimEnd('\')) -replace '(\\*)"', '$1$1\"'
    $escapedData = $escapedData -replace '(\\+)$', '$1$1'
    $escapedPass = $Password -replace '(\\*)"', '$1$1\"'
    $escapedPass = $escapedPass -replace '(\\+)$', '$1$1'

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $AppBin
    $psi.Arguments = "--data `"$escapedData`" --log-std admin set -- `"$escapedPass`""
    $psi.WorkingDirectory = $AppDir
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $psi.EnvironmentVariables['OPENLIST_ADMIN_PASSWORD'] = $Password

    $proc = [System.Diagnostics.Process]::Start($psi)
    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()
    $combined = "$stdout`n$stderr"

    if ($proc.ExitCode -ne 0 -or ($combined -match 'failed (get|update) admin user') -or ($combined -notmatch 'admin user has been updated:')) {
        if ($stdout) { Write-Host $stdout.TrimEnd() }
        if ($stderr) { Write-Host $stderr.TrimEnd() }
        return $false
    }
    return $true
}

function Invoke-OpenListAdminRandom {
    $escapedData = ($DataDir.TrimEnd('\')) -replace '(\\*)"', '$1$1\"'
    $escapedData = $escapedData -replace '(\\+)$', '$1$1'
    # 若尚未初始化 admin，先通过 OPENLIST_ADMIN_PASSWORD 触发 initAdmin，再由 admin random 覆盖为随机密码
    $seed = [Guid]::NewGuid().ToString('N').Substring(0, 12)

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $AppBin
    $psi.Arguments = "--data `"$escapedData`" --log-std admin random"
    $psi.WorkingDirectory = $AppDir
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
    $psi.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $psi.EnvironmentVariables['OPENLIST_ADMIN_PASSWORD'] = $seed

    $proc = [System.Diagnostics.Process]::Start($psi)
    $stdout = $proc.StandardOutput.ReadToEnd()
    $stderr = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()
    $combined = "$stdout`n$stderr"

    if ($proc.ExitCode -ne 0 -or ($combined -match 'failed (get|update) admin user') -or ($combined -notmatch 'admin user has been updated:')) {
        if ($stdout) { Write-Host $stdout.TrimEnd() }
        if ($stderr) { Write-Host $stderr.TrimEnd() }
        return $false
    }

    $userLine = ($combined -split "`r?`n" | Where-Object { $_ -match '^username:\s*' } | Select-Object -Last 1)
    $passLine = ($combined -split "`r?`n" | Where-Object { $_ -match '^password:\s*' } | Select-Object -Last 1)
    Write-Msg 'Green' "已为管理员生成新随机密码："
    if ($userLine) { Write-Host $userLine -ForegroundColor Green }
    if ($passLine) { Write-Host $passLine -ForegroundColor Green }
    return $true
}

function Offer-SetPasswordNow {
    if (-not (Test-IsInteractive)) {
        Write-Msg 'Cyan' "非交互环境，已跳过设置密码。可稍后在菜单使用「密码管理」。"
        return
    }

    Write-Host ""
    $choice = Read-UserInput "是否现在就设置一个你自己的管理员密码？(Y/N，默认为Y): "
    if ($null -ne $choice -and $choice.Trim() -match '^[nN]$') {
        return
    }

    $newPass = Read-SecretInput "请输入新的管理员密码（输入时不显示字符）: "
    if (-not $newPass) {
        Write-Msg 'Red' "密码不能为空，已跳过设置。"
        return
    }

    $wasRunning = Test-IsRunning
    if ($wasRunning) {
        # 先停止服务再写 SQLite，避免 Windows 下并发写锁及内存缓存不一致
        Stop-OpenList -Quiet
    }

    $ok = Invoke-OpenListAdminSet -Password $newPass
    if ($wasRunning) {
        Write-Msg 'Cyan' "正在重新启动 OpenList，使配置立即生效..."
        if (-not (Start-OpenList -Quiet -NonInteractive)) {
            Write-Msg 'Yellow' "自动重启失败，请在菜单手动选择「启动 OpenList」。"
        }
    }

    if (-not $ok) {
        Write-Msg 'Red' "设置密码失败，请稍后在菜单使用「密码管理」或在网页控制台完成初始化。"
        return
    }

    Write-Msg 'Green' "管理员（admin）密码已设置成功，打开网页控制台后可直接用 admin 登录。"
}

function Download-FileWithFallback {
    param(
        [Parameter(Mandatory = $true)][string]$Url,
        [Parameter(Mandatory = $true)][string]$Dest,
        [switch]$NoCache
    )

    $curlCmd = Get-Command 'curl.exe' -ErrorAction SilentlyContinue
    if ($curlCmd -and $curlCmd.Source) {
        $curlArgs = New-Object System.Collections.Generic.List[string]
        $curlArgs.Add('-fL')
        $curlArgs.Add('--connect-timeout')
        $curlArgs.Add('20')
        $curlArgs.Add('--retry')
        $curlArgs.Add('2')
        $curlArgs.Add('--retry-delay')
        $curlArgs.Add('2')
        $curlArgs.Add('-A')
        $curlArgs.Add($UserAgent)
        # 自动复用 Windows 系统代理（如 Clash/v2rayN 系统代理模式）
        try {
            if (-not $env:HTTPS_PROXY -and -not $env:https_proxy -and -not $env:HTTP_PROXY -and -not $env:http_proxy -and -not $env:ALL_PROXY -and -not $env:all_proxy) {
                $sysProxy = [System.Net.WebRequest]::GetSystemWebProxy()
                $uriObj = [Uri]$Url
                if ($sysProxy -and (-not $sysProxy.IsBypassed($uriObj))) {
                    $proxyUri = $sysProxy.GetProxy($uriObj)
                    if ($proxyUri -and $proxyUri.AbsoluteUri -ne $uriObj.AbsoluteUri) {
                        $curlArgs.Add('--proxy')
                        $curlArgs.Add($proxyUri.AbsoluteUri)
                    }
                }
            }
        } catch {}
        if ($NoCache) {
            $curlArgs.Add('-H')
            $curlArgs.Add('Cache-Control: no-cache')
        }
        if (Test-IsInteractive) {
            $curlArgs.Add('--progress-bar')
        } else {
            $curlArgs.Add('-sS')
        }
        $curlArgs.Add($Url)
        $curlArgs.Add('-o')
        $curlArgs.Add($Dest)

        & $curlCmd.Source @curlArgs
        if ($LASTEXITCODE -eq 0 -and (Test-Path -LiteralPath $Dest)) {
            return $true
        }
        if (Test-Path -LiteralPath $Dest) {
            Remove-Item -LiteralPath $Dest -Force -ErrorAction SilentlyContinue
        }
    }

    # 回退到 .NET WebClient / Invoke-WebRequest（禁用进度条以避免 PS 5.1 降速）
    $prevProgress = $ProgressPreference
    try {
        $ProgressPreference = 'SilentlyContinue'
        $headers = @{ 'User-Agent' = $UserAgent }
        if ($NoCache) {
            $headers['Cache-Control'] = 'no-cache'
        }
        Invoke-WebRequest -Uri $Url -Headers $headers -OutFile $Dest -TimeoutSec 120 -UseBasicParsing -ErrorAction Stop
        return (Test-Path -LiteralPath $Dest)
    } catch {
        return $false
    } finally {
        $ProgressPreference = $prevProgress
    }
}

function Test-ArchiveMd5 {
    param(
        [Parameter(Mandatory = $true)][string]$Archive,
        [string]$Tag = ""
    )
    $name = Get-AssetName
    if (-not $name) { return $true }

    $md5Url = if ($Tag) { "$GitHubReleases/download/$Tag/md5.txt" } else { "$GitHubReleases/latest/download/md5.txt" }
    Write-Msg 'Cyan' "正在校验安装包 MD5..."

    if (Test-Path -LiteralPath $Md5ListPath) {
        Remove-Item -LiteralPath $Md5ListPath -Force -ErrorAction SilentlyContinue
    }
    if (-not (Download-FileWithFallback -Url $md5Url -Dest $Md5ListPath)) {
        Write-Msg 'Yellow' "未能下载官方 MD5 清单，已跳过校验（仍保留体积检查）。"
        return $true
    }

    $expected = ""
    try {
        $lines = Get-Content -LiteralPath $Md5ListPath -Encoding UTF8 -ErrorAction SilentlyContinue
        foreach ($line in $lines) {
            if ($line -match '^\s*([0-9a-fA-F]{32})\s+\*?(?:\./)?(.+?)\s*$') {
                $hashVal = $Matches[1].ToLowerInvariant()
                $fileName = ($Matches[2] -replace '^\./', '').Trim()
                if ($fileName -eq $name) {
                    $expected = $hashVal
                    break
                }
            }
        }
    } catch {}

    if (-not $expected) {
        Write-Msg 'Yellow' "MD5 清单中未找到 $name，已跳过校验。"
        return $true
    }

    $actual = ""
    try {
        $actual = (Get-FileHash -LiteralPath $Archive -Algorithm MD5 -ErrorAction Stop).Hash.ToLowerInvariant()
    } catch {
        Write-Msg 'Yellow' "无法计算本地 MD5，已跳过校验。"
        return $true
    }

    if ($actual -ne $expected) {
        Write-Msg 'Red' "MD5 校验失败。"
        Write-Msg 'Red' "期望：$expected"
        Write-Msg 'Red' "实际：$actual"
        return $false
    }

    Write-Msg 'Green' "MD5 校验通过。"
    return $true
}

function Expand-ZipFast {
    param(
        [Parameter(Mandatory = $true)][string]$ZipPath,
        [Parameter(Mandatory = $true)][string]$Destination
    )
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction Stop
        [System.IO.Compression.ZipFile]::ExtractToDirectory($ZipPath, $Destination)
        return $true
    } catch {
        try {
            Expand-Archive -LiteralPath $ZipPath -DestinationPath $Destination -Force -ErrorAction Stop
            return $true
        } catch {
            return $false
        }
    }
}

function Download-AndInstall {
    param(
        [string]$LatestVersion = "",
        [string]$LatestTag = ""
    )

    Ensure-Dirs

    if (-not $LatestTag -and -not $LatestVersion) {
        $LatestTag = Get-LatestTag
        $LatestVersion = Normalize-Version $LatestTag
    } elseif (-not $LatestVersion -and $LatestTag) {
        $LatestVersion = Normalize-Version $LatestTag
    }

    $url = Get-DownloadUrl -Tag $LatestTag
    if (-not $url) { return $false }

    if (-not $LatestVersion) {
        Write-Msg 'Red' "未能获取 OpenList 官方最新版本信息，请稍后再试。"
        return $false
    }

    $wasRunning = Test-IsRunning

    Write-Msg 'Cyan' "正在从 OpenList 官方发布页下载 $LatestVersion ..."
    if (Test-Path -LiteralPath $ExtractDir) {
        Remove-Item -LiteralPath $ExtractDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    New-Item -ItemType Directory -Path $ExtractDir -Force | Out-Null
    if (Test-Path -LiteralPath $ArchivePath) {
        Remove-Item -LiteralPath $ArchivePath -Force -ErrorAction SilentlyContinue
    }

    if (-not (Download-FileWithFallback -Url $url -Dest $ArchivePath)) {
        Write-Msg 'Red' "下载失败，请检查网络后重试。"
        Remove-Item -LiteralPath $ArchivePath -Force -ErrorAction SilentlyContinue
        return $false
    }

    if (-not (Test-Path -LiteralPath $ArchivePath)) {
        Write-Msg 'Red' "下载失败：未找到安装包文件。"
        return $false
    }

    $archiveSize = (Get-Item -LiteralPath $ArchivePath).Length
    if ($archiveSize -lt $MinArchiveBytes) {
        Write-Msg 'Red' "下载文件异常（大小 $archiveSize 字节），已中止安装。"
        Remove-Item -LiteralPath $ArchivePath -Force -ErrorAction SilentlyContinue
        return $false
    }

    if (-not (Test-ArchiveMd5 -Archive $ArchivePath -Tag $LatestTag)) {
        Remove-Item -LiteralPath $ArchivePath -Force -ErrorAction SilentlyContinue
        return $false
    }

    Write-Msg 'Cyan' "正在解压安装包（$archiveSize 字节）..."
    if (-not (Expand-ZipFast -ZipPath $ArchivePath -Destination $ExtractDir)) {
        Write-Msg 'Red' "解压失败，安装包可能损坏。"
        Remove-Item -LiteralPath $ExtractDir -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $ArchivePath -Force -ErrorAction SilentlyContinue
        return $false
    }

    $foundBin = Get-ChildItem -LiteralPath $ExtractDir -Recurse -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ieq 'openlist.exe' } |
        Select-Object -First 1

    if (-not $foundBin) {
        Write-Msg 'Red' "解压后未找到 openlist.exe 可执行文件。"
        Remove-Item -LiteralPath $ExtractDir -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $ArchivePath -Force -ErrorAction SilentlyContinue
        return $false
    }

    Stop-OpenList -Quiet

    # 等待 Windows 释放旧可执行文件句柄
    Start-Sleep -Milliseconds 400

    $stagedBin = "$AppBin.new"
    $backupBin = "$AppBin.bak"
    Remove-Item -LiteralPath $stagedBin -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $backupBin -Force -ErrorAction SilentlyContinue

    try {
        Copy-Item -LiteralPath $foundBin.FullName -Destination $stagedBin -Force -ErrorAction Stop
        try { Unblock-File -LiteralPath $stagedBin -ErrorAction SilentlyContinue } catch {}

        if (Test-Path -LiteralPath $AppBin) {
            Move-Item -LiteralPath $AppBin -Destination $backupBin -Force -ErrorAction Stop
        }
        Move-Item -LiteralPath $stagedBin -Destination $AppBin -Force -ErrorAction Stop
        try { Unblock-File -LiteralPath $AppBin -ErrorAction SilentlyContinue } catch {}
        Remove-Item -LiteralPath $backupBin -Force -ErrorAction SilentlyContinue
    } catch {
        Write-Msg 'Red' "替换可执行文件失败：$($_.Exception.Message)"
        Remove-Item -LiteralPath $stagedBin -Force -ErrorAction SilentlyContinue
        if (-not (Test-Path -LiteralPath $AppBin) -and (Test-Path -LiteralPath $backupBin)) {
            Move-Item -LiteralPath $backupBin -Destination $AppBin -Force -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath $ExtractDir -Recurse -Force -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $ArchivePath -Force -ErrorAction SilentlyContinue
        if ($wasRunning -and (Test-Path -LiteralPath $AppBin)) {
            Write-Msg 'Yellow' "正在恢复原 OpenList 服务..."
            Start-OpenList -Quiet | Out-Null
        }
        return $false
    }

    Write-VersionFile $LatestVersion
    Remove-Item -LiteralPath $ExtractDir -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $ArchivePath -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $Md5ListPath -Force -ErrorAction SilentlyContinue

    $actual = Read-BinaryVersion
    if ($actual) {
        Write-VersionFile $actual
        Write-Msg 'Green' "OpenList 安装/更新完成。当前版本：$actual"
    } else {
        Write-Msg 'Green' "OpenList 安装/更新完成。当前版本：$LatestVersion"
    }

    if ($wasRunning) {
        Write-Msg 'Cyan' "更新前服务在运行，正在重新启动..."
        if (-not (Start-OpenList)) {
            Write-Msg 'Yellow' "自动重启失败，请在菜单手动选择「启动 OpenList」。"
            return $false
        }
    }

    return $true
}

function Install-OpenList {
    if (Test-Path -LiteralPath $AppBin) {
        Write-Msg 'Yellow' "已检测到 OpenList，若需覆盖升级请使用「更新 OpenList」。"
        return
    }

    if (-not (Download-AndInstall)) { return }
    $null = Start-OpenList
}

function Update-OpenList {
    if (-not (Test-Path -LiteralPath $AppBin)) {
        Write-Msg 'Yellow' "当前未安装 OpenList，先执行安装。"
        Install-OpenList
        return
    }

    $localVersion = Get-LocalVersion
    $latestTag = Get-LatestTag
    $latestVersion = Normalize-Version $latestTag

    if (-not $localVersion) {
        Write-Msg 'Yellow' "未能识别当前本地版本，将直接尝试更新。"
        $null = Download-AndInstall -LatestVersion $latestVersion -LatestTag $latestTag
        return
    }

    if (-not $latestVersion) {
        Write-Msg 'Red' "未能获取 OpenList 官方最新版本信息，请稍后再试。"
        return
    }

    Write-Host -NoNewline "本地版本："
    Write-Host $localVersion -ForegroundColor Cyan
    Write-Host -NoNewline "官方版本："
    Write-Host $latestVersion -ForegroundColor Cyan

    if (Test-VersionNewer -Newer $latestVersion -Older $localVersion) {
        Write-Msg 'Yellow' "检测到官方有更新，正在升级..."
        $null = Download-AndInstall -LatestVersion $latestVersion -LatestTag $latestTag
        return
    }

    Write-Msg 'Green' "当前已是最新版（$localVersion）。"
    if (-not (Test-IsInteractive)) {
        Write-Msg 'Cyan' "非交互环境，已跳过强制重装询问。"
        return
    }
    $forceChoice = Read-UserInput "是否强制重新安装官方包？(Y/N，默认为N): "
    if ($null -ne $forceChoice -and $forceChoice.Trim() -match '^[yY]$') {
        Write-Msg 'Yellow' "正在强制重新安装 $latestVersion ..."
        $null = Download-AndInstall -LatestVersion $latestVersion -LatestTag $latestTag
    } else {
        Write-Msg 'Cyan' "已跳过强制重装。"
    }
}

function Wait-ForRunningPid {
    param([int]$Seconds = 15)
    $fallbackPid = $null
    for ($i = 0; $i -lt $Seconds; $i++) {
        Start-Sleep -Seconds 1
        # 优先等监听端口就绪，确保 HTTP 服务与数据库已完成初始化
        $listenPid = Find-PidByListenPort
        if ($listenPid) {
            return $listenPid
        }
        $found = Get-RunningPid
        if ($found) {
            $fallbackPid = $found
            if ($i -ge 4 -and (Test-Path -LiteralPath (Join-Path $DataDir 'config.json'))) {
                return $found
            }
        }
    }
    return $fallbackPid
}

function Start-BackgroundProcess {
    $cmdExe = if ($env:ComSpec -and (Test-Path -LiteralPath $env:ComSpec)) { $env:ComSpec } else { 'cmd.exe' }
    # cmd /d /c ""exe" --data "dir" server >> "log" 2>&1" 走 CreateProcessW（完整 Unicode 支持，且零窗口后台附加日志）
    $cmdArgs = "/d /c `"`"$AppBin`" --data `"$DataDir`" server >> `"$LogPath`" 2>&1`""

    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $cmdExe
    $psi.Arguments = $cmdArgs
    $psi.WorkingDirectory = $AppDir
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $null = [System.Diagnostics.Process]::Start($psi)
}

function Start-OpenList {
    param(
        [switch]$Quiet,
        [switch]$NonInteractive
    )

    if (-not (Assert-Installed)) { return $false }
    Ensure-Dirs
    Clear-StalePid

    $cfgPath = Join-Path $DataDir 'config.json'
    $firstRun = -not (Test-Path -LiteralPath $cfgPath)
    $consoleUrl = Get-ConsoleUrl

    $runningPid = Get-RunningPid
    if ($runningPid) {
        if (-not $Quiet) {
            Write-Msg 'Yellow' "OpenList 已在运行。"
            Write-Host -NoNewline "访问地址："
            Write-Host $consoleUrl -ForegroundColor Cyan
        }
        return $true
    }

    Invoke-LogRotationIfNeeded

    $logLinesBefore = 0
    if ($firstRun -and (Test-Path -LiteralPath $LogPath)) {
        try {
            $logLinesBefore = @(Get-Content -LiteralPath $LogPath -Encoding UTF8 -ErrorAction SilentlyContinue).Count
        } catch {
            $logLinesBefore = 0
        }
    }

    if (-not $Quiet) {
        if (Test-AutostartConfigured) {
            Write-Msg 'Cyan' "正在后台启动 OpenList（开机自启已开启）..."
        } else {
            Write-Msg 'Cyan' "正在后台启动 OpenList..."
        }
    }

    try {
        Start-BackgroundProcess
    } catch {
        if (-not $Quiet) {
            Write-Msg 'Red' "拉起后台进程失败：$($_.Exception.Message)"
        }
        return $false
    }

    $runningPid = Wait-ForRunningPid -Seconds 12
    if ($runningPid) {
        try { Write-Utf8NoBom -Path $PidPath -Content "$runningPid`n" } catch {}
        if (-not $Quiet) {
            Write-Msg 'Green' "OpenList 启动成功。"
            Write-Host -NoNewline "访问地址："
            Write-Host $consoleUrl -ForegroundColor Cyan
            Write-Host -NoNewline "进程 PID："
            Write-Host "$runningPid" -ForegroundColor Green
            if ($firstRun -and -not $NonInteractive) {
                Show-InitialPassword -StartLine $logLinesBefore
                Offer-SetPasswordNow
            }
        }
        return $true
    }

    Remove-Item -LiteralPath $PidPath -Force -ErrorAction SilentlyContinue
    if (-not $Quiet) {
        Write-Msg 'Red' "启动失败，请查看日志：$LogPath"
    }
    return $false
}

function Stop-OpenList {
    param([switch]$Quiet)

    Clear-StalePid
    $targetPids = New-Object System.Collections.Generic.List[int]

    $primaryPid = Get-RunningPid
    if ($primaryPid) {
        $targetPids.Add($primaryPid)
    }
    foreach ($p in (Find-OpenListServerPids)) {
        if (-not $targetPids.Contains($p)) {
            $targetPids.Add($p)
        }
    }

    if ($targetPids.Count -eq 0) {
        if (-not $Quiet) {
            Write-Msg 'Yellow' "OpenList 当前未运行。"
        }
        Remove-Item -LiteralPath $PidPath -Force -ErrorAction SilentlyContinue
        return
    }

    if (-not $Quiet) {
        Write-Msg 'Cyan' "正在停止 OpenList (PID $($targetPids -join ', '))..."
    }

    # 先尝试温和停止
    foreach ($p in $targetPids) {
        try {
            Stop-Process -Id $p -ErrorAction SilentlyContinue
        } catch {}
    }

    for ($i = 0; $i -lt 8; $i++) {
        $stillAlive = $false
        foreach ($p in $targetPids) {
            if (Get-Process -Id $p -ErrorAction SilentlyContinue) {
                $stillAlive = $true
                break
            }
        }
        if (-not $stillAlive) { break }
        Start-Sleep -Seconds 1
    }

    # 超时未退出则强制结束
    foreach ($p in $targetPids) {
        if (Get-Process -Id $p -ErrorAction SilentlyContinue) {
            try { Stop-Process -Id $p -Force -ErrorAction SilentlyContinue } catch {}
        }
    }

    $portPid = Find-PidByListenPort
    if ($portPid) {
        try { Stop-Process -Id $portPid -Force -ErrorAction SilentlyContinue } catch {}
        Start-Sleep -Milliseconds 300
    }

    $remaining = @()
    foreach ($p in $targetPids) {
        if (Get-Process -Id $p -ErrorAction SilentlyContinue) {
            $remaining += $p
        }
    }
    if ($remaining.Count -gt 0) {
        if (-not $Quiet) {
            Write-Msg 'Red' "停止失败，进程仍存活 (PID $($remaining -join ', '))。若 OpenList 曾以管理员身份启动，请以管理员身份打开终端后再停止。"
        }
        return
    }

    Remove-Item -LiteralPath $PidPath -Force -ErrorAction SilentlyContinue

    if (-not $Quiet) {
        Write-Msg 'Green' "OpenList 已停止。"
        if (Test-AutostartConfigured) {
            Write-Msg 'Cyan' "开机自启仍已配置；下次登录或手动「启动」时会再次拉起。"
        }
    }
}

function Restart-OpenList {
    Stop-OpenList
    $null = Start-OpenList
}

function Remove-AutostartEntries {
    try {
        if (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) {
            Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
        }
    } catch {
        try {
            $null = & schtasks.exe /Delete /TN $TaskName /F 2>$null
        } catch {}
    }

    try {
        if (Test-RegistryAutostart) {
            Remove-ItemProperty -Path $RunRegPath -Name $RunRegName -ErrorAction SilentlyContinue
        }
    } catch {}
}

function Enable-Autostart {
    if (-not (Assert-Installed)) { return }
    Ensure-Dirs

    Remove-AutostartEntries

    $psExe = Get-WindowsPowerShellExePath
    $taskArgs = "-NoProfile -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ManagerPath`" --internal-autostart"
    $registered = $false
    $modeLabel = ""

    # 优先使用用户级任务计划程序（无需管理员权限）
    try {
        $currentUser = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
        $action = New-ScheduledTaskAction -Execute $psExe -Argument $taskArgs -WorkingDirectory $ManagerDir
        $trigger = New-ScheduledTaskTrigger -AtLogOn -User $currentUser
        $principal = New-ScheduledTaskPrincipal -UserId $currentUser -LogonType Interactive -RunLevel Limited
        $settings = New-ScheduledTaskSettingsSet `
            -AllowStartIfOnBatteries `
            -DontStopIfGoingOnBatteries `
            -StartWhenAvailable `
            -ExecutionTimeLimit (New-TimeSpan -Seconds 0)

        $null = Register-ScheduledTask `
            -TaskName $TaskName `
            -Action $action `
            -Trigger $trigger `
            -Principal $principal `
            -Settings $settings `
            -Description 'OpenList user-level background server autostart' `
            -Force `
            -ErrorAction Stop

        $registered = $true
        $modeLabel = "任务计划程序（用户级登录自启）"
    } catch {
        # 组策略受限或缺少 ScheduledTasks 模块时，自动回退到当前用户注册表 Run 键
        try {
            if (-not (Test-Path -LiteralPath $RunRegPath)) {
                New-Item -Path $RunRegPath -Force | Out-Null
            }
            Set-ItemProperty -Path $RunRegPath -Name $RunRegName -Value "`"$psExe`" $taskArgs" -ErrorAction Stop
            $registered = $true
            $modeLabel = "当前用户登录启动项（HKCU Run）"
        } catch {
            Write-Msg 'Red' "设置开机自启失败：$($_.Exception.Message)"
            return
        }
    }

    if ($registered) {
        Write-Utf8NoBom -Path $AutostartFlag -Content "on`n"
        if (-not (Test-IsRunning)) {
            $null = Start-OpenList
        }
        Write-Msg 'Green' "已设置开机自启：$modeLabel。"
    }
}

function Disable-Autostart {
    Remove-Item -LiteralPath $AutostartFlag -Force -ErrorAction SilentlyContinue
    Remove-AutostartEntries
    Write-Msg 'Green' "已取消开机自启。"
}

function Show-Status {
    Clear-StalePid
    $consoleUrl = Get-ConsoleUrl
    $httpPort = Get-HttpPort

    Write-Host -NoNewline "管理脚本："
    Write-Host $ScriptVersion -ForegroundColor Cyan

    if (Test-Path -LiteralPath $AppBin) {
        $currentVersion = Get-LocalVersion
        Write-Host -NoNewline "程序状态："
        Write-Host "已安装" -ForegroundColor Green
        Write-Host -NoNewline "程序路径："
        Write-Host $AppBin -ForegroundColor Cyan
        Write-Host -NoNewline "程序版本："
        if ($currentVersion) {
            Write-Host $currentVersion -ForegroundColor Green
        } else {
            Write-Host "未识别" -ForegroundColor Yellow
        }
    } else {
        Write-Host -NoNewline "程序状态："
        Write-Host "未安装" -ForegroundColor Red
    }

    $runningPid = Get-RunningPid
    if ($runningPid) {
        Write-Host -NoNewline "运行状态："
        Write-Host "运行中" -ForegroundColor Green
        Write-Host -NoNewline "运行方式："
        Write-Host "后台无窗口进程" -ForegroundColor Cyan
        Write-Host -NoNewline "访问地址："
        Write-Host $consoleUrl -ForegroundColor Cyan
        Write-Host -NoNewline "监听端口："
        Write-Host "$httpPort" -ForegroundColor Cyan
        Write-Host -NoNewline "进程 PID："
        Write-Host "$runningPid" -ForegroundColor Green
    } else {
        Write-Host -NoNewline "运行状态："
        Write-Host "已停止" -ForegroundColor Red
        Write-Host -NoNewline "配置端口："
        Write-Host "$httpPort" -ForegroundColor Cyan
    }

    $autoMode = Get-AutostartMode
    Write-Host -NoNewline "开机自启："
    switch ($autoMode) {
        'task'     { Write-Host "已配置（任务计划程序）" -ForegroundColor Green }
        'registry' { Write-Host "已配置（HKCU Run 启动项）" -ForegroundColor Green }
        default    { Write-Host "未配置" -ForegroundColor Red }
    }

    $activeCmd = Get-Command 'openlist' -ErrorAction SilentlyContinue
    if ($activeCmd -and $activeCmd.Source) {
        Write-Host -NoNewline "PATH 入口："
        Write-Host $activeCmd.Source -ForegroundColor Cyan
    }

    $logSize = 0
    if (Test-Path -LiteralPath $LogPath) {
        try { $logSize = (Get-Item -LiteralPath $LogPath).Length } catch {}
    }

    Write-Host -NoNewline "数据目录："
    Write-Host $DataDir -ForegroundColor Cyan
    if (Test-Path -LiteralPath $RuntimeLogPath) {
        $runtimeLogSize = 0
        try { $runtimeLogSize = (Get-Item -LiteralPath $RuntimeLogPath).Length } catch {}
        Write-Host -NoNewline "运行日志："
        Write-Host "$RuntimeLogPath（$runtimeLogSize 字节）" -ForegroundColor Cyan
    }
    Write-Host -NoNewline "启动日志："
    Write-Host "$LogPath（$logSize 字节）" -ForegroundColor Cyan
}

function Show-MenuSummary {
    $ver = "未安装"
    $run = "已停止"
    $port = Get-HttpPort
    $auto = "关"

    if (Test-Path -LiteralPath $AppBin) {
        $v = Get-CachedLocalVersion
        $ver = if ($v) { $v } else { "未知" }
    }

    $runningPid = Get-RunningPid
    if ($runningPid) {
        $run = "运行中 PID $runningPid"
    }

    switch (Get-AutostartMode) {
        'task'     { $auto = "开(计划任务)" }
        'registry' { $auto = "开(登录项)" }
        default    { $auto = "关" }
    }

    Write-Host -NoNewline "  版本："
    Write-Host -NoNewline $ver -ForegroundColor Green
    Write-Host -NoNewline "  |  状态："
    Write-Host $run -ForegroundColor Cyan

    Write-Host -NoNewline "  端口："
    Write-Host -NoNewline "$port" -ForegroundColor Cyan
    Write-Host -NoNewline "  |  自启："
    Write-Host -NoNewline $auto -ForegroundColor Cyan
    Write-Host -NoNewline "  |  脚本："
    Write-Host $ScriptVersion -ForegroundColor Cyan
    Write-Host ""
}

function Open-Console {
    if (-not (Get-RunningPid)) {
        Write-Msg 'Yellow' "OpenList 尚未运行，正在自动启动..."
        if (-not (Start-OpenList)) { return }
    }

    $consoleUrl = Get-ConsoleUrl
    $opened = $false
    $lastErr = ""

    try {
        Start-Process -FilePath $consoleUrl -ErrorAction Stop
        $opened = $true
    } catch {
        $lastErr = $_.Exception.Message
        try {
            Start-Process -FilePath 'explorer.exe' -ArgumentList $consoleUrl -ErrorAction Stop
            $opened = $true
        } catch {
            $lastErr = $_.Exception.Message
        }
    }

    if ($opened) {
        Write-Msg 'Green' "已使用默认浏览器打开 OpenList 控制台。"
        Write-Host -NoNewline "地址："
        Write-Host $consoleUrl -ForegroundColor Cyan
        Write-Msg 'Cyan' "如果忘记管理员密码，可回菜单使用「密码管理」。"
    } else {
        Write-Msg 'Red' "无法自动打开浏览器，请手动访问：$consoleUrl"
        if ($lastErr) {
            Write-Msg 'Yellow' "原因：$lastErr"
        }
    }
}

function Open-LogFile {
    param([Parameter(Mandatory = $true)][string]$FilePath)
    if (-not (Test-Path -LiteralPath $FilePath)) {
        Write-Msg 'Yellow' "日志文件尚不存在：$FilePath"
        return
    }
    try {
        Start-Process -FilePath $FilePath -ErrorAction Stop
    } catch {
        # 全新 Windows 默认未给 .log 绑定打开方式，回退记事本
        try {
            Start-Process -FilePath 'notepad.exe' -ArgumentList "`"$FilePath`"" -ErrorAction Stop
        } catch {
            Write-Msg 'Red' "无法打开日志文件：$FilePath"
        }
    }
}

function Show-Logs {
    Ensure-Dirs
    $primaryLog = if (Test-Path -LiteralPath $RuntimeLogPath) { $RuntimeLogPath } else { $LogPath }

    Write-Host "1. 查看最近 50 行运行日志"
    Write-Host "2. 查看最近 200 行运行日志"
    Write-Host "3. 查看启动日志（openlist.log）"
    Write-Host "4. 在资源管理器中打开日志目录"
    Write-Host "5. 用默认程序/记事本打开日志文件"
    Write-Host "0. 返回主菜单"
    $choice = Read-UserInput "请选择(0/1/2/3/4/5，默认为1): "

    switch ($choice) {
        { $_ -eq "" -or $_ -eq "1" } {
            if (Test-Path -LiteralPath $primaryLog) {
                Write-Msg 'Cyan' "日志路径：$primaryLog"
                Write-Host ""
                Get-Content -LiteralPath $primaryLog -Tail 50 -Encoding UTF8
            } else {
                Write-Msg 'Yellow' "日志文件尚不存在：$primaryLog"
            }
        }
        "2" {
            if (Test-Path -LiteralPath $primaryLog) {
                Write-Msg 'Cyan' "日志路径：$primaryLog"
                Write-Host ""
                Get-Content -LiteralPath $primaryLog -Tail 200 -Encoding UTF8
            } else {
                Write-Msg 'Yellow' "日志文件尚不存在：$primaryLog"
            }
        }
        "3" {
            if (Test-Path -LiteralPath $LogPath) {
                Write-Msg 'Cyan' "日志路径：$LogPath"
                Write-Host ""
                Get-Content -LiteralPath $LogPath -Tail 100 -Encoding UTF8
            } else {
                Write-Msg 'Yellow' "启动日志尚不存在：$LogPath"
            }
        }
        "4" {
            $openDir = if (Test-Path -LiteralPath $RuntimeLogDir) { $RuntimeLogDir } else { $LogDir }
            try { Start-Process -FilePath 'explorer.exe' -ArgumentList $openDir -ErrorAction Stop } catch { Write-Msg 'Red' "无法打开日志目录。" }
        }
        "5" {
            Open-LogFile -FilePath $primaryLog
        }
        "0" { return }
        default { Write-Msg 'Red' "无效选择。" }
    }
}

function Show-PasswordMenu {
    if (-not (Assert-Installed)) { return }
    Ensure-Dirs

    Write-Host -NoNewline "默认管理员用户名："
    Write-Host "admin" -ForegroundColor Green
    Write-Host ""
    Write-Host "1. 随机生成新密码"
    Write-Host "2. 手动设置新密码"
    Write-Host "0. 返回主菜单"
    $choice = Read-UserInput "请选择(0/1/2，默认为0): "

    switch ($choice) {
        { $_ -eq "" -or $_ -eq "0" } {
            Write-Msg 'Yellow' "已返回主菜单，未修改管理员密码。"
            return
        }
        "1" {
            $wasRunning = Test-IsRunning
            if ($wasRunning) {
                Stop-OpenList -Quiet
            }
            $ok = Invoke-OpenListAdminRandom
            if ($wasRunning) {
                Write-Msg 'Cyan' "正在重新启动 OpenList，使新密码立即生效并清除登录封禁..."
                if (-not (Start-OpenList -Quiet -NonInteractive)) {
                    Write-Msg 'Yellow' "自动重启失败，请在菜单手动选择「启动 OpenList」。"
                }
            }
            if (-not $ok) {
                Write-Msg 'Red' "随机密码生成失败。"
                return
            }
        }
        "2" {
            $newPass = Read-SecretInput "请输入新的管理员密码（输入时不显示字符）: "
            if (-not $newPass) {
                Write-Msg 'Yellow' "密码为空，已取消修改。"
                return
            }
            $wasRunning = Test-IsRunning
            if ($wasRunning) {
                Stop-OpenList -Quiet
            }
            $ok = Invoke-OpenListAdminSet -Password $newPass
            if ($wasRunning) {
                Write-Msg 'Cyan' "正在重新启动 OpenList，使新密码立即生效并清除登录封禁..."
                if (-not (Start-OpenList -Quiet -NonInteractive)) {
                    Write-Msg 'Yellow' "自动重启失败，请在菜单手动选择「启动 OpenList」。"
                }
            }
            if (-not $ok) {
                Write-Msg 'Red' "设置密码失败。"
                return
            }
            Write-Msg 'Green' "管理员（admin）密码已重置。"
        }
        default {
            Write-Msg 'Red' "无效选择。"
        }
    }
}

function Invoke-OfficialCommand {
    param([string[]]$CliArgs)
    $first = if ($CliArgs.Count -gt 0) { $CliArgs[0] } else { "" }

    switch ($first) {
        { $_ -in @('backup', 'restore', 'delete-backups') } {
            Write-Msg 'Yellow' "这个脚本已移除该功能：$first"
            Write-Msg 'Cyan' "如需保留 OpenList 数据，请直接复制数据目录：$DataDir"
            exit 1
        }
        'refresh' {
            Write-Msg 'Yellow' "这个脚本已移除该功能：refresh"
            Write-Msg 'Cyan' "如需刷新夸克网盘等内容，请到对应网页端刷新或同步后再回 OpenList 查看。"
            exit 1
        }
        { $_ -in @('clear-logs', 'login-help') } {
            Write-Msg 'Yellow' "这个脚本已移除该功能：$first"
            Write-Msg 'Cyan' "如需查看日志，可在菜单使用「查看日志」。"
            exit 1
        }
    }

    if (-not (Assert-Installed)) { exit 1 }
    Ensure-Dirs

    if ($first -in @('server', 'admin')) {
        & $AppBin --data $DataDir @CliArgs
    } else {
        & $AppBin @CliArgs
    }
    exit $LASTEXITCODE
}

function Remove-BinFromUserPath {
    $normalizedTarget = $BinDir.TrimEnd('\')
    try {
        $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
        if ($userPath) {
            $kept = @($userPath -split ';' | Where-Object {
                $entry = $_.Trim()
                $entry -and (-not $entry.TrimEnd('\').Equals($normalizedTarget, [System.StringComparison]::OrdinalIgnoreCase))
            })
            [Environment]::SetEnvironmentVariable('Path', ($kept -join ';'), 'User')
        }
    } catch {}
    try {
        if ($env:Path) {
            $keptSession = @($env:Path -split ';' | Where-Object {
                $entry = $_.Trim()
                $entry -and (-not $entry.TrimEnd('\').Equals($normalizedTarget, [System.StringComparison]::OrdinalIgnoreCase))
            })
            $env:Path = ($keptSession -join ';')
        }
    } catch {}
}

function Invoke-FullUninstall {
    Write-Msg 'Red' "警告：此操作将删除 OpenList 程序、数据、日志、自启项及本脚本本身。"
    Write-Msg 'Yellow' "数据目录：$DataDir"
    $confirm = Read-UserInput "确认继续吗？(Y/N，默认为N): "
    if ($null -eq $confirm -or $confirm.Trim() -notmatch '^[yY]$') {
        Write-Msg 'Yellow' "已取消卸载。"
        return
    }

    $confirm2 = Read-UserInput "请再次确认彻底删除（所有配置与数据将无法恢复）？(Y/N，默认为N): "
    if ($null -eq $confirm2 -or $confirm2.Trim() -notmatch '^[yY]$') {
        Write-Msg 'Yellow' "已取消卸载。"
        return
    }

    Remove-Item -LiteralPath $AutostartFlag -Force -ErrorAction SilentlyContinue
    Stop-OpenList -Quiet
    if (Test-IsRunning) {
        Write-Msg 'Red' "无法停止正在运行的 OpenList 进程（可能曾以管理员身份启动）。"
        Write-Msg 'Yellow' "请以管理员身份打开终端后再执行彻底卸载，本次已中止，避免残留。"
        return
    }

    Remove-AutostartEntries
    Remove-BinFromUserPath

    # 切出即将删除的目录，避免目录占用
    try { Set-Location -LiteralPath $env:USERPROFILE } catch {}
    Start-Sleep -Milliseconds 300

    $failedItems = New-Object System.Collections.Generic.List[string]
    foreach ($dir in @($DataDir, $RunDir, $LogDir, $ManagerDir)) {
        if (Test-Path -LiteralPath $dir) {
            Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
            if (Test-Path -LiteralPath $dir) {
                $failedItems.Add($dir)
            }
        }
    }

    if ((Split-Path -Parent $DataDir).Equals($LocalOpenListRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
        if (Test-Path -LiteralPath $LocalOpenListRoot) {
            $remaining = @(Get-ChildItem -LiteralPath $LocalOpenListRoot -Force -ErrorAction SilentlyContinue)
            if ($remaining.Count -eq 0) {
                Remove-Item -LiteralPath $LocalOpenListRoot -Force -ErrorAction SilentlyContinue
            }
        }
    }

    if ((Get-AutostartMode) -ne 'none') {
        $failedItems.Add("开机自启项 ($TaskName)")
    }

    if ($failedItems.Count -gt 0) {
        Write-Msg 'Yellow' "卸载完成，但以下项目未能删除（可能被占用或权限不足，请手动清理或以管理员权限重试）："
        foreach ($item in $failedItems) {
            Write-Host "  - $item" -ForegroundColor Yellow
        }
        exit 1
    }

    Write-Msg 'Green' "OpenList 已彻底卸载完成。"
    exit 0
}

function Update-Script {
    Ensure-Dirs
    $tempInstaller = Join-Path $TmpDir 'install_openlist_win.ps1'
    if (Test-Path -LiteralPath $tempInstaller) {
        Remove-Item -LiteralPath $tempInstaller -Force -ErrorAction SilentlyContinue
    }

    Write-Msg 'Cyan' "正在从 GitHub 获取最新脚本..."
    $unixTs = [int64](([DateTime]::UtcNow - [DateTime]'1970-01-01').TotalSeconds)
    $cacheBustUrl = "$InstallerUrl`?t=$unixTs"
    if (-not (Download-FileWithFallback -Url $cacheBustUrl -Dest $tempInstaller -NoCache)) {
        if (-not (Download-FileWithFallback -Url $InstallerUrl -Dest $tempInstaller -NoCache)) {
            Write-Msg 'Red' "下载安装脚本失败。"
            return
        }
    }

    if (-not (Test-Path -LiteralPath $tempInstaller) -or (Get-Item -LiteralPath $tempInstaller).Length -eq 0) {
        Write-Msg 'Red' "下载的安装脚本为空。"
        return
    }

    $remoteContent = [System.IO.File]::ReadAllText($tempInstaller, [System.Text.Encoding]::UTF8)
    # 写入 UTF-8 BOM，确保 PowerShell 5.1 通过 -File 执行下载的安装脚本时中文不乱码
    [System.IO.File]::WriteAllText($tempInstaller, ($remoteContent -replace "`r?`n", "`r`n"), (New-Object System.Text.UTF8Encoding($true)))
    $remoteVer = ""
    if ($remoteContent -match '(?m)^\$ScriptVersion\s*=\s*"([^"]+)"') {
        $remoteVer = $Matches[1]
    }

    if ($remoteVer) {
        Write-Host -NoNewline "本地脚本版本："
        Write-Host $ScriptVersion -ForegroundColor Cyan
        Write-Host -NoNewline "远端脚本版本："
        Write-Host $remoteVer -ForegroundColor Cyan

        if ($remoteVer -eq $ScriptVersion) {
            Write-Msg 'Green' "当前管理脚本已是最新版（$ScriptVersion）。"
            if (-not (Test-IsInteractive)) {
                Remove-Item -LiteralPath $tempInstaller -Force -ErrorAction SilentlyContinue
                return
            }
            $forceChoice = Read-UserInput "是否强制重新覆盖本地脚本？(Y/N，默认为N): "
            if ($null -eq $forceChoice -or $forceChoice.Trim() -notmatch '^[yY]$') {
                Remove-Item -LiteralPath $tempInstaller -Force -ErrorAction SilentlyContinue
                Write-Msg 'Cyan' "已跳过覆盖。"
                return
            }
        } elseif (Test-VersionNewer -Newer $ScriptVersion -Older $remoteVer) {
            Write-Msg 'Yellow' "远端版本（$remoteVer）低于本地版本（$ScriptVersion），可能是 GitHub 缓存尚未刷新。"
            if (-not (Test-IsInteractive)) {
                Remove-Item -LiteralPath $tempInstaller -Force -ErrorAction SilentlyContinue
                Write-Msg 'Cyan' "非交互环境，已跳过降级覆盖。"
                return
            }
            $forceChoice = Read-UserInput "是否仍要使用远端版本覆盖本地脚本？(Y/N，默认为N): "
            if ($null -eq $forceChoice -or $forceChoice.Trim() -notmatch '^[yY]$') {
                Remove-Item -LiteralPath $tempInstaller -Force -ErrorAction SilentlyContinue
                Write-Msg 'Cyan' "已取消覆盖。"
                return
            }
        }
    }

    Write-Msg 'Cyan' "正在更新本地脚本..."
    $psExe = Get-PowerShellExePath
    $prevSkip = $env:OPENLIST_SKIP_MENU_AUTORUN
    try {
        $env:OPENLIST_SKIP_MENU_AUTORUN = '1'
        & $psExe -NoProfile -ExecutionPolicy Bypass -File $tempInstaller
        if ($LASTEXITCODE -ne 0) {
            Write-Msg 'Red' "执行安装脚本失败。"
            return
        }
    } finally {
        if ($null -eq $prevSkip) {
            Remove-Item Env:OPENLIST_SKIP_MENU_AUTORUN -ErrorAction SilentlyContinue
        } else {
            $env:OPENLIST_SKIP_MENU_AUTORUN = $prevSkip
        }
        Remove-Item -LiteralPath $tempInstaller -Force -ErrorAction SilentlyContinue
    }

    Write-Msg 'Green' "脚本更新完成。"
    if (Test-IsInteractive) {
        Pause-Return
        & $psExe -NoProfile -ExecutionPolicy Bypass -File $ManagerPath
    }
    exit 0
}

function Show-Menu {
    Clear-Host
    Write-Msg 'Green' "===================================="
    Write-Msg 'Green' "     OpenList 管理脚本 (Windows)    "
    Write-Msg 'Green' "===================================="
    Write-Host ""
    Show-MenuSummary
    Write-Host " 1. 安装 OpenList"
    Write-Host " 2. 更新 OpenList（已最新时可强制重装）"
    Write-Host " 3. 彻底卸载 (程序、数据及本脚本本身)"
    Write-Host " 4. 查看状态"
    Write-Host " 5. 一键打开网页控制台"
    Write-Host " 6. 密码管理 (忘记密码时重置)"
    Write-Host " 7. 启动 OpenList"
    Write-Host " 8. 停止 OpenList"
    Write-Host " 9. 重启 OpenList"
    Write-Host "10. 设置开机自启"
    Write-Host "11. 取消开机自启"
    Write-Host "12. 更新脚本"
    Write-Host "13. 查看日志"
    Write-Host " 0. 退出脚本"
    Write-Host ""
}

# 内部开机自启入口（由任务计划程序或 HKCU Run 调用）
if ($args.Count -eq 1 -and $args[0] -eq '--internal-autostart') {
    $null = Start-OpenList -Quiet -NonInteractive
    exit 0
}

if ($args.Count -gt 0) {
    Invoke-OfficialCommand -CliArgs $args
}

while ($true) {
    Show-Menu
    $choice = Read-UserInput "请输入菜单编号: "
    if ($null -eq $choice) {
        Write-Host ""
        exit 0
    }
    $choice = $choice.Trim()
    Clear-Host

    switch ($choice) {
        '1'  { Install-OpenList }
        '2'  { Update-OpenList }
        '3'  { Invoke-FullUninstall }
        '4'  { Show-Status }
        '5'  { Open-Console }
        '6'  { Show-PasswordMenu }
        '7'  { $null = Start-OpenList }
        '8'  { Stop-OpenList }
        '9'  { Restart-OpenList }
        '10' { Enable-Autostart }
        '11' { Disable-Autostart }
        '12' { Update-Script }
        '13' { Show-Logs }
        '0'  { exit 0 }
        default { Write-Msg 'Red' "无效输入，请重新选择。" }
    }

    if ($choice -ne '0' -and $choice -ne '3') {
        Pause-Return
    }
}
'@

# 使用 UTF-8 with BOM + CRLF 写入 .ps1，确保 Windows PowerShell 5.1 中文不乱码
$Utf8Bom = New-Object System.Text.UTF8Encoding($true)
$NormalizedMenu = ($MenuScriptContent -replace "`r?`n", "`r`n")
[System.IO.File]::WriteAllText($ManagerPath, $NormalizedMenu, $Utf8Bom)

# 纯 ASCII 入口脚本，兼容中文用户名与 PowerShell 5.1 / 7+ / CMD
$CmdWrapperContent = @'
@echo off
where pwsh.exe >nul 2>&1
if %errorlevel%==0 (
  pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\openlist-menu.ps1" %*
) else (
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\openlist-menu.ps1" %*
)
'@
$AsciiEnc = New-Object System.Text.ASCIIEncoding
[System.IO.File]::WriteAllText($CmdEntryPath, ($CmdWrapperContent -replace "`r?`n", "`r`n"), $AsciiEnc)

function Ensure-BinInUserPath {
    param([Parameter(Mandatory = $true)][string]$TargetDir)

    $normalizedTarget = $TargetDir.TrimEnd('\')
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    $entries = @()
    if ($userPath) {
        $entries = @($userPath -split ';' | Where-Object { $_.Trim().Length -gt 0 })
    }

    $exists = $false
    foreach ($e in $entries) {
        if ($e.Trim().TrimEnd('\').Equals($normalizedTarget, [System.StringComparison]::OrdinalIgnoreCase)) {
            $exists = $true
            break
        }
    }

    if (-not $exists) {
        $newEntries = @($TargetDir) + $entries
        [Environment]::SetEnvironmentVariable('Path', ($newEntries -join ';'), 'User')
        Write-Host "已将 $TargetDir 加入当前用户 PATH，新开终端后即可直接运行 openlist。" -ForegroundColor Cyan

        # 广播环境变量更新，通知新打开的终端与资源管理器
        try {
            $sig = @'
[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
'@
            $win32 = Add-Type -MemberDefinition $sig -Name 'OpenListEnvBroadcast' -Namespace 'Win32' -PassThru -ErrorAction SilentlyContinue
            if ($win32) {
                $result = [UIntPtr]::Zero
                $null = $win32::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'Environment', 2, 1000, [ref]$result)
            }
        } catch {}
    }

    # 当前会话立即生效
    $sessionEntries = @($env:Path -split ';' | Where-Object { $_.Trim().Length -gt 0 })
    $inSession = $false
    foreach ($e in $sessionEntries) {
        if ($e.Trim().TrimEnd('\').Equals($normalizedTarget, [System.StringComparison]::OrdinalIgnoreCase)) {
            $inSession = $true
            break
        }
    }
    if (-not $inSession) {
        $env:Path = "$TargetDir;$env:Path"
    }
}

function Warn-IfOtherOpenListFirst {
    $cmd = Get-Command 'openlist' -ErrorAction SilentlyContinue
    if ($cmd -and $cmd.Source -and (-not $cmd.Source.Equals($CmdEntryPath, [System.StringComparison]::OrdinalIgnoreCase))) {
        Write-Host ""
        Write-Host "注意：当前终端优先使用的 openlist 不是新安装的菜单入口：" -ForegroundColor Yellow
        Write-Host "  $($cmd.Source)"
        Write-Host ""
        Write-Host "你可以调整 PATH 顺序，或直接运行：" -ForegroundColor Cyan
        Write-Host "  $CmdEntryPath"
    }
}

Ensure-BinInUserPath -TargetDir $BinDir
Warn-IfOtherOpenListFirst

Write-Host "OpenList 管理脚本已安装/更新：" -ForegroundColor Green
Write-Host "  $ManagerPath"
Write-Host "命令入口：openlist  或  $CmdEntryPath"

$isInteractive = $false
try {
    $isInteractive = (-not [Console]::IsInputRedirected) -and (-not [Console]::IsOutputRedirected) -and ($Host.Name -ne 'ServerRemoteHost')
} catch {
    $isInteractive = $true
}

if ($env:OPENLIST_SKIP_MENU_AUTORUN -ne '1' -and $isInteractive) {
    $psExe = 'powershell.exe'
    $pwsh = Get-Command 'pwsh.exe' -ErrorAction SilentlyContinue
    if ($pwsh -and $pwsh.Source) {
        $psExe = $pwsh.Source
    }
    & $psExe -NoProfile -ExecutionPolicy Bypass -File $ManagerPath
}
