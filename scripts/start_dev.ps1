# Windows PowerShell 5.1+. Run this file from any directory.
[CmdletBinding()]
param([switch]$BackendOnly, [switch]$CheckOnly, [switch]$CheckWorkspace)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$desktop = [Environment]::GetFolderPath('DesktopDirectory')
$workspace = Join-Path $root 'Gift Genie.code-workspace'
$mirror = Join-Path $desktop 'scrcpy - Infinix USB.lnk'
$step = 'Load workspace'
$fix = "Check $root\.vscode\launch.json and settings.json. Run Bootstrap in VS Code."
$lock = $null
$ownsLock = $false

function Write-Step([string]$Message) {
    Write-Host "[Gift Genie] $Message" -ForegroundColor Cyan
}

function Expand-Setting([string]$Value) {
    return $Value.Replace('${workspaceFolder}', $root).Replace('${env:LOCALAPPDATA}', $env:LOCALAPPDATA)
}

function Read-Profile([string]$Name) {
    $profiles = @($launch.configurations | Where-Object name -eq $Name)
    if ($profiles.Count -ne 1) { throw "Expected exactly one '$Name' launch profile." }
    return $profiles[0]
}

function Get-Listener {
    $listeners = @(Get-NetTCPConnection -State Listen | Where-Object LocalPort -eq $port)
    if (!$listeners.Count) { return $null }
    if ($listeners.Count -ne 1 -or $listeners[0].LocalAddress -ne '127.0.0.1') {
        throw "Port $port has an unexpected bind address or multiple owners (PID $($listeners.OwningProcess -join ', ')). Refusing to use it."
    }
    $owner = $listeners[0].OwningProcess
    $proc = Get-CimInstance Win32_Process -Filter "ProcessId=$owner"
    $pattern = '(?:^|\s)-m\s+"?uvicorn"?\s+"?' + [regex]::Escape($entry) + '"?(?:\s|$)'
    $isPython = $proc.Name -match '^python(w|[0-9.]*)?\.exe$'
    $isDebugger = $proc.CommandLine -match '(?:debugpy|pydevd)'
    if (!$isPython -or $proc.CommandLine -notmatch $pattern -or
        (!$isDebugger -and $proc.CommandLine -notmatch '(?i)python\.exe"?\s+-m\s+uvicorn')) {
        throw "Port $port is occupied by $($proc.Name) (PID $owner), not the expected Gift Genie command. Nothing was stopped."
    }
    return $owner
}

function Wait-Advisor([System.Diagnostics.Process]$Window) {
    $deadline = (Get-Date).AddSeconds(150)
    $last = 'Waiting for the listener'
    do {
        if ($Window -and $Window.HasExited) { throw 'The API terminal exited during startup.' }
        $owner = Get-Listener
        if ($owner) {
            try {
                $health = Invoke-RestMethod -Uri "$base/health" -TimeoutSec 4
                $schema = Invoke-RestMethod -Uri "$base/openapi.json" -TimeoutSec 4
            } catch {
                $last = $_.Exception.Message
                if ($_.Exception.Response) { throw "Unexpected API response on port $port. $last" }
                Start-Sleep 2
                continue
            }
            if ($schema.info.title -ne 'Gift Genie local advisor' -or
                !$schema.paths.'/api/advisor/ask'.post -or
                $health.reader -notin @('qwen','extractive') -or $health.pairs -lt 1 -or !$health.snapshot_match -or !$health.encoder) {
                throw "Port $port failed the Gift Genie API identity or readiness check (PID $owner)."
            }
            if ((Get-Listener) -ne $owner) { throw 'API listener changed during startup.' }
            Write-Step "Ready: $base (PID $owner, $($health.reader), $($health.pairs) pairs)"
            if ($health.reader -eq 'extractive') { Write-Warning 'Qwen is disabled or unavailable. Check logs\rag.jsonl and run Prepare models.' }
            return
        }
        Start-Sleep 2
    } while ((Get-Date) -lt $deadline)
    throw "API did not become ready within 150 seconds. $last"
}

function Get-UsbPhone {
    $listing = & $adb devices
    if ($LASTEXITCODE) { throw 'adb devices failed.' }
    $listing | Out-Host
    # -d restricts the transport to physical USB, even with TCP/IP and emulator entries.
    $id = & $adb -d get-serialno
    if ($LASTEXITCODE -or !$id -or $id -eq 'unknown') {
        throw 'No unique USB phone. Check for an unauthorized or offline device above.'
    }
    $id = $id.Trim()
    $row = @($listing | Where-Object { $_ -match ('^' + [regex]::Escape($id) + '\s+device\s*$') })
    if ($row.Count -ne 1 -or $id -match '^emulator-|:') { throw "USB device $id is unauthorized, offline or not physical." }
    $brand = & $adb -s $id shell getprop ro.product.manufacturer
    if ($LASTEXITCODE -or "$brand".Trim() -ne 'Infinix') { throw "USB device $id is not an authorized Infinix." }
    return $id
}

function Read-Tunnel {
    $rows = & $adb -s $serial reverse --list
    if ($LASTEXITCODE) { throw 'Cannot inspect reverse forwarding.' }
    return @($rows | Where-Object { $_ -match "(^|\s)tcp:$port\s+" })
}

function Confirm-FlutterFree {
    $runs = Get-CimInstance Win32_Process -Filter "Name='dart.exe'" | Where-Object {
        $_.CommandLine -match 'flutter_tools\.snapshot"?\s+(run|attach)\b' -and
        $_.CommandLine -match [regex]::Escape($serial)
    }
    if ($runs) { throw "Flutter is already active on $serial (PID $($runs.ProcessId)). Use that session or stop it first." }
}

try {
    Set-Location -LiteralPath $root
    $launch = Get-Content -Raw -LiteralPath '.vscode\launch.json' | ConvertFrom-Json
    $rag = Read-Profile 'Local RAG'
    $python = Expand-Setting $rag.python
    $apiArgs = @($rag.args)
    $entry = $apiArgs[0]
    $at = [array]::IndexOf($apiArgs,'--port')
    if ($rag.module -ne 'uvicorn' -or $entry -notmatch '^[\w.]+:\w+$' -or $at -lt 1) {
        throw 'Expected the Local RAG Uvicorn profile with an explicit --port.'
    }
    $port = [int]$apiArgs[$at+1]
    if ($port -lt 1 -or $port -gt 65535) { throw 'Invalid RAG port.' }
    $base = "http://127.0.0.1:$port"
    if (!(Test-Path -LiteralPath $python)) { throw "Interpreter not found: $python" }
    $step = 'Check local RAG'
    $fix = "Inspect Get-NetTCPConnection -LocalPort $port -State Listen and Get-Process -Id <PID>. Close only a known conflicting service, then retry. For model errors run Prepare models and Index Q&A in VS Code. Check $base/health."
    if ($CheckWorkspace) {
        $settings = Get-Content -Raw -LiteralPath '.vscode\settings.json' | ConvertFrom-Json
        $tasks = Get-Content -Raw -LiteralPath '.vscode\tasks.json' | ConvertFrom-Json
        $install = $tasks.tasks | Where-Object label -eq 'Install dependencies'
        $files = @($workspace, $install.args[-1],
            (Join-Path (Expand-Setting $settings.'dart.flutterSdkPath') 'bin\flutter.bat'),
            (Join-Path (Expand-Setting $settings.'dart.env'.ANDROID_HOME) 'platform-tools\adb.exe'),
            (Join-Path (Expand-Setting $settings.'dart.env'.JAVA_HOME) 'bin\java.exe'))
        foreach ($file in $files) { if (!(Test-Path -LiteralPath $file)) { throw "Missing $file" } }
        if (Get-Listener) { Wait-Advisor }
        Write-Step 'Workspace check complete. No sessions changed.'
        return
    }
    if ($BackendOnly) {
        $Host.UI.RawUI.WindowTitle = "Gift Genie RAG - $port"
        if (Get-Listener) { throw 'Another listener started first. Retry the main launcher.' }
        Write-Step "$python -m $($rag.module) $($apiArgs -join ' ')"
        Write-Step 'Stop this API with Ctrl+C.'
        & $python -m $rag.module @apiArgs
        if ($LASTEXITCODE -ne 0) { throw "Uvicorn exited with code $LASTEXITCODE." }
        return
    }

    $Host.UI.RawUI.WindowTitle = 'Gift Genie - USB Flutter Debug'
    $lock = New-Object Threading.Mutex($false,"Local\GiftGenieUSB-$port")
    try { $ownsLock = $lock.WaitOne(0) } catch [Threading.AbandonedMutexException] { $ownsLock = $true }
    if (!$ownsLock) { $fix = 'Switch to the existing Gift Genie USB Flutter terminal. Press q there before starting another.'; throw 'Launcher already active.' }
    Write-Step "Reading .vscode\launch.json: $($rag.module) $entry on port $port"
    $existing = Get-Listener
    if ($existing) { Wait-Advisor }
    $step = 'Find tools'
    $fix = 'Check where.exe code and where.exe adb. Verify dart.flutterSdkPath and dart.env in .vscode\settings.json.'
    $settings = Get-Content -Raw -LiteralPath '.vscode\settings.json' | ConvertFrom-Json
    $sdk = Expand-Setting $settings.'dart.flutterSdkPath'
    $flutter = Join-Path $sdk 'bin\flutter.bat'
    foreach ($key in 'JAVA_HOME','ANDROID_HOME','FLUTTER_PREBUILT_ENGINE_VERSION','GIT_CONFIG_COUNT') {
        $value = $settings.'dart.env'.$key
        if ($null -ne $value) { [Environment]::SetEnvironmentVariable($key,(Expand-Setting $value),'Process') }
    }
    $env:Path = "$sdk\bin;$env:ANDROID_HOME\platform-tools;$env:JAVA_HOME\bin;$env:Path"
    $adb = (Get-Command adb.exe).Source
    $code = (Get-Command code.cmd).Source
    foreach ($path in $flutter,$workspace) { if (!(Test-Path -LiteralPath $path)) { throw "Missing $path" } }
    $mobile = Read-Profile 'Android USB'
    $mobileArgs = @($mobile.toolArgs | Where-Object { $_ -notlike '--dart-define=GIFT_RAG_URL=*' })
    $step = 'Verify USB'
    $fix = 'Unlock the Infinix, enable USB debugging, use a data cable, accept the RSA prompt and connect just one USB phone. Run adb devices and adb -d get-serialno, then retry.'
    Write-Step 'Checking USB authorization'
    $serial = Get-UsbPhone
    Write-Step "Infinix USB: $serial"
    $fix = 'Stop the current Flutter run with q or VS Code Shift+F5, then retry.'
    Confirm-FlutterFree
    $step = 'Check mirror'
    $fix = "Restore the existing shortcut at $mirror and double-click it to check USB access."
    if (!(Get-Process scrcpy -ErrorAction SilentlyContinue) -and !(Test-Path -LiteralPath $mirror)) { throw "Missing $mirror" }
    if ($CheckOnly) { Write-Step 'Preflight complete. No sessions or mappings changed.'; return }

    $step = 'Open workspace'
    $fix = "Run code --new-window `"$workspace`" and check VS Code is on PATH."
    Write-Step "Opening $workspace"
    & $code $workspace
    if ($LASTEXITCODE) { throw 'VS Code launch failed.' }

    $step = 'Start RAG'
    $fix = "Check the RAG terminal and logs\rag.jsonl. Run Bootstrap in VS Code and check $base/health."
    if (!$existing) {
        Write-Step "Starting RAG in its own terminal on $port"
        $shell = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
        $window = Start-Process -FilePath $shell -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -BackendOnly" -WorkingDirectory $root -WindowStyle Normal -PassThru
        Wait-Advisor $window
    } else { Write-Step 'Reusing the verified RAG service.' }

    $step = 'Forward API over USB'
    $fix = "Run adb -s $serial reverse --list. If safe to replace a conflicting rule, run adb -s $serial reverse --remove tcp:$port and retry."
    $mapping = "tcp:$port"
    $expected = "(^|\s)tcp:$port\s+tcp:$port\s*$"
    $current = @(Read-Tunnel)
    if ($current.Count -and !($current -match $expected)) { throw 'Existing reverse mapping targets another port.' }
    if (!$current.Count) {
        & $adb -s $serial reverse --no-rebind $mapping $mapping
        if ($LASTEXITCODE) { throw 'adb reverse failed.' }
    }
    if (!(@(Read-Tunnel) -match $expected)) { throw 'Reverse mapping was not confirmed.' }
    Write-Step "Verified USB $mapping -> $mapping"

    $step = 'Start scrcpy'
    $fix = "Check the original Desktop shortcut: $mirror. Run adb -d get-serialno."
    if (!(Get-Process scrcpy -ErrorAction SilentlyContinue)) {
        Write-Step "Opening $mirror"
        Start-Process -FilePath $mirror -WindowStyle Normal
        Start-Sleep 3
        if (!(Get-Process scrcpy -ErrorAction SilentlyContinue)) { throw 'scrcpy did not stay running.' }
    } else { Write-Step 'scrcpy is already running.' }

    $step = 'Start Flutter'
    $fix = "Run flutter doctor -v and flutter devices. Check adb -s $serial get-state. If already debugging, stop that session first. Retry from $root."
    Confirm-FlutterFree
    Wait-Advisor
    Write-Step "Flutter debug on $serial using $base/api/advisor/ask"
    Write-Step 'r = hot reload | R = hot restart | q = quit Flutter'
    Write-Step "Shutdown: Ctrl+C in the RAG terminal; adb -s $serial reverse --remove $mapping"
    # Foreground execution preserves Flutter's raw terminal input.
    & $flutter run -d $serial --debug @mobileArgs "--dart-define=GIFT_RAG_URL=$base/api/advisor/ask"
    if ($LASTEXITCODE -ne 0) { throw "Flutter exited with code $LASTEXITCODE." }
} catch {
    Write-Host "FAILED: $step - $($_.Exception.Message)" -ForegroundColor Red
    Write-Host $fix -ForegroundColor Yellow
    if (!$CheckOnly) { [void](Read-Host 'Press Enter to close') }
    exit 1
} finally {
    if ($ownsLock) { $lock.ReleaseMutex() }
    if ($lock) { $lock.Dispose() }
}
