

# Function to connect to a computer in the domain
function Connect-ToComputer {
    param (
        [Parameter(Mandatory = $true)]
        [string]$ComputerName
    )

    Write-Host "=== CONNECTING TO COMPUTER ===" -ForegroundColor Cyan

    # Ask for domain administrator credentials
    $cred = Get-Credential -Message "Enter domain credentials"

    # Create a PowerShell remote session
    $session = New-PSSession -ComputerName $ComputerName -Credential $cred

    return $session
}

#___________________________________________________________________________________




# Function to write log to logs.txt on Server1
function Write-Log {
    param (
        [Parameter(Mandatory = $true)]
        [string]$Task,

        [Parameter(Mandatory = $true)]
        [System.Management.Automation.Runspaces.PSSession]$Session,

        [ValidateSet("SUCCESS", "ERROR")]
        [string]$Status = "SUCCESS"
    )

    $DateTime = Get-Date -Format "dd/MM/yyyy HH:mm:ss"
    $LogEntry = "$DateTime - $Status - $Task"

    try {
        Invoke-Command -Session $Session -ScriptBlock {
            param ($Entry)

            New-Item -Path "C:\ICTNWK428_Assessment2" -ItemType Directory -Force |
                Out-Null

            Add-Content -Path "C:\ICTNWK428_Assessment2\logs.txt" -Value $Entry
        } -ArgumentList $LogEntry -ErrorAction Stop
    }
    catch {
        Write-Host "Unable to write to log file: $($_.Exception.Message)" -ForegroundColor Red
    }
}

#___________________________________________________________________________________



# Function to test the connection to a computer
function Test-Server {
    param (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.Runspaces.PSSession]$Session
    )

    Invoke-Command -Session $Session -ScriptBlock {
        Write-Host "Server connection test successful"
        hostname
        Get-Date
    }
}


#___________________________________________________________________________________



# Function to promote Server1 to a Domain Controller
function Promote-ToDomainController {
    param (
        [Parameter(Mandatory = $true)]
        [string]$ServerIP
    )

    # Ask for Server Administrator credentials
    $cred = Get-Credential -Message "Enter Server Administrator credentials"

    # Connect to Server1
    $session = New-PSSession -ComputerName $ServerIP -Credential $cred

    try {
        # Check whether Server1 is already a Domain Controller
        $isDomainController = Invoke-Command -Session $session -ScriptBlock {
            Get-Service NTDS -ErrorAction SilentlyContinue
        }

        if ($isDomainController) {
            Write-Host "Server1 is already a Domain Controller"
            return
        }

        # Ask for the DSRM password
        $dsrmPassword = Read-Host "Enter the DSRM password" -AsSecureString

        # Install Active Directory Domain Services
        $result = Invoke-Command -Session $session -ScriptBlock {
            Install-WindowsFeature AD-Domain-Services -IncludeManagementTools
        } -ErrorAction Stop

        # Check whether installation succeeded
        if ($result.Success) {
            Write-Host "Active Directory Domain Services installed successfully"

            # Record the installation in the log file
            Write-Log -Task "Installed Active Directory Domain Services" -Session $session

            # Promote Server1 to a Domain Controller
            Invoke-Command -Session $session -ScriptBlock {
                param ($Password)

                Install-ADDSForest `
                    -DomainName "BMmicksandmacks.local" `
                    -InstallDNS `
                    -SafeModeAdministratorPassword $Password `
                    -Force
            } -ArgumentList $dsrmPassword
        }
        else {
            Write-Host "Active Directory Domain Services installation failed"
        }
    }
    finally {
        # Close the remote session if it is still available
        if ($session.State -eq "Opened") {
            Remove-PSSession -Session $session
        }
    }
}


#___________________________________________________________________________________



# Function to create Organisational Units from a CSV file
function New-OrganisationalUnit {
    param (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.Runspaces.PSSession]$Session,

        [Parameter(Mandatory = $true)]
        [string]$CSVPath
    )

    # Read the CSV file
    $OUList = Import-Csv -Path $CSVPath -Delimiter "`t"

    # Create each OU on Server1
    Invoke-Command -Session $Session -ScriptBlock {
        param ($OrganisationalUnits)

        Import-Module ActiveDirectory

        foreach ($OU in $OrganisationalUnits) {
            $OUName = $OU.OUName

            # Check whether the OU already exists
            $ExistingOU = Get-ADOrganizationalUnit -Filter "Name -eq '$OUName'"

            if ($ExistingOU) {
                Write-Host "OU already exists: $OUName"
            }
            else {
                New-ADOrganizationalUnit -Name $OUName -ProtectedFromAccidentalDeletion $false
                Write-Host "Created OU: $OUName"
            }
        }
    } -ArgumentList (,$OUList)
}


#___________________________________________________________________________________


# Function to create users from a CSV file
function New-DomainUsers {
    param (
        [Parameter(Mandatory = $true)]
        [System.Management.Automation.Runspaces.PSSession]$Session,

        [Parameter(Mandatory = $true)]
        [string]$CSVPath
    )

    # Read the CSV file
    $UserList = Import-Csv -Path $CSVPath -Delimiter "`t"

    # Ask for an initial password for the new users
    $Password = Read-Host "Enter the initial password for the new users" -AsSecureString

    # Create each user on Server1
    foreach ($User in $UserList) {

        Invoke-Command -Session $Session -ScriptBlock {
            param ($User, $UserPassword)

            Import-Module ActiveDirectory

            # Get the domain details
            $Domain = Get-ADDomain
            $DomainDN = $Domain.DistinguishedName
            $DomainName = $Domain.DNSRoot

            $UserName = $User.SamAccountName
            $OUName = $User.OUName

            # Find the OU for the user
            $OUPath = "OU=$OUName,$DomainDN"
            $ExistingOU = Get-ADOrganizationalUnit -Identity $OUPath -ErrorAction SilentlyContinue

            if (-not $ExistingOU) {
                Write-Host "OU not found: $OUName"
            }
            else {
                # Check whether the user already exists
                $ExistingUser = Get-ADUser -Filter "SamAccountName -eq '$UserName'"

                if ($ExistingUser) {
                    Write-Host "User already exists: $UserName"
                }
                else {
                    # Create the new user
                    New-ADUser `
                        -Name "$($User.GivenName) $($User.Surname)" `
                        -SamAccountName $UserName `
                        -UserPrincipalName "$UserName@$DomainName" `
                        -GivenName $User.GivenName `
                        -Surname $User.Surname `
                        -Description $User.Description `
                        -Path $OUPath `
                        -AccountPassword $UserPassword `
                        -Enabled $true `
                        -ChangePasswordAtLogon $true

                    Write-Host "Created user: $UserName in $OUName"
                }
            }
        } -ArgumentList $User, $Password
    }
}


#___________________________________________________________________________________



# Function to promote Server1 to a Domain Controller
function Promote-ToDomainController {

    param (
        [Parameter(Mandatory = $true)]
        [string]$ServerIP
    )

    $Session = $null

    # Ask for Server Administrator credentials
    $Credential = Get-Credential -UserName "BMMICKSANDMACKS\Administrator" -Message "Enter Server Administrator credentials"

    try {
        # Connect to Server1
        Write-Host "Connecting to Server1..."

        $Session = New-PSSession -ComputerName "Server1" `
            -Credential $Credential `
            -Authentication Kerberos `
            -ErrorAction Stop

        Write-Host "Connected to Server1 successfully."

        # Check whether Server1 is already a Domain Controller
        $IsDomainController = Invoke-Command -Session $Session -ScriptBlock {
            Get-Service NTDS -ErrorAction SilentlyContinue
        } -ErrorAction Stop

        if ($IsDomainController) {
            Write-Host "Server1 is already a Domain Controller."
            Write-Log -Task "Checked Domain Controller status - Server1 is already a Domain Controller" -Session $Session
            return $true
        }

        # Ask for the DSRM password
        $DSRMPassword = Read-Host "Enter the DSRM password" -AsSecureString

        # Install Active Directory Domain Services
        Write-Host "Installing Active Directory Domain Services..."

        $Result = Invoke-Command -Session $Session -ScriptBlock {
            Install-WindowsFeature AD-Domain-Services -IncludeManagementTools -ErrorAction Stop
        } -ErrorAction Stop

        if ($Result.Success) {

            Write-Host "Active Directory Domain Services installed successfully."

            # Promote Server1 to a Domain Controller
            Invoke-Command -Session $Session -ScriptBlock {
                param ($Password)

                Install-ADDSForest `
                    -DomainName "BMmicksandmacks.local" `
                    -InstallDNS `
                    -SafeModeAdministratorPassword $Password `
                    -Force `
                    -ErrorAction Stop

            } -ArgumentList $DSRMPassword -ErrorAction Stop

            Write-Log -Task "Promoted Server1 to a Domain Controller" -Session $Session
            Write-Host "Domain Controller promotion started successfully."

            return $true
        }
        else {
            throw "Active Directory Domain Services installation failed."
        }
    }
    catch {
        Write-Host ""
        Write-Host "Domain Controller promotion failed: $($_.Exception.Message)" -ForegroundColor Red

        if ($Session -and $Session.State -eq "Opened") {
            Write-Log -Task "Domain Controller promotion failed: $($_.Exception.Message)" -Session $Session -Status "ERROR"
        }
        else {
            $DateTime = Get-Date -Format "dd/MM/yyyy HH:mm:ss"
            $LogEntry = "$DateTime - ERROR - Domain Controller promotion failed: $($_.Exception.Message)"
            Add-Content -Path "C:\ICTNWK428_Assessment2\logs.txt" -Value $LogEntry
        }

        return $false
    }
    finally {
        # Close the remote session
        if ($Session -and $Session.State -eq "Opened") {
            Remove-PSSession -Session $Session
        }
    }
}



#___________________________________________________________________________________


# Function to configure the DHCP service
function Configure-DHCP {

    # Set the DHCP network details
    $ScopeID = "10.1.1.0"
    $StartRange = "10.1.1.10"
    $EndRange = "10.1.1.50"
    $SubnetMask = "255.255.255.0"
    $ServerIP = "10.1.1.2"
    $DomainName = "BMmicksandmacks.local"

    try {
        # Check whether the DHCP role is installed
        Write-Host "Checking DHCP Server role..."

        $DHCPFeature = Get-WindowsFeature DHCP

        if ($DHCPFeature.InstallState -ne "Installed") {
            Write-Host "Installing DHCP Server role..."

            Install-WindowsFeature DHCP -IncludeManagementTools -ErrorAction Stop
        }
        else {
            Write-Host "DHCP Server role is already installed."
        }

        # Load the DHCP module
        Import-Module DhcpServer -ErrorAction Stop

        # Configure and start the DHCP service
        Set-Service DHCPServer -StartupType Automatic
        Start-Service DHCPServer -ErrorAction Stop

        # Display current DHCP scopes
        Write-Host ""
        Write-Host "Checking existing DHCP scopes..."

        $Scopes = Get-DhcpServerv4Scope

        if ($Scopes) {
            $Scopes | Format-Table ScopeId, StartRange, EndRange, SubnetMask, State
        }
        else {
            Write-Host "No existing DHCP scopes were found."
        }

        # Check whether the required scope already exists
        $ExistingScope = Get-DhcpServerv4Scope |
            Where-Object { $_.ScopeId -eq $ScopeID }

        if ($ExistingScope) {
            Write-Host ""
            Write-Host "The required DHCP scope already exists."

            # Check that the existing subnet mask is correct
            if ($ExistingScope.SubnetMask.ToString() -ne $SubnetMask) {
                throw "The existing scope has an incorrect subnet mask. Remove and recreate the scope before continuing."
            }

            # Update the existing DHCP scope
            Set-DhcpServerv4Scope -ScopeId $ScopeID `
                -StartRange $StartRange `
                -EndRange $EndRange `
                -State Active `
                -ErrorAction Stop
        }
        else {
            Write-Host ""
            Write-Host "Creating the DHCP scope..."

            # Create the DHCP scope
            Add-DhcpServerv4Scope -Name "Assessment DHCP Scope" `
                -StartRange $StartRange `
                -EndRange $EndRange `
                -SubnetMask $SubnetMask `
                -State Active `
                -ErrorAction Stop
        }

        # Configure DNS settings for DHCP clients
        Set-DhcpServerv4OptionValue -ScopeId $ScopeID `
            -DnsServer $ServerIP `
            -DnsDomain $DomainName `
            -ErrorAction Stop

        # Check whether Server1 is authorised in Active Directory
        $AuthorisedServer = Get-DhcpServerInDC |
            Where-Object { $_.IPAddress -eq $ServerIP }

        if (-not $AuthorisedServer) {
            Write-Host "Authorising DHCP Server in Active Directory..."

            Add-DhcpServerInDC -DnsName "Server1.$DomainName" `
                -IPAddress $ServerIP `
                -ErrorAction Stop
        }
        else {
            Write-Host "DHCP Server is already authorised."
        }

        # Display the final DHCP scope settings
        Write-Host ""
        Write-Host "DHCP configuration completed."

        Get-DhcpServerv4Scope -ScopeId $ScopeID |
            Format-List ScopeId, StartRange, EndRange, SubnetMask, State

        # Display the DHCP DNS settings
        Write-Host ""
        Write-Host "Current DHCP DNS settings:"

        Get-DhcpServerv4OptionValue -ScopeId $ScopeID

        Write-Host ""
        Write-Host "DHCP configuration check completed."

    }
    catch {
        Write-Host ""
        Write-Host "DHCP configuration failed: $($_.Exception.Message)"
    }
}

#___________________________________________________________________________________


# Function to check the top ten System errors
function Get-TopTenErrors {

    param (
        [Parameter(Mandatory = $true)]
        [string]$ComputerIP
    )

    # Set the output file location
    $LogFolder = "C:\myLogs"
    $LogFile = "C:\myLogs\toptenerrors.txt"


# Ask for credentials for the target computer
$Credential = Get-Credential -Message "Enter credentials for the target computer"

    try {
        # Create the log folder if it does not exist
        if (-not (Test-Path $LogFolder)) {
            New-Item -Path $LogFolder -ItemType Directory -Force | Out-Null
        }

        # Connect to the target computer and get the latest ten System errors
        Write-Host "Checking System errors on $ComputerIP..."

        $Events = Invoke-Command -ComputerName $ComputerIP `
            -Credential $Credential `
            -Authentication Negotiate `
            -ScriptBlock {
                Get-WinEvent -FilterHashtable @{
                    LogName = "System"
                    Level = 2
                } -MaxEvents 10 |
                Select-Object TimeCreated, Id, ProviderName, LevelDisplayName, Message
            } -ErrorAction Stop

        # Save the results to the text file
        if ($Events) {
            $Events |
                Format-List TimeCreated, Id, ProviderName, LevelDisplayName, Message |
                Out-File -FilePath $LogFile -Encoding utf8 -Width 300

            Write-Host "The top ten System errors have been saved."
        }
        else {
            "No System errors were found on $ComputerIP." |
                Out-File -FilePath $LogFile -Encoding utf8

            Write-Host "No System errors were found."
        }

        # Display the saved results
        Write-Host ""
        Write-Host "Results saved to $LogFile"

        Get-Content $LogFile

    }
    catch {
        Write-Host ""
        Write-Host "Unable to retrieve System errors: $($_.Exception.Message)"
    }
}


#___________________________________________________________________________________


# Function to schedule a daily Disk Cleanup task
function Register-DiskCleanup {

    param (
        [string]$ComputerIP = "localhost"
    )

    try {
        # Create the scheduled task on the target computer
        $SetupTask = {

            # Create the scheduled task action
            $Action = New-ScheduledTaskAction `
                -Execute "cleanmgr.exe" `
                -Argument "/sagerun:1"

            # Set the task to run every day at 6am
            $Trigger = New-ScheduledTaskTrigger -Daily -At "6:00AM"

            # Set the task to run with highest privileges
            $Principal = New-ScheduledTaskPrincipal `
                -UserId "SYSTEM" `
                -LogonType ServiceAccount `
                -RunLevel Highest

            # Create the scheduled task
            $Task = New-ScheduledTask `
                -Action $Action `
                -Trigger $Trigger `
                -Principal $Principal

            # Register the scheduled task
            Register-ScheduledTask `
                -TaskName "Daily Disk Cleanup" `
                -InputObject $Task `
                -Force `
                -ErrorAction Stop
        }

        if ($ComputerIP -eq "localhost") {

            Write-Host "Setting up Disk Cleanup on localhost..."
            & $SetupTask
        }
        else {

            Write-Host "Setting up Disk Cleanup on $ComputerIP..."

            # Ask for credentials for the target computer
            $Credential = Get-Credential -Message "Enter credentials for the target computer"

            # Run the setup on the remote computer
            Invoke-Command -ComputerName $ComputerIP `
                -Credential $Credential `
                -Authentication Negotiate `
                -ScriptBlock $SetupTask `
                -ErrorAction Stop
        }

        Write-Host "Daily Disk Cleanup task registered successfully."
        Write-Host "The task is scheduled to run every day at 6:00 AM."
    }
    catch {
        Write-Host "Unable to register Disk Cleanup task: $($_.Exception.Message)"
    }
}


#___________________________________________________________________________________



# Function to map the shared network drive
function Map-SharedDrive {

    try {
        # Set the shared folder path
        $SharePath = "\\Server1\mickandmacks_share"

        # Check whether S: is already mapped
        $ExistingDrive = net use S: 2>$null

        if ($LASTEXITCODE -eq 0) {
            Write-Host "Drive S: is already mapped."
        }
        else {
            # Map the shared folder as drive S:
            net use S: $SharePath /persistent:yes

            if ($LASTEXITCODE -eq 0) {
                Write-Host "Shared drive S: mapped successfully."
            }
            else {
                Write-Host "Unable to map shared drive S:."
            }
        }
    }
    catch {
        Write-Host "Unable to map shared drive: $($_.Exception.Message)"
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









