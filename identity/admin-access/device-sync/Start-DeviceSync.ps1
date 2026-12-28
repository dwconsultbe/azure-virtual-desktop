<#
.SYNOPSIS
    Enables and starts the Device-Sync scheduled task once after the Entra join, so the
    Entra device gets its 'hostnames' attribute.

.DESCRIPTION
    In a host pool with a session host configuration, the AVD agent joins the VM to
    Entra ID after the first boot. Right after that join, the scheduled task
    \Microsoft\Windows\Workplace Join\Device-Sync is disabled. Windows only enables it at
    a later boot, so the 'hostnames' attribute of the Entra device stays empty until the
    host restarts. Without it, Bastion with Entra ID and RDP with Entra authentication
    fail with AADSTS293004 ("The target-device identifier in the request ... was not
    found in the tenant").

    Deploy as an Intune platform script (system context, 64-bit). Intune runs it once
    per device and retries it when it exits with a non-zero code.

.NOTES
    Exit 0 = task ran successfully. Exit 1 = device not joined yet, task missing or task
    failed (Intune retries the script).
    Log: C:\ProgramData\Microsoft\IntuneManagementExtension\Logs\Start-DeviceSync.log

    Source: https://github.com/dwconsultbe/azure-virtual-desktop (MIT License)
#>

$ErrorActionPreference = 'Stop'

$TaskPath = '\Microsoft\Windows\Workplace Join\'
$TaskName = 'Device-Sync'
$TimeoutS = 120
$LogFile  = Join-Path $env:ProgramData 'Microsoft\IntuneManagementExtension\Logs\Start-DeviceSync.log'

function Write-Log {
    param([string]$Message)
    $line = '{0:yyyy-MM-dd HH:mm:ss} {1}' -f (Get-Date), $Message
    Add-Content -Path $LogFile -Value $line
    Write-Output $line
}

try {
    # 1. Only continue when the device is Entra joined.
    # Full path: dsregcmd.exe only exists in the 64-bit System32. A 32-bit host sees it via Sysnative.
    $dsregcmd = Join-Path $env:WINDIR 'Sysnative\dsregcmd.exe'
    if (-not (Test-Path $dsregcmd)) { $dsregcmd = Join-Path $env:WINDIR 'System32\dsregcmd.exe' }
    $joined = $null -ne (& $dsregcmd /status | Select-String 'AzureAdJoined\s*:\s*YES')
    if (-not $joined) {
        Write-Log 'Device is not Entra joined yet. Exit 1 so Intune retries later.'
        exit 1
    }

    # 2. Enable the task when needed, then start it.
    $task = Get-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction SilentlyContinue
    if (-not $task) {
        Write-Log "Task $TaskPath$TaskName not found."
        exit 1
    }

    if ($task.State -eq 'Disabled') {
        Enable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName | Out-Null
        Write-Log "Enabled $TaskPath$TaskName (was disabled)."
    }

    $started = Get-Date
    Start-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName
    Write-Log "Started $TaskPath$TaskName."

    # 3. Wait until the task has finished.
    do {
        Start-Sleep -Seconds 5
        $info  = Get-ScheduledTaskInfo -TaskPath $TaskPath -TaskName $TaskName
        $state = (Get-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName).State
    } while ($state -eq 'Running' -and ((Get-Date) - $started).TotalSeconds -lt $TimeoutS)

    $result = '0x{0:X}' -f $info.LastTaskResult
    Write-Log "Task state: $state. Last run: $($info.LastRunTime). Result: $result."

    if ($info.LastRunTime -lt $started.AddSeconds(-5) -or $info.LastTaskResult -ne 0) {
        Write-Log 'Task did not complete successfully. Exit 1 so Intune retries later.'
        exit 1
    }

    # 4. Log the device registration events of this run (250/251 = attribute update).
    $events = Get-WinEvent -FilterHashtable @{
        LogName   = 'Microsoft-Windows-User Device Registration/Admin'
        Id        = 250, 251, 256
        StartTime = $started
    } -ErrorAction SilentlyContinue
    foreach ($e in $events) {
        Write-Log ("Event {0}: {1}" -f $e.Id, ($e.Message -split "`n")[0].Trim())
    }

    exit 0
}
catch {
    Write-Log "Error: $($_.Exception.Message)"
    exit 1
}
