
# Function to connect to Server1
function Connect-ToComputer {
    param (
        [Parameter(Mandatory = $true)]
        [string]$ServerIP
    )

    Write-Host "Starting local WinRM service"

    Enable-PSRemoting -Force -SkipNetworkProfileCheck | Out-Null
    Start-Service WinRM -ErrorAction SilentlyContinue

    Set-Item WSMan:\localhost\Client\TrustedHosts -Value $ServerIP -Force

    Write-Host "=== CONNECTING TO SERVER ===" -ForegroundColor Cyan

    $cred = Get-Credential -Message "Enter the Server Administrator credentials ($ServerIP)"

    $session = New-PSSession -ComputerName $ServerIP -Credential $cred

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

# Function to test the connection to Server1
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

# Export the functions
Export-ModuleMember -Function Connect-ToComputer, Write-Log, Test-Server, Promote-ToDomainController
