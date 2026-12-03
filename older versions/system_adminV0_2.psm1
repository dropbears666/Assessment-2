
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

        # Create the log folder if it does not exist
        New-Item -Path "C:\ICTNWK428_Assessment2" -ItemType Directory -Force |
            Out-Null

        # Add the entry to the log file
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

# Export the functions
Export-ModuleMember -Function Connect-ToComputer, Write-Log, Test-Server
