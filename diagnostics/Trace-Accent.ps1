# Read-only accent / launch tracing. Run in Windows PowerShell 5.1.
# Ctrl+C stops recording. Only the CSV output file is written.
param(
    [string]$OutputPath = (Join-Path $env:TEMP 'ttb-accent-trace.csv'),
    [ValidateRange(100,5000)][int]$IntervalMs = 250
)

$ErrorActionPreference = 'Stop'
if (Test-Path -LiteralPath $OutputPath) {
    throw "Output already exists: $OutputPath. Choose a new -OutputPath."
}

$accentKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
$dwmKey = 'HKCU:\Software\Microsoft\Windows\DWM'
$personalizeKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$desktopKey = 'HKCU:\Control Panel\Desktop'

function Read-Key($Path) {
    Get-ItemProperty -LiteralPath $Path -ErrorAction SilentlyContinue
}
function Hex-Dword($Value) {
    if ($null -ne $Value) { '{0:X8}' -f $Value }
}
function Process-Ids($Name) {
    ((Get-Process -Name $Name -ErrorAction SilentlyContinue).Id | Sort-Object) -join ';'
}

$ui = $null
try {
    $ui = [Windows.UI.ViewManagement.UISettings, Windows.UI.ViewManagement, ContentType=WindowsRuntime]::new()
    $accentType = [Windows.UI.ViewManagement.UIColorType, Windows.UI.ViewManagement, ContentType=WindowsRuntime]::Accent
} catch {
    Write-Warning 'UISettings unavailable; registry tracing will continue.'
}

$build = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$previous = $null
Write-Host "Recording changes to $OutputPath. Ctrl+C to stop."
while ($true) {
    $accent = Read-Key $accentKey
    $dwm = Read-Key $dwmKey
    $theme = Read-Key $personalizeKey
    $desktop = Read-Key $desktopKey
    $color = $null
    if ($null -ne $ui) {
        try {
            $c = $ui.GetColorValue($accentType)
            $color = '#{0:X2}{1:X2}{2:X2}' -f $c.R, $c.G, $c.B
        } catch {}
    }
    $state = [ordered]@{
        Build = "$($build.CurrentBuildNumber).$($build.UBR)"
        ExplorerPids = Process-Ids 'explorer'
        TranslucentTBPids = Process-Ids 'TranslucentTB'
        SystemAccent = $color
        AccentColorMenu = Hex-Dword $accent.AccentColorMenu
        StartColorMenu = Hex-Dword $accent.StartColorMenu
        AccentPalette = if ($accent.AccentPalette) { [BitConverter]::ToString($accent.AccentPalette) }
        DwmAccentColor = Hex-Dword $dwm.AccentColor
        ColorizationColor = Hex-Dword $dwm.ColorizationColor
        AutoColorization = $desktop.AutoColorization
        TaskbarColorPrevalence = $theme.ColorPrevalence
        WindowColorPrevalence = $dwm.ColorPrevalence
        SystemUsesLightTheme = $theme.SystemUsesLightTheme
        AppsUseLightTheme = $theme.AppsUseLightTheme
    }
    $signature = ConvertTo-Json -InputObject $state -Compress
    if ($signature -ne $previous) {
        $record = [ordered]@{ Time = (Get-Date).ToString('o') }
        foreach ($key in $state.Keys) { $record[$key] = $state[$key] }
        [pscustomobject]$record | Export-Csv -LiteralPath $OutputPath -Append -NoTypeInformation
        Write-Host "$($record.Time) | Accent $color | TTB $($state.TranslucentTBPids) | Explorer $($state.ExplorerPids)"
        $previous = $signature
    }
    Start-Sleep -Milliseconds $IntervalMs
}
