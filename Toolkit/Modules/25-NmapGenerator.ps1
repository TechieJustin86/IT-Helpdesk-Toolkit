# Modules\25-NmapGenerator.ps1
# Category: Network Scanning
# Loaded by HelpdeskToolkit.ps1 (dot-sourced). Do not run directly.
#
# Builds nmap command lines and explains every flag it used. These tools do NOT run a
# scan: they print the command and copy it to the clipboard, so the person running it
# chooses when and where. nmap itself does not need to be installed to build a command;
# NMAP-04 reports whether it is and can install it.

# nmap.exe, or $null. Get-Command finds it when the installer added it to PATH; the
# default install directory is checked too, because the PATH entry is only added when
# the installer's "Register Nmap Path" option is left on, and an elevated session
# started before the install does not see the new PATH either.
function Get-NmapPath {
    $cmd = Get-Command nmap.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    foreach ($dir in $env:ProgramFiles, ${env:ProgramFiles(x86)}) {
        if (-not $dir) { continue }
        $candidate = Join-Path $dir 'Nmap\nmap.exe'
        if (Test-Path -LiteralPath $candidate) { return $candidate }
    }
    return $null
}

# Asks for the scan target and rejects anything that would not survive being pasted into
# a shell. The generated command is meant to be copied and run by hand, so a target
# carrying &, |, ; or a quote would run as a second command on the operator's machine.
function Read-NmapTarget {
    $target = "$(Read-Host '  Target: IP, name, range (10.0.0.1-50) or CIDR (10.0.0.0/24)')".Trim()
    if (-not $target) { return $null }
    # Allow-list rather than block-list: letters, digits and . : - _ / , cover names, IPv4/IPv6,
    # ranges and CIDR. A space separates several targets. Anything else (% ^ ! * ? ~ # @ and
    # the shell metacharacters) is refused, because a pasted line would expand or chain it.
    if ($target -notmatch '^[A-Za-z0-9._:/,\s-]+$') {
        Write-Err 'A target can contain only letters, digits and . : - _ / , (and spaces between several targets). Characters such as & | ; < > ` $ % quotes or brackets would run as a second command when the line is pasted into a terminal.'
        return $null
    }
    # A word starting with "-" would be read by nmap as an option, e.g. "10.0.0.1 --script=brute"
    if ($target -split '\s+' | Where-Object { $_ -like '-*' }) { Write-Err 'A target cannot start with "-" - nmap would read it as an option.'; return $null }
    return $target
}

# One generated command: the line itself, what each flag does, and the reminder that
# scanning needs permission. Nothing here runs nmap.
function Show-NmapCommand {
    param(
        [Parameter(Mandatory)][string]$Title,
        [Parameter(Mandatory)][string]$Target,
        [string[]]$Arguments = @(),
        # One [pscustomobject]@{ Flag = '-sV'; Means = '...' } per flag, in command order
        [object[]]$Explain = @(),
        [string]$Note
    )
    $command = (@('nmap') + @($Arguments | Where-Object { $_ }) + $Target) -join ' '

    Write-Section $Title
    Write-Host ''
    Write-Host "  $command" -ForegroundColor Cyan
    Write-Host ''

    if (@($Explain).Count) {
        Write-Section 'What each part does'
        # Column as wide as the longest flag, so --script=a,b,c does not run into its description
        $width = [Math]::Max(22, (@($Explain) | ForEach-Object { "$($_.Flag)".Length } | Measure-Object -Maximum).Maximum + 2)
        foreach ($item in $Explain) { Write-Host ("    {0,-$width} {1}" -f $item.Flag, $item.Means) }
        Write-Host ''
    }

    if ($Note) { Write-Warn $Note }

    try { Set-Clipboard -Value $command; Write-Ok 'Command copied to the clipboard.' }
    catch { Write-Info 'Could not reach the clipboard - copy the line above by hand.' }

    if (-not (Get-NmapPath)) {
        Write-Info 'nmap is not installed on this PC, so the command has to be run somewhere that has it. NMAP-04 reports the status and can install it.'
    }

    Write-Info 'Scan only networks and hosts you are responsible for, or have written permission to test. Port scanning equipment you do not own can breach acceptable-use policy and local law, and intrusive scans can disrupt the service they touch.'
    Write-Log "nmap command generated: $command"
}

Add-Tool -Id 'NMAP-01' -Category 'Network Scanning' -Name 'Basic scan builder' -Description 'Pick a common scan - host discovery, quick ports, full ports, service versions, OS - and get the nmap command' -Action {
    # Why holds hashtables, not @('flag','meaning') pairs: PowerShell's @() does not wrap a
    # lone array, so @(@('-sn','...')) is two strings rather than one pair, and only the
    # entries that happen to have two flags would have survived.
    $presets = @(
        @{ Name = 'Host discovery only (no port scan)'; Args = @('-sn');
           Why = @(@{ Flag = '-sn'; Means = 'Ping sweep only: report which hosts answer, scan no ports' }) },
        @{ Name = 'Quick scan (100 most common ports)'; Args = @('-F');
           Why = @(@{ Flag = '-F'; Means = 'Fast mode: only the 100 most common ports' }) },
        @{ Name = 'Default scan (1000 most common ports)'; Args = @(); Why = @() },
        @{ Name = 'All 65535 TCP ports'; Args = @('-p-');
           Why = @(@{ Flag = '-p-'; Means = 'Every TCP port, 1-65535 (slow: minutes to hours per host)' }) },
        @{ Name = 'Service and version detection'; Args = @('-sV');
           Why = @(@{ Flag = '-sV'; Means = 'Ask each open port what software and version it is running' }) },
        @{ Name = 'Operating system detection'; Args = @('-O');
           Why = @(@{ Flag = '-O'; Means = 'Guess the OS from the network stack (needs Administrator and Npcap)' }) },
        @{ Name = 'Service, OS, scripts and traceroute (aggressive)'; Args = @('-A');
           Why = @(@{ Flag = '-A'; Means = 'Everything at once: -sV, -O, default scripts and traceroute. Loud and slow' }) },
        @{ Name = 'Top 20 UDP ports'; Args = @('-sU', '--top-ports', '20');
           Why = @(@{ Flag = '-sU'; Means = 'Scan UDP instead of TCP (needs Administrator; slow by nature)' },
                   @{ Flag = '--top-ports 20'; Means = 'Only the 20 most common UDP ports' }) },
        @{ Name = 'Skip host discovery (host blocks ping)'; Args = @('-Pn');
           Why = @(@{ Flag = '-Pn'; Means = 'Assume the host is up and scan it even if it does not answer ping' }) },
        @{ Name = 'Open ports only, no DNS lookups'; Args = @('--open', '-n');
           Why = @(@{ Flag = '--open'; Means = 'List only ports that are open, hiding closed and filtered' },
                   @{ Flag = '-n'; Means = 'Do not resolve names: faster, and nothing is asked of DNS' }) }
    )
    $choice = Select-FromList $presets { $_.Name } 'Scan'
    if (-not $choice) { return }

    $target = Read-NmapTarget
    if (-not $target) { return }

    $explain = @(foreach ($item in @($choice.Why)) { [pscustomobject]@{ Flag = $item.Flag; Means = $item.Means } })
    if (-not $explain.Count) { $explain = @([pscustomobject]@{ Flag = '(no options)'; Means = 'Default scan: the 1000 most common TCP ports' }) }

    $note = $null
    if ($choice.Args -contains '-A') { $note = 'An aggressive scan is easily spotted by intrusion detection and can upset fragile devices such as printers, phones and industrial equipment.' }
    elseif ($choice.Args -contains '-p-') { $note = 'A full 65535-port scan takes a long time and generates a lot of traffic. Narrow it with -p or -F where you can.' }

    Show-NmapCommand -Title $choice.Name -Target $target -Arguments $choice.Args -Explain $explain -Note $note
}

Add-Tool -Id 'NMAP-02' -Category 'Network Scanning' -Name 'Advanced scan builder' -Description 'Build a command step by step: scan technique, port range, timing, detection, output file' -Action {
    $techniques = @(
        @{ Name = 'TCP SYN scan (-sS) - default, needs Administrator'; Flag = '-sS'; Means = 'Half-open SYN scan: fast and quiet, but needs Administrator and Npcap' },
        @{ Name = 'TCP connect scan (-sT) - works without Administrator'; Flag = '-sT'; Means = 'Complete the TCP handshake: no special rights needed, but louder and logged by the target' },
        @{ Name = 'UDP scan (-sU) - needs Administrator'; Flag = '-sU'; Means = 'Scan UDP ports: finds DNS, SNMP, DHCP and similar, but is slow' },
        @{ Name = 'TCP ACK scan (-sA) - map firewall rules'; Flag = '-sA'; Means = 'Tell filtered ports from unfiltered: shows what a firewall blocks rather than what is listening' },
        @{ Name = 'No port scan (-sn) - host discovery only'; Flag = '-sn'; Means = 'Ping sweep only: report which hosts answer, scan no ports' }
    )
    $technique = Select-FromList $techniques { $_.Name } 'Scan technique'
    if (-not $technique) { return }

    $arguments = @($technique.Flag)
    $explain = @([pscustomobject]@{ Flag = $technique.Flag; Means = $technique.Means })

    if ($technique.Flag -ne '-sn') {
        $portChoices = @(
            @{ Name = 'Default (1000 most common ports)'; Args = @();        Means = $null },
            @{ Name = 'Fast (100 most common ports)';     Args = @('-F');    Means = 'Fast mode: only the 100 most common ports' },
            @{ Name = 'All 65535 ports';                  Args = @('-p-');   Means = 'Every TCP port, 1-65535 (slow)' },
            @{ Name = 'Specific ports or range...';       Args = $null;      Means = $null }
        )
        $ports = Select-FromList $portChoices { $_.Name } 'Ports'
        if (-not $ports) { return }
        if ($null -eq $ports.Args) {
            $spec = "$(Read-Host '  Ports, e.g. 22,80,443 or 1-1024')".Trim()
            if ($spec -notmatch '^[0-9,\-]+$') { Write-Err 'Use digits, commas and hyphens only, e.g. 22,80,443 or 1-1024.'; return }
            $arguments += @('-p', $spec)
            $explain += [pscustomobject]@{ Flag = "-p $spec"; Means = "Scan only these ports: $spec" }
        } elseif ($ports.Args.Count) {
            $arguments += $ports.Args
            $explain += [pscustomobject]@{ Flag = ($ports.Args -join ' '); Means = $ports.Means }
        }
    }

    $timings = @(
        @{ Name = 'Polite (-T2) - slow, gentle on fragile devices'; Flag = '-T2'; Means = 'Slow the scan down to avoid upsetting fragile or busy equipment' },
        @{ Name = 'Normal (-T3) - nmap default';                    Flag = '';    Means = '' },
        @{ Name = 'Aggressive (-T4) - usual choice on a LAN';       Flag = '-T4'; Means = 'Faster timeouts: the normal choice on a reliable local network' },
        @{ Name = 'Insane (-T5) - fastest, least accurate';         Flag = '-T5'; Means = 'Fastest, at the cost of missed ports on anything but a fast local link' }
    )
    $timing = Select-FromList $timings { $_.Name } 'Timing'
    if (-not $timing) { return }
    if ($timing.Flag) {
        $arguments += $timing.Flag
        $explain += [pscustomobject]@{ Flag = $timing.Flag; Means = $timing.Means }
    }

    if ($technique.Flag -ne '-sn' -and (Confirm-Action 'Detect service versions on open ports (-sV)?')) {
        $arguments += '-sV'
        $explain += [pscustomobject]@{ Flag = '-sV'; Means = 'Ask each open port what software and version it is running' }
    }
    if ($technique.Flag -ne '-sn' -and (Confirm-Action 'Detect the operating system (-O)? Needs Administrator.')) {
        $arguments += '-O'
        $explain += [pscustomobject]@{ Flag = '-O'; Means = 'Guess the OS from the network stack (needs Administrator and Npcap)' }
    }
    # -sn is a discovery-only scan, so -Pn (skip discovery) would contradict it
    if ($technique.Flag -ne '-sn' -and (Confirm-Action 'Skip host discovery (-Pn)? Use this when the host blocks ping.')) {
        $arguments += '-Pn'
        $explain += [pscustomobject]@{ Flag = '-Pn'; Means = 'Assume the host is up and scan it even if it does not answer ping' }
    }
    if (Confirm-Action 'Skip DNS resolution (-n)? Faster, and asks nothing of DNS.') {
        $arguments += '-n'
        $explain += [pscustomobject]@{ Flag = '-n'; Means = 'Do not resolve names to addresses or back' }
    }
    if (Confirm-Action 'Verbose progress (-v)?') {
        $arguments += '-v'
        $explain += [pscustomobject]@{ Flag = '-v'; Means = 'Report progress and findings as they happen instead of only at the end' }
    }

    $outputs = @(
        @{ Name = 'Screen only';                        Flag = '';    Means = '' },
        @{ Name = 'Also save readable text (-oN)';       Flag = '-oN'; Means = 'Write the same output as the screen to a file' },
        @{ Name = 'Also save XML for other tools (-oX)'; Flag = '-oX'; Means = 'Write XML, which reporting and inventory tools can read' },
        @{ Name = 'Also save all three formats (-oA)';   Flag = '-oA'; Means = 'Write .nmap, .xml and .gnmap next to each other, named after the path given' }
    )
    $output = Select-FromList $outputs { $_.Name } 'Output'
    if (-not $output) { return }
    if ($output.Flag) {
        $path = "$(Read-Host '  File path for the results, without an extension')".Trim()
        if (-not $path) { Write-Err 'No path given - nothing was added.'; return }
        if ($path -match '[&|;<>`$''"%^]') { Write-Err 'That path contains a character that would break the command when pasted into a terminal.'; return }
        if ($path -match '\s') { $path = '"{0}"' -f $path }
        $arguments += @($output.Flag, $path)
        $explain += [pscustomobject]@{ Flag = "$($output.Flag) $path"; Means = $output.Means }
    }

    $target = Read-NmapTarget
    if (-not $target) { return }

    $note = $null
    if ($arguments -contains '-T5') { $note = 'Insane timing misses open ports on anything slower than a local network. Treat an empty result as inconclusive.' }
    elseif ($arguments -contains '-p-' -and $arguments -contains '-sU') { $note = 'A full UDP port scan can take many hours. Narrow it with --top-ports.' }

    Show-NmapCommand -Title 'Advanced scan' -Target $target -Arguments $arguments -Explain $explain -Note $note
}

Add-Tool -Id 'NMAP-03' -Category 'Network Scanning' -Name 'NSE script builder' -Description 'Build a scan that runs nmap Scripting Engine scripts, by category or by name, with the disruptive ones marked' -Action {
    Write-Host '  [1] Run a category of scripts'
    Write-Host '  [2] Run specific named scripts'
    $mode = Read-Host '  Choice'
    if ($mode -notin '1', '2') { return }

    $arguments = @('-sV')
    $explain = @([pscustomobject]@{ Flag = '-sV'; Means = 'Version detection, which most scripts need to decide what to run' })
    $note = $null

    if ($mode -eq '1') {
        # Safe categories first. brute, dos, exploit and intrusive can lock accounts,
        # crash services or change state on the target, which is a very different thing
        # from a port scan - they are marked so nobody runs one by accident.
        $categories = @(
            @{ Name = 'default - the standard set, same as -sC';        Value = 'default';   Risky = $false; Means = 'The scripts nmap considers safe and generally useful' },
            @{ Name = 'safe - cannot disrupt the target';               Value = 'safe';      Risky = $false; Means = 'Scripts vetted as unable to crash or change the target' },
            @{ Name = 'discovery - enumerate services and shares';      Value = 'discovery'; Risky = $false; Means = 'Ask services politely about themselves: shares, users, directories' },
            @{ Name = 'version - extra version fingerprinting';         Value = 'version';   Risky = $false; Means = 'Harder-working version detection for stubborn services' },
            @{ Name = 'vuln - check for known vulnerabilities';         Value = 'vuln';      Risky = $true;  Means = 'Test for published vulnerabilities; some checks are intrusive' },
            @{ Name = 'auth - check authentication and anonymous access'; Value = 'auth';    Risky = $true;  Means = 'Look for logins that need no password or accept defaults' },
            @{ Name = 'malware - look for signs of infection';          Value = 'malware';   Risky = $false; Means = 'Look for backdoors and malware already listening on the host' },
            @{ Name = 'brute - password guessing (CAN LOCK ACCOUNTS)';  Value = 'brute';     Risky = $true;  Means = 'Guess credentials repeatedly: locks accounts and fills security logs' },
            @{ Name = 'exploit - actively exploit (CAN BREAK THINGS)';  Value = 'exploit';   Risky = $true;  Means = 'Attempt real exploitation of a vulnerability on the target' },
            @{ Name = 'dos - test for denial of service (CAN CRASH)';   Value = 'dos';       Risky = $true;  Means = 'Deliberately try to crash or hang the service being tested' }
        )
        $category = Select-FromList $categories { $_.Name } 'Script category'
        if (-not $category) { return }
        $arguments += "--script=$($category.Value)"
        $explain += [pscustomobject]@{ Flag = "--script=$($category.Value)"; Means = $category.Means }
        if ($category.Risky) {
            $note = "The '$($category.Value)' category can change, lock out or crash what it touches. Run it only against systems you are authorised to test that way, on a maintenance window, never on production kit on a hunch."
        }
    } else {
        $scripts = @(
            @{ Name = 'http-title - page titles of web services';            Value = 'http-title' },
            @{ Name = 'ssl-cert - certificate subject, issuer and expiry';   Value = 'ssl-cert' },
            @{ Name = 'smb-os-discovery - Windows version over SMB';         Value = 'smb-os-discovery' },
            @{ Name = 'smb-enum-shares - list shared folders';               Value = 'smb-enum-shares' },
            @{ Name = 'smb2-security-mode - SMB signing requirements';       Value = 'smb2-security-mode' },
            @{ Name = 'ssh2-enum-algos - SSH ciphers on offer';              Value = 'ssh2-enum-algos' },
            @{ Name = 'rdp-ntlm-info - host and domain name over RDP';       Value = 'rdp-ntlm-info' },
            @{ Name = 'dns-service-discovery - services advertised by mDNS'; Value = 'dns-service-discovery' },
            @{ Name = 'snmp-info - SNMP system description';                 Value = 'snmp-info' },
            @{ Name = 'Type a script name or comma-separated list...';       Value = '' }
        )
        $script = Select-FromList $scripts { $_.Name } 'Script'
        if (-not $script) { return }
        $value = $script.Value
        if (-not $value) {
            $value = "$(Read-Host '  Script name(s), e.g. http-title,ssl-cert')".Trim()
            if ($value -notmatch '^[A-Za-z0-9_,\.\*-]+$') { Write-Err 'Use script names only: letters, digits, hyphens, dots, commas and *.'; return }
        }
        $arguments += "--script=$value"
        $explain += [pscustomobject]@{ Flag = "--script=$value"; Means = "Run these NSE scripts against matching open ports: $value" }
    }

    $portSpec = "$(Read-Host '  Ports to scan [leave blank for the 1000 most common]')".Trim()
    if ($portSpec) {
        if ($portSpec -notmatch '^[0-9,\-]+$') { Write-Err 'Use digits, commas and hyphens only.'; return }
        $arguments += @('-p', $portSpec)
        $explain += [pscustomobject]@{ Flag = "-p $portSpec"; Means = "Scan only these ports: $portSpec" }
    }

    $target = Read-NmapTarget
    if (-not $target) { return }

    Show-NmapCommand -Title 'NSE script scan' -Target $target -Arguments $arguments -Explain $explain -Note $note
    Write-Info 'nmap --script-help <name> explains any script in detail, and "nmap --script-updatedb" refreshes the local script database.'
}

Add-Tool -Id 'NMAP-04' -Category 'Network Scanning' -Name 'nmap status and install' -Description 'Is nmap installed on this PC, which version and where - and install it with winget if not' -Action {
    $path = Get-NmapPath
    if ($path) {
        Write-Check 'OK' 'nmap' 'Installed'
        Write-Check 'INFO' 'Location' $path
        $version = try { (& $path '--version' 2>&1 | Select-Object -First 1) } catch { $null }
        if ($version) { Write-Check 'INFO' 'Version' "$version" }
        $npcap = Get-Service npcap -ErrorAction SilentlyContinue
        if ($npcap) { Write-Check $(if ($npcap.Status -eq 'Running') { 'OK' } else { 'WARN' }) 'Npcap driver' "$($npcap.Status)" }
        else { Write-Check 'WARN' 'Npcap driver' 'Not installed - SYN (-sS), UDP (-sU) and OS detection (-O) will not work' }
        Write-Host ''
        Write-Info 'Build a command with NMAP-01 (common scans), NMAP-02 (step by step) or NMAP-03 (scripts).'
        return
    }

    Write-Check 'WARN' 'nmap' 'Not installed on this PC'
    Write-Info 'The builders still work without it: they produce a command to run wherever nmap is installed.'
    Write-Host ''

    $winget = Get-WingetPath
    if (-not $winget) { Write-Err 'winget is not available either (App Installer from the Microsoft Store). Install nmap from https://nmap.org/download.html'; return }
    Write-Info 'nmap is published on winget by the Nmap Project as "Insecure.Nmap". It installs the Npcap driver as well, which needs Administrator.'
    if (-not (Confirm-Action 'Install nmap now with winget? (accepts the package licence agreement)')) { return }
    $code = Invoke-External $winget 'install --id Insecure.Nmap -e --accept-source-agreements --accept-package-agreements'
    if ($code -eq 0) {
        Write-Ok 'nmap installed.'
        Write-Info 'Restart the toolkit so it picks up the new PATH entry, then run NMAP-04 again to confirm.'
        Write-Log 'nmap installed via winget'
    } else {
        Write-Warn "winget finished with exit code $code. The Npcap part of the install needs Administrator and asks for confirmation in its own window."
    }
}

Add-Tool -Id 'NMAP-05' -Category 'Network Scanning' -Name 'Which scan answers which question' -Description 'Reference: the usual helpdesk questions and the nmap command that answers each one' -Action {
    Write-Section 'Common questions and the scan that answers them'
    $rows = @(
        [pscustomobject]@{ Question = 'Which devices are on this subnet?';          Command = 'nmap -sn 10.0.0.0/24' }
        [pscustomobject]@{ Question = 'Is this host up, when it ignores ping?';      Command = 'nmap -Pn -F <host>' }
        [pscustomobject]@{ Question = 'Which ports are open on this server?';        Command = 'nmap --open -F <host>' }
        [pscustomobject]@{ Question = 'What software is behind this open port?';     Command = 'nmap -sV -p 443 <host>' }
        [pscustomobject]@{ Question = 'Why can clients not reach this service?';     Command = 'nmap -sV -Pn -p <port> <host>' }
        [pscustomobject]@{ Question = 'Is the firewall blocking, or nothing listening?'; Command = 'nmap -sA -p <port> <host>' }
        [pscustomobject]@{ Question = 'What is this unknown device on the network?'; Command = 'nmap -A <host>' }
        [pscustomobject]@{ Question = 'Which Windows version is this host?';         Command = 'nmap -p 445 --script smb-os-discovery <host>' }
        [pscustomobject]@{ Question = 'Which shares does this file server offer?';   Command = 'nmap -p 445 --script smb-enum-shares <host>' }
        [pscustomobject]@{ Question = 'When does this certificate expire?';          Command = 'nmap -p 443 --script ssl-cert <host>' }
        [pscustomobject]@{ Question = 'Is a rogue DHCP or DNS server running?';      Command = 'nmap -sU -p 53,67 --open 10.0.0.0/24' }
        [pscustomobject]@{ Question = 'Is this printer reachable on its usual ports?'; Command = 'nmap -p 9100,515,631 <host>' }
    )
    $rows | Format-Table -AutoSize -Wrap | Out-Host

    Write-Section 'Reading the results'
    Write-Check 'INFO' 'open' 'Something is listening and accepted the connection'
    Write-Check 'INFO' 'closed' 'The host answered, but nothing is listening on that port'
    Write-Check 'INFO' 'filtered' 'No answer at all: a firewall is dropping the probe, so this is inconclusive'
    Write-Check 'INFO' 'unfiltered' 'The port is reachable but nmap cannot tell whether it is open (-sA only)'
    Write-Host ''
    Write-Info 'Toolkit equivalents that need no nmap: NET-15 sweeps the local subnet, NET-06 tests one TCP port, NET-10 lists what is listening on this PC, and RMT-01 checks the management ports of one remote PC.'
    Write-Info 'Scan only networks and hosts you are responsible for, or have written permission to test.'
}
