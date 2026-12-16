# Open MX Haptics: plays an app's pattern when that app shows a Windows
# notification. For apps that have no hooks of their own.
#
# Only the sending app's identity is looked at. The title and text of a
# notification are never read, kept or written anywhere.
#
# Runs hidden while at least one app is switched on in the settings window, and
# ends by itself once the list is empty, the list file is gone or this script
# has been replaced by a newer one.
param([Parameter(Mandatory)][string]$Exe)

$ErrorActionPreference = 'Stop'
$configPath = [IO.Path]::ChangeExtension($Exe, 'notify.json')
$scriptStamp = (Get-Item $PSCommandPath).LastWriteTimeUtc

$created = $false
$mutex = New-Object Threading.Mutex($true, 'OpenMXHapticsNotifyWatch', [ref]$created)
if (-not $created) { exit 0 }

Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.UI.Notifications.Management.UserNotificationListener, Windows.UI.Notifications, ContentType = WindowsRuntime]
$null = [Windows.UI.Notifications.NotificationKinds, Windows.UI.Notifications, ContentType = WindowsRuntime]
$asTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
  $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and
  $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
} | Select-Object -First 1
$listType = [System.Collections.Generic.IReadOnlyList[Windows.UI.Notifications.UserNotification]]

function Get-Toasts {
  $operation = $listener.GetNotificationsAsync([Windows.UI.Notifications.NotificationKinds]::Toast)
  $task = $asTask.MakeGenericMethod($listType).Invoke($null, @($operation))
  if (-not $task.Wait(5000)) { throw 'The notification list did not arrive in time.' }
  $task.Result
}

function Read-Apps {
  $saved = [IO.File]::ReadAllText($configPath) | ConvertFrom-Json
  $patterns = @{}
  foreach ($app in @($saved.apps)) {
    if (-not $app.id -or $app.on -eq $false) { continue }
    # Anything but waveform names falls back to the built-in notify pattern.
    $pattern = [string]$app.pattern
    $patterns[[string]$app.id] = if ($pattern -match '^[a-z0-9_]+(,[a-z0-9_]+){0,7}$') { $pattern } else { 'notify' }
  }
  $patterns
}

try {
  $listener = [Windows.UI.Notifications.Management.UserNotificationListener]::Current
  if ("$($listener.GetAccessStatus())" -ne 'Allowed') { exit 1 }

  $apps = $null
  $configStamp = $null
  $seen = $null
  while ($true) {
    if (-not (Test-Path $configPath)) { break }
    if ((Get-Item $PSCommandPath -ErrorAction SilentlyContinue).LastWriteTimeUtc -ne $scriptStamp) { break }
    $stamp = (Get-Item $configPath).LastWriteTimeUtc
    if ($stamp -ne $configStamp) {
      # A list caught half written is read again on the next pass.
      try { $apps = Read-Apps; $configStamp = $stamp } catch { }
    }
    if ($null -ne $apps -and $apps.Count -eq 0) { break }

    try {
      $current = New-Object 'System.Collections.Generic.HashSet[uint32]'
      $play = New-Object 'System.Collections.Generic.List[string]'
      foreach ($toast in Get-Toasts) {
        [void]$current.Add($toast.Id)
        # Whatever was already waiting when the watch began is not news.
        if ($null -eq $seen -or $seen.Contains($toast.Id)) { continue }
        $id = try { [string]$toast.AppInfo.AppUserModelId } catch { '' }
        if ($apps -and $id -and $apps.ContainsKey($id) -and -not $play.Contains($apps[$id])) {
          $play.Add($apps[$id])
        }
      }
      $seen = $current
      foreach ($pattern in $play) { & $Exe --hook $pattern *> $null; Start-Sleep -Milliseconds 250 }
    } catch { }
    Start-Sleep -Milliseconds 1000
  }
} finally {
  $mutex.ReleaseMutex()
}
