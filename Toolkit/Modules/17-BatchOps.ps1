# Modules\17-BatchOps.ps1
# Category: Batch Operations
# Loaded by HelpdeskToolkit.ps1 (dot-sourced). Do not run directly.

Add-Tool -Id 'BATCH-01' -Category 'Batch Operations' -Name 'Bulk restart PCs' -Description 'Schedule simultaneous restarts on multiple PCs with custom countdown message and delay time (in minutes)' -Admin -Action {
    Write-Section 'Bulk PC Restart'

    $computers = Read-Host '  Enter computer names (comma-separated or read from file)'
    $minutes = Read-Host '  Minutes until restart [5]'
    if (-not $minutes) { $minutes = 5 }
    $message = Read-Host '  Message to show users [Empty]'
    if (-not $message) { $message = 'Your computer will restart in ' + $minutes + ' minutes' }

    if ($minutes -notmatch '^\d+$') { $minutes = 5 }
    # Every name is checked first: each one lands on a shutdown.exe command line
    $computerList = Get-ValidHostList $computers
    if ($null -eq $computerList) { return }
    if (-not $computerList.Count) { Write-Info 'No computers entered.'; return }
    $seconds = [int]$minutes * 60
    $message = $message.Replace('"', "'")

    if (-not (Confirm-DestructiveAction -Action "Restart $($computerList.Count) computer(s) in $minutes minute(s)" -Target ($computerList -join ', '))) { return }
    Write-Info "Scheduling restart on $($computerList.Count) computer(s)..."
    Write-Host ''

    # Win32Shutdown flag 1 is a shutdown (not a restart) and takes no timeout, so use shutdown.exe like RMT-07
    foreach ($computer in $computerList) {
        try {
            Write-Info "Contacting $computer..."
            $code = Invoke-External 'shutdown.exe' "/m \\$computer /r /f /t $seconds /c `"$message`""
            if ($code -eq 0) { Write-Ok "$computer - Restart scheduled for $minutes minutes" }
            else { Write-Err "$computer - shutdown.exe returned $code (access denied or PC unreachable?)" }
        } catch {
            Write-Err "$computer - Failed: $_"
        }
    }
}

Add-Tool -Id 'BATCH-02' -Category 'Batch Operations' -Name 'Network inventory scan' -Description 'Discover all active PCs on your subnet: ping sweep to find online computers, resolve hostnames, export to CSV' -Action {
    Write-Section 'Network Inventory Scan'

    $subnet = Read-Host '  Enter subnet (e.g., 192.168.1.0/24 or 192.168.1)'
    $baseIP = $subnet -replace '/.*'
    $octets = $baseIP -split '\.'
    if ($octets.Count -lt 3) { Write-Err 'Enter a subnet such as 192.168.1.0/24.'; return }
    $base = [string]::Join('.', $octets[0..2])

    Write-Info "Scanning $base.0/24 (this may take 30-60 seconds)..."
    $results = @()

    # Test-Connection -TimeoutSec only exists in PowerShell 7; ping all hosts at once with the .NET class (as NET-15 does)
    $pings = 1..254 | ForEach-Object {
        $p = New-Object System.Net.NetworkInformation.Ping
        [pscustomobject]@{ IP = "$base.$_"; Task = $p.SendPingAsync("$base.$_", 1000) }
    }
    [void][Threading.Tasks.Task]::WaitAll([Threading.Tasks.Task[]]$pings.Task)

    foreach ($ping in @($pings | Where-Object { $_.Task.Result.Status -eq 'Success' })) {
        $ip = $ping.IP
        try {
            $hostname = [System.Net.Dns]::GetHostByAddress($ip).HostName
        } catch {
            $hostname = 'Unknown'
        }

        $results += [pscustomobject]@{
            IP = $ip
            Hostname = $hostname
            Status = 'Online'
        }

        Write-Host "  [OK] $ip ($hostname)" -ForegroundColor Green
    }

    Write-Host ''
    Write-Info "Found $($results.Count) active computer(s):"
    Write-Host ''
    $results | Format-Table -AutoSize | Out-Host

    if (Confirm-Action 'Save results to CSV?') {
        $file = Get-OutFile -Name "NetworkScan_$(Get-Date -Format yyyyMMdd-HHmmss).csv"
        $results | Export-Csv -Path $file -NoTypeInformation -Force
        Write-Ok "Saved to $file"
    }
}

Add-Tool -Id 'BATCH-03' -Category 'Batch Operations' -Name 'Get software inventory (multi-PC)' -Description 'Remote software audit: connect to multiple PCs, export installed apps with versions/publishers to single CSV (requires WinRM)' -Action {
    Write-Section 'Multi-PC Software Inventory'

    $computers = Read-Host '  Enter computer names (comma-separated)'
    $computerList = $computers -split ',' | ForEach-Object { $_.Trim() }

    Write-Info "Gathering software from $($computerList.Count) computer(s)..."
    $allSoftware = @()

    foreach ($computer in $computerList) {
        Write-Info "  $computer..."
        try {
            # -ErrorAction Stop, or an unreachable PC fell through to "apps" and a tick:
            # the catch never ran because the error was silenced.
            # Both uninstall hives are read; the 32-bit one was missing, so every x86 app
            # on a 64-bit PC was left out of the audit.
            $software = Invoke-Command -ComputerName $computer -ErrorAction Stop -ScriptBlock {
                Get-ItemProperty -Path 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
                                       'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
                    Where-Object { $_.DisplayName -and $_.SystemComponent -ne 1 -and -not $_.ParentKeyName } |
                    Select-Object DisplayName, DisplayVersion, Publisher
            }

            foreach ($app in $software) {
                $allSoftware += [pscustomobject]@{
                    Computer = $computer
                    Name = $app.DisplayName
                    Version = $app.DisplayVersion
                    Publisher = $app.Publisher
                }
            }
            Write-Ok "  $computer - $(@($software).Count) apps"
        } catch {
            Write-Err "  $computer - Failed: $($_.Exception.Message)"
        }
    }

    if ($allSoftware) {
        $file = Get-OutFile -Name "SoftwareInventory_$(Get-Date -Format yyyyMMdd-HHmmss).csv"
        $allSoftware | Export-Csv -Path $file -NoTypeInformation -Force
        Write-Ok "Exported $($allSoftware.Count) entries to $file"
    }
}

Add-Tool -Id 'BATCH-04' -Category 'Batch Operations' -Name 'Remote system info' -Description 'Query multiple PCs for: OS, RAM, user logged in, uptime, disk usage - bulk health check, export to CSV' -Action {
    Write-Section 'Remote System Information'

    $computers = Read-Host '  Enter computer names (comma-separated)'
    $computerList = $computers -split ',' | ForEach-Object { $_.Trim() }

    $results = @()

    foreach ($computer in $computerList) {
        Write-Info "Querying $computer..."
        try {
            $info = Get-CimInstance -ComputerName $computer -ClassName Win32_ComputerSystem -ErrorAction SilentlyContinue
            $os = Get-CimInstance -ComputerName $computer -ClassName Win32_OperatingSystem -ErrorAction SilentlyContinue
            $disk = Get-CimInstance -ComputerName $computer -ClassName Win32_LogicalDisk -Filter "DeviceID='C:'" -ErrorAction SilentlyContinue

            if ($info) {
                $diskPercent = if ($disk) { [math]::Round((($disk.Size - $disk.FreeSpace) / $disk.Size) * 100, 1) } else { 'N/A' }

                $results += [pscustomobject]@{
                    Computer = $computer
                    OS = $os.Caption
                    RAM = "$(Format-Bytes ($info.TotalPhysicalMemory))"
                    User = $info.UserName
                    Uptime = if ($os) { $os.LocalDateTime - $os.LastBootUpTime } else { 'N/A' }
                    'C: Usage' = "$diskPercent%"
                }
                Write-Ok "  $computer"
            }
        } catch {
            Write-Err "  $computer - Failed to connect"
        }
    }

    if ($results) {
        Write-Host ''
        $results | Format-Table -AutoSize | Out-Host

        if (Confirm-Action 'Save to CSV?') {
            $file = Get-OutFile -Name "SystemInfo_$(Get-Date -Format yyyyMMdd-HHmmss).csv"
            $results | Export-Csv -Path $file -NoTypeInformation -Force
            Write-Ok "Saved to $file"
        }
    }
}

Add-Tool -Id 'BATCH-05' -Category 'Batch Operations' -Name 'Apply Windows updates (multi-PC)' -Description 'Trigger Windows Update check simultaneously on multiple remote PCs - pushes them to download latest patches' -Admin -Action {
    Write-Section 'Bulk Windows Update Trigger'

    $computers = Read-Host '  Enter computer names (comma-separated)'
    $computerList = Get-ValidHostList $computers
    if ($null -eq $computerList) { return }
    if (-not $computerList.Count) { Write-Info 'No computers entered.'; return }

    # This changes state on every PC listed, so name them and ask first
    Write-Info "Targets ($($computerList.Count)): $($computerList -join ', ')"
    if (-not (Confirm-Action "Trigger a Windows Update check on $($computerList.Count) computer(s)?")) { Write-Info 'Cancelled - nothing was changed.'; return }
    Write-Log "BATCH-05: update check triggered on $($computerList -join ', ')"

    Write-Info "Triggering update check on $($computerList.Count) computer(s)..."
    Write-Host ''

    # -ErrorAction Stop, or every PC was reported as "initiated" whether it answered or not
    foreach ($computer in $computerList) {
        try {
            Write-Info "  $computer - Triggering update check..."
            Invoke-Command -ComputerName $computer -ErrorAction Stop -ScriptBlock {
                (New-Object -ComObject Microsoft.Update.AutoUpdate).DetectNow()
            }
            Write-Ok "  $computer - Update check initiated"
        } catch {
            Write-Err "  $computer - Failed: $($_.Exception.Message)"
        }
    }
}

Add-Tool -Id 'BATCH-06' -Category 'Batch Operations' -Name 'Run script on multiple PCs' -Description 'Deploy PowerShell script to multiple remote computers: provide .ps1 file path, runs on all targets, shows success/fail per PC' -Admin -Action {
    Write-Section 'Remote Script Execution'

    $computers = Read-Host '  Enter computer names (comma-separated)'
    $computerList = Get-ValidHostList $computers
    if ($null -eq $computerList) { return }
    if (-not $computerList.Count) { Write-Info 'No computers entered.'; return }

    $scriptPath = "$(Read-Host '  Path to PowerShell script')".Trim().Trim('"')
    if (-not $scriptPath) { return }
    if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) { Write-Err "Script not found: $scriptPath"; return }
    if ([IO.Path]::GetExtension($scriptPath) -ne '.ps1') { Write-Err 'Only .ps1 scripts can be sent.'; return }

    # The file is read ONCE, and the hash is of exactly those bytes: hashing and sending
    # separate reads would let the file change between the check and the run.
    $bytes = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $scriptPath).ProviderPath)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = ([BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '') } finally { $sha.Dispose() }
    $reader = New-Object IO.StreamReader((New-Object IO.MemoryStream(, $bytes)), [Text.Encoding]::UTF8, $true)
    try { $scriptContent = $reader.ReadToEnd() } finally { $reader.Dispose() }
    $scriptName = [IO.Path]::GetFileName($scriptPath)

    Write-Host ''
    Write-Warn 'This sends a script to other PCs and runs it there with your current Windows login.'
    Write-Check 'INFO' 'Script' $scriptName
    Write-Check 'INFO' 'Size' ("{0:N0} bytes, {1:N0} lines" -f $bytes.Length, @($scriptContent -split "`n").Count)
    Write-Check 'INFO' 'SHA-256' $hash
    Write-Check 'INFO' "Targets ($($computerList.Count))" ($computerList -join ', ')
    Write-Host ''
    if (-not (Confirm-DestructiveAction -Action "Run $scriptName on $($computerList.Count) computer(s)" -Target ($computerList -join ', '))) {
        Write-Info 'Cancelled - nothing was sent.'
        return
    }
    # The audit trail records this PC, not the targets, so the targets and the script's hash go in the log
    Write-Log "BATCH-06: ran $scriptName (SHA-256 $hash) on $($computerList -join ', ')"

    Write-Info "Running script on $($computerList.Count) computer(s)..."
    Write-Host ''

    # -ErrorAction Stop, or every PC was reported as "Completed" whether the script ran or not
    foreach ($computer in $computerList) {
        try {
            Write-Info "  $computer..."
            Invoke-Command -ComputerName $computer -ScriptBlock ([scriptblock]::Create($scriptContent)) -ErrorAction Stop | Out-Host
            Write-Ok "  $computer - Completed"
        } catch {
            Write-Err "  $computer - Failed: $($_.Exception.Message)"
        }
    }
}
