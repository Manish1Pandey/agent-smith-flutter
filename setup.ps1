# Sets up AgentMaster on Windows. The course runs learners' code with limits that only Linux and macOS have,
# so this file makes a small Linux inside Windows (WSL, from Microsoft), only for the course, and runs setup.sh there.
# To remove everything again: wsl --unregister AgentMaster
param([switch]$Start, [switch]$NoStart)
$ErrorActionPreference = 'Continue'
$env:WSL_UTF8 = '1'
$Name = 'AgentMaster'; $User = 'learner'; $Here = $PSScriptRoot
$LogFile = Join-Path $Here 'setup-windows.log'; $Asked = Join-Path $Here '.asked-restart'

function Say($text) { Write-Host $text; Add-Content -Path $LogFile -Value "$(Get-Date -Format s)  $text" -ErrorAction SilentlyContinue }
function Quit($text) { Say "`n$text"; exit 1 }

# Runs wsl and keeps its words and its end in $script:Said and $script:Code
function Wsl-Run {
    $script:Said = (& wsl.exe @args 2>&1 | Out-String) -replace "`0", ''
    $script:Code = $LASTEXITCODE
    Add-Content -Path $LogFile -Value "wsl $args  -> $script:Code`n$script:Said" -ErrorAction SilentlyContinue
    return $script:Code -eq 0
}
function Has-Linux { [void](Wsl-Run --list --quiet); return ($script:Said -split "\r?\n" | ForEach-Object { $_.Trim() }) -contains $Name }
function Linux-Works { return (Wsl-Run -d $Name -u root --exec /bin/true) }
function Is-Admin { return ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator) }

# One command with administrator rights. Windows asks the person first.
function As-Admin($file, $words) {
    try {
        if (Is-Admin) { $p = Start-Process $file -ArgumentList $words -Wait -PassThru } else { $p = Start-Process $file -ArgumentList $words -Verb RunAs -Wait -PassThru }
        Say "   $file $words -> $($p.ExitCode)"
        return $p.ExitCode
    } catch { Quit "Windows needs your permission for this step. Run setup.cmd again and answer Yes." }
}
function After-Restart {
    $again = "cmd.exe /c `"`"$(Join-Path $Here 'setup.cmd')`"`""
    New-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\RunOnce' -Name 'AgentMasterSetup' -Value $again -PropertyType String -Force | Out-Null
    New-Item -ItemType File -Path $Asked -Force | Out-Null
    Say "`nWindows must restart once to turn on its Linux part. Save your work and restart. The setup goes on by itself after you sign in."
    [void](Read-Host 'Press Enter to close this window')
    exit 0
}
# Whether Windows was restarted since this setup asked for it. Asking twice for the same thing would never end.
function Was-Restarted { return (Test-Path $Asked) -and ((Get-CimInstance Win32_OperatingSystem).LastBootUpTime -gt (Get-Item $Asked -Force).LastWriteTime) }

# A restart of WSL ends every Linux on this computer. Others are ended only when the person says yes.
function Restart-Wsl {
    [void](Wsl-Run --terminate $Name)
    if (May-Stop) { [void](Wsl-Run --shutdown) }
}
function May-Stop {
    [void](Wsl-Run --list --running --quiet)
    if ($script:Code -ne 0) { return $true }  # none runs
    $others = @($script:Said -split "\r?\n" | ForEach-Object { $_.Trim() } | Where-Object { $_ -and $_ -ne $Name })
    if (-not $others.Count) { return $true }
    Say "   These other Linux systems run now and would be stopped: $($others -join ', '). Save your work in them first."
    if ((Read-Host '   Stop them now? Type yes or no') -in 'yes', 'y') { return $true }
    Quit 'Nothing was stopped. Close your other Linux systems when it suits you, and then run setup.cmd again.'
}

if ($Start) {
    if ((Has-Linux) -and (Wsl-Run -d $Name -u $User --exec test -f "/home/$User/AgentMaster/tools/setup.py")) {
        & wsl.exe -d $Name -u $User --cd "/home/$User/AgentMaster" --exec sh ./start.sh
        exit $LASTEXITCODE
    }
    Say 'The setup is not finished yet. It goes on now.'
}

Say 'AgentMaster setup for Windows.'
if ([Environment]::OSVersion.Version.Build -lt 19041) { Quit 'This Windows is too old. The course needs Windows 10 version 2004 or newer, or Windows 11. Open Settings, Windows Update.' }
$free = (Get-PSDrive -Name $env:SystemDrive.Substring(0, 1)).Free / 1GB
if (-not (Has-Linux) -and $free -lt 30) { Quit ('The course with its models needs about 30 GB of free space, and there are {0:N0} GB. Free some space and run setup.cmd again.' -f $free) }

# 1. The Linux part of Windows
if (-not (Wsl-Run --version) -and -not (Wsl-Run --status)) {
    Say "`nTurning on the Linux part of Windows. Windows asks for your permission."
    $code = if (Get-Command wsl.exe -ErrorAction SilentlyContinue) { As-Admin 'wsl.exe' '--install --no-distribution' } else { 1 }
    if ($code -ne 0) {
        Say '   That did not work. Repair: turn on its two parts one by one.'
        [void](As-Admin 'dism.exe' '/online /enable-feature /featurename:Microsoft-Windows-Subsystem-Linux /all /norestart')
        [void](As-Admin 'dism.exe' '/online /enable-feature /featurename:VirtualMachinePlatform /all /norestart')
    }
    After-Restart
}

# 2. A Linux only for the course
if (-not (Has-Linux)) {
    $memory = (Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB
    $settings = Join-Path $env:USERPROFILE '.wslconfig'
    [void](Wsl-Run --list --quiet)
    if ($memory -gt 14 -and $memory -lt 22 -and -not (Test-Path $settings) -and -not $script:Said.Trim()) {
        # Windows gives Linux only half of the memory, and the tutor's model needs a little more
        Set-Content -Path $settings -Value "[wsl2]`nmemory=12GB" -Encoding ascii
        [void](Wsl-Run --shutdown)
        Say "   Linux may use up to 12 GB of memory while the course runs ($settings)."
    }
    $ways = @(
        @('install the newest version of WSL', { }),
        @('update WSL', { if (May-Stop) { [void](Wsl-Run --update) } }),
        @('update WSL from the web instead of the store', { if (May-Stop) { [void](Wsl-Run --update --web-download) } }),
        @('restart WSL', { Restart-Wsl }))
    Say "`nInstalling a small Linux for the course ..."
    foreach ($way in $ways) {
        if ($way[0] -ne $ways[0][0]) { Say "   That did not work: $(("$problem".Trim() -split "\r?\n")[-1])`n   Repair: $($way[0])."; & $way[1] }
        foreach ($from in @(@('--web-download'), @())) {
            if (Has-Linux) { break }
            $worked = Wsl-Run --install --distribution Ubuntu --name $Name --no-launch @from
            $problem = $script:Said
            if ($worked -and -not (Has-Linux) -and -not (Was-Restarted)) { After-Restart }  # WSL turned on a part of Windows first
            if ($problem -match 'HCS_E_HYPERV_NOT_INSTALLED|0x80370102|virtuali[sz]ation') {
                if (Was-Restarted) { Quit "This computer does not let Windows run Linux. Turn on virtualization (Intel VT-x or AMD-V, also called SVM) in the BIOS settings of the computer, and run setup.cmd again." }
                [void](As-Admin 'dism.exe' '/online /enable-feature /featurename:VirtualMachinePlatform /all /norestart')
                After-Restart
            }
            if (Has-Linux) { break }
        }
        if ((Has-Linux) -and (Linux-Works)) { break }
    }
    if (-not (Has-Linux)) { Quit "The Linux for the course could not be installed. WSL says:`n$($problem.Trim())`nDetails: $LogFile" }
}
if (-not (Linux-Works)) {
    Say '   The Linux does not start. Repair: restart WSL.'
    Restart-Wsl
    if (-not (Linux-Works)) { Quit "The Linux for the course does not start. WSL says:`n$($script:Said.Trim())`nDetails: $LogFile" }
}

# 3. The course goes into that Linux. Progress, models and trained models that are there already stay.
Say "`nCopying the course ..."
$account = "id $User >/dev/null 2>&1 || useradd -m -s /bin/bash $User"
$copy = 'set -e; new=$(mktemp -d); tar -cf - --exclude=./.venv --exclude=./.setup --exclude=./data --exclude=./models --exclude=./.git . | tar -xf - -C "$new"; ' +
    'find "$new" -name "*.sh" -exec sed -i "s/\r$//" {} +; test -f "$new/tools/setup.py"; mkdir -p ~/AgentMaster; cd "$new"; for x in * .[!.]*; do [ -e "$x" ] || continue; rm -rf ~/AgentMaster/"$x"; cp -R "$x" ~/AgentMaster/; done; rm -rf "$new"'
# base64, so that no quote is lost on the way from Windows to Linux
function In-Linux($who, $text, $where) {
    $code = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($text))
    return (Wsl-Run -d $Name -u $who --cd $where --exec sh -c "echo $code | base64 -d | sh")
}
if (-not (In-Linux 'root' $account '/')) { Quit "The user for the course could not be made: $($script:Said.Trim())" }
if (-not (In-Linux $User $copy $Here)) { Quit "The course could not be copied into Linux: $($script:Said.Trim())`nMove the AgentMaster folder to your Documents folder and run setup.cmd again." }

# 4. The same setup as on Linux and macOS
$words = @('-d', $Name, '-u', $User, '--cd', "/home/$User/AgentMaster", '--exec', 'sh', './setup.sh')
if ($NoStart) { $words += '--no-start' }
& wsl.exe @words
$code = $LASTEXITCODE
if ($code -eq 0 -or $code -eq 130) { Remove-Item $Asked -Force -ErrorAction SilentlyContinue; exit 0 }
exit $code
