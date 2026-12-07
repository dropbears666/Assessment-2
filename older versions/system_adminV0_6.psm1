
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

# Function to write log to logs.txt on Server1
function Write-Log {
    param (
        [Parameter(Mandatory = $true)]
        [string]$Task,

        [Parameter(Mandatory = $true)]
        [System.Management.Automation.Runspaces.PSSession]$Session
    )

    $DateTime = Get-Date -Format "dd/MM/yyyy HH:mm:ss"
    $LogEntry = "$DateTime - $Task"

    Invoke-Command -Session $Session -ScriptBlock {
        param ($Entry)

        New-Item -Path "C:\ICTNWK428_Assessment2" -ItemType Directory -Force |
            Out-Null

        Add-Content -Path "C:\ICTNWK428_Assessment2\logs.txt" -Value $Entry
    } -ArgumentList $LogEntry
}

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

# Function to join a computer to the domain
function Join-ComputerToDomain {

    # Ask for the target computer IP address
    $ComputerIP = Read-Host "Enter the computer IP address"

    # Ask for local computer credentials
    $LocalCred = Get-Credential -Message "Enter local computer credentials (COMPUTERNAME\username)"

    # Ask for domain administrator credentials
    $DomainCred = Get-Credential -UserName "BMMICKSANDMACKS\Administrator" -Message "Enter domain Administrator password"

    # Set the domain name
    $DomainName = "BMmicksandmacks.local"

    try {
        # Connect to the target computer
        Write-Host "Connecting to $ComputerIP..."

        $ComputerName = Invoke-Command -ComputerName $ComputerIP `
            -Credential $LocalCred `
            -Authentication Negotiate `
            -ScriptBlock {
                hostname
            } -ErrorAction Stop

        Write-Host "Connected to $ComputerName successfully"

        # Join the computer to the domain
        $JoinResult = Invoke-Command -ComputerName $ComputerIP `
            -Credential $LocalCred `
            -Authentication Negotiate `
            -ScriptBlock {
                param ($DomainCredential, $Domain)

                Add-Computer -DomainName $Domain `
                    -Credential $DomainCredential `
                    -PassThru `
                    -Verbose `
                    -ErrorAction Stop

            } -ArgumentList $DomainCred, $DomainName -ErrorAction Stop

        # Display the result
        if ($JoinResult.HasSucceeded) {
            Write-Host "$ComputerName successfully joined $DomainName"
            Write-Host "Restart the computer to complete the domain join."
        }
        else {
            Write-Host "The domain join was not successful."
        }
    }
    catch {
        Write-Host "Domain join failed: $($_.Exception.Message)"
    }
}




# Export the functions
Export-ModuleMember -Function Connect-ToComputer, Write-Log, Test-Server, Promote-ToDomainController, New-OrganisationalUnit, New-DomainUsers, Join-ComputerToDomain