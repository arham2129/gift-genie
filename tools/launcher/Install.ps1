# Run from a trusted checkout. Does not install any system-wide dependencies.
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$desktop = [Environment]::GetFolderPath('DesktopDirectory')
$target = Join-Path $PSScriptRoot 'bin\Release\panel\GiftGenie.exe'
$shortcut = Join-Path $desktop 'Gift Genie Launcher.lnk'
$sdk = Join-Path $PSScriptRoot '.dotnet\dotnet.exe'
if (!(Test-Path $sdk)) { $sdk = (Get-Command dotnet.exe).Source }
if (!(& $sdk --list-runtimes | Select-String '^Microsoft.WindowsDesktop.App 10\.')) {
    throw 'Install the .NET 10 SDK and Desktop Runtime or place the Windows SDK under tools\launcher\.dotnet.'
}
if (Get-Process GiftGenie -ErrorAction SilentlyContinue | Where-Object Path -eq $target) {
    throw 'Close the Gift Genie panel before publishing.'
}
Push-Location $PSScriptRoot
try {
    & $sdk publish -o bin/Release/panel -c Release --disable-build-servers
    if ($LASTEXITCODE -ne 0) { throw 'Release publish failed.' }
    $link = (New-Object -ComObject WScript.Shell).CreateShortcut($shortcut)
    if ((Test-Path $shortcut) -and $link.TargetPath -ne $target) { throw 'Shortcut name already in use.' }
    $link.TargetPath = $target
    $link.WorkingDirectory = $root
    $link.Arguments = ''
    $link.Description = 'Gift Genie USB Development Console'
    $link.Save()
    Write-Output $shortcut
} finally { Pop-Location }
