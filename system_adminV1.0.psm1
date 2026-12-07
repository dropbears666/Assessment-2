

# Log file used by the module


$ModuleLogPath = "C:\ICTNWK428_Assessment2\logs.txt"



# Function to write to logs.txt


function Write-Log {
    param (
        [Parameter(Mandatory = $true)]
        [string]$Task,

        [System.Management.Automation.Runspaces.PSSession]$Session,

        [ValidateSet("SUCCESS", "ERROR")]
        [string]$Status = "SUCCESS"
    )

    $DateTime = Get-Date -Format "dd/MM/yyyy HH:mm:ss"
    $LogEntry = "$DateTime - $Status - $Task"

    try {
        if ($Session -and $Session.State -eq "Opened") {
            Invoke-Command -Session $Session -ScriptBlock {
                param ($Entry)
                New-Item -Path "C:\ICTNWK428_Assessment2" -ItemType Directory -Force | Out-Null
                Add-Content -Path "C:\ICTNWK428_Assessment2\logs.txt" -Value $Entry -ErrorAction Stop
            } -ArgumentList $LogEntry -ErrorAction Stop
        }
        else {
            New-Item -Path "C:\ICTNWK428_Assessment2" -ItemType Directory -Force | Out-Null
            Add-Content -Path $ModuleLogPath -Value $LogEntry -ErrorAction Stop
        }
    }
    catch {
        Write-Host "Unable to write to log file: $($_.Exception.Message)" -ForegroundColor Red
    }
}



# Function to connect to a computer in the domain


function Connect-ToComputer {
    param (
        [Parameter(Mandatory = $true)]
        [string]$ComputerName
    )

    $Session = $null

    try {
        Write-Host "=== CONNECTING TO COMPUTER ===" -ForegroundColor Cyan
        $Credential = Get-Credential -Message "Enter domain credentials"

        if (-not $Credential) {
            throw "Credentials were not provided."
        }

        $Session = New-PSSession -ComputerName $ComputerName -Credential $Credential -ErrorAction Stop
        Write-Host "Connected to $ComputerName successfully."
        Write-Log -Task "Connected to computer $ComputerName" -Session $Session
        return $Session
    }
    catch {
        Write-Host "Unable to connect to $ComputerName : $($_.Exception.Message)" -ForegroundColor Red
        Write-Log -Task "Unable to connect to computer $ComputerName : $($_.Exception.Message)" -Status "ERROR"
        if ($Session) { Remove-PSSession -Session $Session -ErrorAction SilentlyContinue }
        return $null
    }
}



# Function to test the connection to a computer


function Test-Server {
    param (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.Runspaces.PSSession]$Session
    )

    try {
        $ComputerName = Invoke-Command -Session $Session -ScriptBlock { hostname } -ErrorAction Stop
        Write-Host "Server connection test successful: $ComputerName"
        Write-Log -Task "Server connection test successful on $ComputerName" -Session $Session
        return $true
    }
    catch {
        Write-Host "Server connection test failed: $($_.Exception.Message)" -ForegroundColor Red
        Write-Log -Task "Server connection test failed: $($_.Exception.Message)" -Session $Session -Status "ERROR"
        return $false
    }
}



# Function to promote Server1 to a Domain Controller


function Promote-ToDomainController {
    param (
        [Parameter(Mandatory = $true)]
        [string]$ServerIP
    )

    $Session = $null

    try {
        Write-Log -Task "Started Domain Controller promotion check"
        $Credential = Get-Credential -UserName "BMMICKSANDMACKS\Administrator" -Message "Enter Server Administrator credentials"
        if (-not $Credential) { throw "Administrator credentials were not provided." }

        Write-Host "Connecting to Server1..."
        $Session = New-PSSession -ComputerName "Server1" -Credential $Credential -Authentication Kerberos -ErrorAction Stop
        Write-Host "Connected to Server1 successfully."

        $IsDomainController = Invoke-Command -Session $Session -ScriptBlock {
            Get-Service NTDS -ErrorAction SilentlyContinue
        } -ErrorAction Stop

        if ($IsDomainController) {
            Write-Host "Server1 is already a Domain Controller."
            Write-Log -Task "Server1 is already a Domain Controller" -Session $Session
            return $true
        }

        $ADDSFeature = Invoke-Command -Session $Session -ScriptBlock {
            Get-WindowsFeature AD-Domain-Services
        } -ErrorAction Stop

        if ($ADDSFeature.InstallState -eq "Installed") {
            Write-Host "Active Directory Domain Services is already installed."
            Write-Log -Task "Active Directory Domain Services was already installed" -Session $Session
        }
        else {
            Invoke-Command -Session $Session -ScriptBlock {
                Install-WindowsFeature AD-Domain-Services -IncludeManagementTools -ErrorAction Stop
            } -ErrorAction Stop
            Write-Log -Task "Installed Active Directory Domain Services" -Session $Session
        }

        $DSRMPassword = Read-Host "Enter the DSRM password" -AsSecureString
        if (-not $DSRMPassword) { throw "A DSRM password was not provided." }

        Invoke-Command -Session $Session -ScriptBlock {
            param ($Password)
            Install-ADDSForest -DomainName "BMmicksandmacks.local" -InstallDNS `
                -SafeModeAdministratorPassword $Password -NoRebootOnCompletion -Force -ErrorAction Stop
        } -ArgumentList $DSRMPassword -ErrorAction Stop

        Write-Host "Domain Controller promotion completed. A restart is required."
        Write-Log -Task "Promoted Server1 to a Domain Controller" -Session $Session
        return $true
    }
    catch {
        Write-Host "Domain Controller promotion failed: $($_.Exception.Message)" -ForegroundColor Red
        Write-Log -Task "Domain Controller promotion failed: $($_.Exception.Message)" -Session $Session -Status "ERROR"
        return $false
    }
    finally {
        if ($Session -and $Session.State -eq "Opened") { Remove-PSSession -Session $Session }
    }
}



# Function to create Organisational Units from a CSV file


function New-OrganisationalUnit {
    param (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.Runspaces.PSSession]$Session,
        [Parameter(Mandatory = $true)]
        [string]$CSVPath
    )

    try {
        $OUList = Import-Csv -Path $CSVPath -Delimiter "`t" -ErrorAction Stop
        foreach ($OU in $OUList) {
            $OUName = $OU.OUName
            $Result = Invoke-Command -Session $Session -ScriptBlock {
                param ($Name)
                Import-Module ActiveDirectory -ErrorAction Stop
                $ExistingOU = Get-ADOrganizationalUnit -Filter "Name -eq '$Name'" -ErrorAction Stop
                if ($ExistingOU) { return "Organisational Unit already exists: $Name" }
                New-ADOrganizationalUnit -Name $Name -ProtectedFromAccidentalDeletion $false -ErrorAction Stop
                return "Created Organisational Unit: $Name"
            } -ArgumentList $OUName -ErrorAction Stop
            Write-Host $Result
            Write-Log -Task $Result -Session $Session
        }
        return $true
    }
    catch {
        Write-Host "Unable to create Organisational Units: $($_.Exception.Message)" -ForegroundColor Red
        Write-Log -Task "Organisational Unit creation failed: $($_.Exception.Message)" -Session $Session -Status "ERROR"
        return $false
    }
}


# Function to create users from a CSV file


function New-DomainUsers {
    param (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.Runspaces.PSSession]$Session,
        [Parameter(Mandatory = $true)]
        [string]$CSVPath
    )

    try {
        $UserList = Import-Csv -Path $CSVPath -Delimiter "`t" -ErrorAction Stop
        $Password = Read-Host "Enter the initial password for the new users" -AsSecureString
        if (-not $Password) { throw "An initial password was not provided." }

        foreach ($User in $UserList) {
            $Result = Invoke-Command -Session $Session -ScriptBlock {
                param ($UserRecord, $UserPassword)
                Import-Module ActiveDirectory -ErrorAction Stop
                $Domain = Get-ADDomain -ErrorAction Stop
                $UserName = $UserRecord.SamAccountName
                $OUName = $UserRecord.OUName
                $OUPath = "OU=$OUName,$($Domain.DistinguishedName)"
                $ExistingOU = Get-ADOrganizationalUnit -Identity $OUPath -ErrorAction SilentlyContinue

                if (-not $ExistingOU) { throw "OU not found: $OUName" }
                $ExistingUser = Get-ADUser -Filter "SamAccountName -eq '$UserName'" -ErrorAction Stop
                if ($ExistingUser) { return "User already exists: $UserName" }

                New-ADUser -Name "$($UserRecord.GivenName) $($UserRecord.Surname)" `
                    -SamAccountName $UserName `
                    -UserPrincipalName "$UserName@$($Domain.DNSRoot)" `
                    -GivenName $UserRecord.GivenName -Surname $UserRecord.Surname `
                    -Description $UserRecord.Description -Path $OUPath `
                    -AccountPassword $UserPassword -Enabled $true `
                    -ChangePasswordAtLogon $true -ErrorAction Stop
                return "Created user: $UserName in $OUName"
            } -ArgumentList $User, $Password -ErrorAction Stop

            Write-Host $Result
            Write-Log -Task $Result -Session $Session
        }
        return $true
    }
    catch {
        Write-Host "Unable to create domain users: $($_.Exception.Message)" -ForegroundColor Red
        Write-Log -Task "Domain user creation failed: $($_.Exception.Message)" -Session $Session -Status "ERROR"
        return $false
    }
}




# Function to join a computer to the domain


function Join-ComputerToDomain {

    $ComputerIP = Read-Host "Enter the computer IP address"
    $LocalCred = Get-Credential -Message "Enter local computer credentials (COMPUTERNAME\username)"
    $DomainCred = Get-Credential -UserName "BMMICKSANDMACKS\Administrator" -Message "Enter domain Administrator password"
    $DomainName = "BMmicksandmacks.local"

    try {
        if (-not $LocalCred -or -not $DomainCred) {
            throw "Required credentials were not provided."
        }

        $CurrentDomain = Invoke-Command -ComputerName $ComputerIP `
            -Credential $LocalCred -Authentication Negotiate `
            -ScriptBlock { (Get-CimInstance Win32_ComputerSystem).Domain } `
            -ErrorAction Stop

        if ($CurrentDomain -eq $DomainName) {
            Write-Host "Computer is already joined to the domain."
            Write-Log -Task "$ComputerIP is already joined to $DomainName"
            return $true
        }

        Write-Host "Connecting to $ComputerIP..."

        $ComputerName = Invoke-Command -ComputerName $ComputerIP `
            -Credential $LocalCred -Authentication Negotiate `
            -ScriptBlock { hostname } -ErrorAction Stop

        Write-Host "Connected to $ComputerName successfully."

        $JoinResult = Invoke-Command -ComputerName $ComputerIP `
            -Credential $LocalCred -Authentication Negotiate `
            -ScriptBlock {
                param ($DomainCredential, $Domain)
                Add-Computer -DomainName $Domain -Credential $DomainCredential -PassThru -ErrorAction Stop
            } -ArgumentList $DomainCred, $DomainName -ErrorAction Stop

        if ($JoinResult.HasSucceeded) {
            Write-Log -Task "$ComputerName successfully joined $DomainName"
            Write-Host "$ComputerName successfully joined $DomainName"
            Write-Host "Restarting $ComputerName..."

            Invoke-Command -ComputerName $ComputerIP `
                -Credential $LocalCred -Authentication Negotiate `
                -ScriptBlock { Restart-Computer -Force } -ErrorAction Stop

            Write-Log -Task "$ComputerName restart requested after domain join"
            return $true
        }

        throw "The domain join was not successful."
    }
    catch {
        Write-Host "Domain join failed: $($_.Exception.Message)" -ForegroundColor Red
        Write-Log -Task "Domain join failed for $ComputerIP : $($_.Exception.Message)" -Status "ERROR"
        return $false
    }
}



# Function to configure the DHCP service


function Configure-DHCP {
    $ScopeID = "10.1.1.0"
    $StartRange = "10.1.1.10"
    $EndRange = "10.1.1.50"
    $SubnetMask = "255.255.255.0"
    $ServerIP = "10.1.1.2"
    $DomainName = "BMmicksandmacks.local"

    try {
        Write-Host "Checking DHCP Server role..."
        $DHCPFeature = Get-WindowsFeature DHCP -ErrorAction Stop
        if ($DHCPFeature.InstallState -ne "Installed") {
            Install-WindowsFeature DHCP -IncludeManagementTools -ErrorAction Stop | Out-Null
            Write-Log -Task "Installed DHCP Server role"
        }
        else {
            Write-Host "DHCP Server role is already installed."
            Write-Log -Task "DHCP Server role was already installed"
        }

        Import-Module DhcpServer -ErrorAction Stop
        Set-Service DHCPServer -StartupType Automatic -ErrorAction Stop
        Start-Service DHCPServer -ErrorAction Stop

        $ExistingScope = Get-DhcpServerv4Scope -ErrorAction Stop | Where-Object { $_.ScopeId -eq $ScopeID }
        if ($ExistingScope) {
            if ($ExistingScope.SubnetMask.ToString() -ne $SubnetMask) {
                throw "The existing DHCP scope has an incorrect subnet mask."
            }
            Set-DhcpServerv4Scope -ScopeId $ScopeID -StartRange $StartRange -EndRange $EndRange -State Active -ErrorAction Stop
            Write-Host "The required DHCP scope already exists. Its settings have been checked and updated."
            Write-Log -Task "DHCP scope $ScopeID already existed and was checked/updated"
        }
        else {
            Add-DhcpServerv4Scope -Name "Assessment DHCP Scope" -StartRange $StartRange -EndRange $EndRange -SubnetMask $SubnetMask -State Active -ErrorAction Stop | Out-Null
            Write-Log -Task "Created DHCP scope $ScopeID"
        }

        Set-DhcpServerv4OptionValue -ScopeId $ScopeID -DnsServer $ServerIP -DnsDomain $DomainName -ErrorAction Stop
        $AuthorisedServer = Get-DhcpServerInDC -ErrorAction Stop | Where-Object { $_.IPAddress -eq $ServerIP }
        if (-not $AuthorisedServer) {
            Add-DhcpServerInDC -DnsName "Server1.$DomainName" -IPAddress $ServerIP -ErrorAction Stop | Out-Null
            Write-Log -Task "Authorised DHCP Server1 in Active Directory"
        }
        else {
            Write-Host "DHCP Server is already authorised."
            Write-Log -Task "DHCP Server1 was already authorised in Active Directory"
        }

        Write-Host "DHCP configuration completed."
        Get-DhcpServerv4Scope -ScopeId $ScopeID | Format-List ScopeId, StartRange, EndRange, SubnetMask, State
        Write-Host "Current DHCP DNS settings:"
        Get-DhcpServerv4OptionValue -ScopeId $ScopeID
        Write-Log -Task "DHCP configuration completed and checked"
        return $true
    }
    catch {
        Write-Host "DHCP configuration failed: $($_.Exception.Message)" -ForegroundColor Red
        Write-Log -Task "DHCP configuration failed: $($_.Exception.Message)" -Status "ERROR"
        return $false
    }
}



# Function to check the top ten System errors


function Get-TopTenErrors {
    param (
        [Parameter(Mandatory = $true)]
        [string]$ComputerIP
    )

    $LogFolder = "C:\myLogs"
    $LogFile = "C:\myLogs\toptenerrors.txt"

    try {
        $Credential = Get-Credential -Message "Enter credentials for the target computer"
        if (-not $Credential) { throw "Target computer credentials were not provided." }
        if (-not (Test-Path $LogFolder)) { New-Item -Path $LogFolder -ItemType Directory -Force | Out-Null }

        Write-Host "Checking System errors on $ComputerIP..."
        $Events = Invoke-Command -ComputerName $ComputerIP -Credential $Credential -Authentication Negotiate -ScriptBlock {
            Get-WinEvent -FilterHashtable @{ LogName = "System"; Level = 2 } -MaxEvents 10 -ErrorAction SilentlyContinue |
                Select-Object TimeCreated, Id, ProviderName, LevelDisplayName, Message
        } -ErrorAction Stop

        if ($Events) {
            $Events | Format-List TimeCreated, Id, ProviderName, LevelDisplayName, Message | Out-File -FilePath $LogFile -Encoding utf8 -Width 300
            Write-Host "The top ten System errors have been saved."
            Write-Log -Task "Retrieved System error events from $ComputerIP"
        }
        else {
            "No System errors were found on $ComputerIP." | Out-File -FilePath $LogFile -Encoding utf8
            Write-Host "No System errors were found on $ComputerIP."
            Write-Log -Task "No System error events were found on $ComputerIP"
        }
        Write-Host "Results saved to $LogFile"
        Get-Content $LogFile
        return $true
    }
    catch {
        Write-Host "Unable to retrieve System errors: $($_.Exception.Message)" -ForegroundColor Red
        Write-Log -Task "Retrieving System errors from $ComputerIP failed: $($_.Exception.Message)" -Status "ERROR"
        return $false
    }
}



# Function to schedule a daily Disk Cleanup task


function Register-DiskCleanup {
    param (
        [string]$ComputerIP = "localhost"
    )

    try {
        $SetupTask = {
            $ExistingTask = Get-ScheduledTask -TaskName "Daily Disk Cleanup" -ErrorAction SilentlyContinue
            if ($ExistingTask) { return "Daily Disk Cleanup task is already registered." }

            $Action = New-ScheduledTaskAction -Execute "cleanmgr.exe" -Argument "/sagerun:1"
            $Trigger = New-ScheduledTaskTrigger -Daily -At "6:00AM"
            $Principal = New-ScheduledTaskPrincipal -UserId "SYSTEM" -LogonType ServiceAccount -RunLevel Highest
            $Task = New-ScheduledTask -Action $Action -Trigger $Trigger -Principal $Principal
            Register-ScheduledTask -TaskName "Daily Disk Cleanup" -InputObject $Task -ErrorAction Stop | Out-Null
            return "Daily Disk Cleanup task registered successfully."
        }

        if ($ComputerIP -eq "localhost") {
            $Result = & $SetupTask
        }
        else {
            $Credential = Get-Credential -Message "Enter credentials for the target computer"
            if (-not $Credential) { throw "Target computer credentials were not provided." }
            $Result = Invoke-Command -ComputerName $ComputerIP -Credential $Credential -Authentication Negotiate -ScriptBlock $SetupTask -ErrorAction Stop
        }

        Write-Host $Result
        Write-Log -Task "$Result Target: $ComputerIP"
        return $true
    }
    catch {
        Write-Host "Unable to register Disk Cleanup task: $($_.Exception.Message)" -ForegroundColor Red
        Write-Log -Task "Disk Cleanup task setup failed on $ComputerIP : $($_.Exception.Message)" -Status "ERROR"
        return $false
    }
}



# Function to map the shared network drive



function Map-SharedDrive {
    try {
        $SharePath = "\\Server1\mickandmacks_share"
        $ExistingDrive = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='S:'" -ErrorAction Stop

        if ($ExistingDrive) {
            if ($ExistingDrive.ProviderName -eq $SharePath) {
                Write-Host "Drive S: is already mapped to the correct shared folder."
                Write-Log -Task "Drive S: was already mapped to $SharePath"
                return $true
            }
            throw "Drive S: is already mapped to a different location: $($ExistingDrive.ProviderName)"
        }

        net use S: $SharePath /persistent:yes
        if ($LASTEXITCODE -ne 0) { throw "The net use command could not map drive S:." }

        Write-Host "Shared drive S: mapped successfully."
        Write-Log -Task "Mapped shared drive S: to $SharePath"
        return $true
    }
    catch {
        Write-Host "Unable to map shared drive: $($_.Exception.Message)" -ForegroundColor Red
        Write-Log -Task "Mapping shared drive S: failed: $($_.Exception.Message)" -Status "ERROR"
        return $false
    }
}












# Export the functions
Export-ModuleMember -Function Connect-ToComputer,
                              Write-Log,
                              Test-Server,
                              Promote-ToDomainController,
                              New-OrganisationalUnit,
                              New-DomainUsers,
                              Join-ComputerToDomain,
                              Configure-DHCP,
                              Get-TopTenErrors,
                              Register-DiskCleanup,
                              Map-SharedDrive
                           