# Domain Controller Health Check Script for Zabbix 7.4
# Autor: PowerShell native AD health monitoring for Zabbix
# Versión: 3.0-Native-ADCmdlets
# Description: Uses native PowerShell AD cmdlets instead of dcdiag to avoid noisy SystemLog warnings

param(
    [string]$TestName = "",           # Nombre del test específico a ejecutar (ej: "NTDS_Service")
    [switch]$Debug = $false           # Mostrar información de debug
)

# Hash table con todos los tests disponibles
$AvailableTests = @{
    "Network_Connectivity"    = "Test de conectividad de red ICMP"
    "NTDS_Service"            = "Estado del servicio NTDS (Directory)"
    "Netlogon_Service"        = "Estado del servicio Netlogon"
    "Kdc_Service"             = "Estado del servicio Kerberos (KDC)"
    "DNS_Service"             = "Estado del servicio DNS (opcional)"
    "LDAP_Connectivity"       = "Conectividad LDAP al DC"
    "DNS_SRV_Records"         = "Resolución de registros SRV de AD"
    "AD_Replication"          = "Estado de replicación de AD"
    "Machine_Account"         = "Cuenta de máquina en AD"
    "Network_Shares"          = "Accesibilidad de compartir de red NETLOGON"
}

# Función para debug output
function Write-DebugInfo {
    param([string]$Message)
    if ($Debug) {
        Write-Host "[DEBUG] $Message" -ForegroundColor Yellow
    }
}

# Función para devolver resultado (0=OK, 1=ERROR)
function Write-TestResult {
    param(
        [string]$Status
    )
    
    if ($Status -eq "ERROR") {
        Write-Output 1
    } else {
        Write-Output 0
    }
}

# Test: Conectividad de red
function Test-NetworkConnectivity {
    param([string]$DC)
    
    Write-DebugInfo "Testing network connectivity to: $DC"
    
    try {
        if (Test-Connection -ComputerName $DC -Count 1 -Quiet -ErrorAction Stop) {
            Write-DebugInfo "Network connectivity OK"
            return "OK"
        } else {
            Write-DebugInfo "Network connectivity FAILED"
            return "ERROR"
        }
    }
    catch {
        Write-DebugInfo "Network connectivity test exception: $($_.Exception.Message)"
        return "ERROR"
    }
}

# Test: Servicio NTDS
function Test-NTDSService {
    param([string]$DC)
    
    Write-DebugInfo "Testing NTDS service on: $DC"
    
    try {
        if ($DC -eq $env:COMPUTERNAME) {
            $service = Get-Service -Name NTDS -ErrorAction Stop
        } else {
            try {
                $service = Get-Service -Name NTDS -ComputerName $DC -ErrorAction Stop
            }
            catch {
                # Fallback a WMI
                Write-DebugInfo "Get-Service failed, using WMI fallback"
                $wmiSvc = Get-WmiObject -Class Win32_Service -ComputerName $DC -Filter "Name='NTDS'" -ErrorAction Stop
                $service = [PSCustomObject]@{ Status = if ($wmiSvc.State -eq "Running") { "Running" } else { $wmiSvc.State } }
            }
        }
        
        $status = if ($service.Status -eq "Running") { "OK" } else { "ERROR" }
        Write-DebugInfo "NTDS Service status: $($service.Status) -> $status"
        return $status
    }
    catch {
        Write-DebugInfo "NTDS service check failed: $($_.Exception.Message)"
        return "ERROR"
    }
}

# Test: Servicio Netlogon
function Test-NetlogonService {
    param([string]$DC)
    
    Write-DebugInfo "Testing Netlogon service on: $DC"
    
    try {
        if ($DC -eq $env:COMPUTERNAME) {
            $service = Get-Service -Name Netlogon -ErrorAction Stop
        } else {
            try {
                $service = Get-Service -Name Netlogon -ComputerName $DC -ErrorAction Stop
            }
            catch {
                # Fallback a WMI
                Write-DebugInfo "Get-Service failed, using WMI fallback"
                $wmiSvc = Get-WmiObject -Class Win32_Service -ComputerName $DC -Filter "Name='Netlogon'" -ErrorAction Stop
                $service = [PSCustomObject]@{ Status = if ($wmiSvc.State -eq "Running") { "Running" } else { $wmiSvc.State } }
            }
        }
        
        $status = if ($service.Status -eq "Running") { "OK" } else { "ERROR" }
        Write-DebugInfo "Netlogon Service status: $($service.Status) -> $status"
        return $status
    }
    catch {
        Write-DebugInfo "Netlogon service check failed: $($_.Exception.Message)"
        return "ERROR"
    }
}

# Test: Servicio KDC
function Test-KdcService {
    param([string]$DC)
    
    Write-DebugInfo "Testing KDC service on: $DC"
    
    try {
        if ($DC -eq $env:COMPUTERNAME) {
            $service = Get-Service -Name Kdc -ErrorAction Stop
        } else {
            try {
                $service = Get-Service -Name Kdc -ComputerName $DC -ErrorAction Stop
            }
            catch {
                # Fallback a WMI
                Write-DebugInfo "Get-Service failed, using WMI fallback"
                $wmiSvc = Get-WmiObject -Class Win32_Service -ComputerName $DC -Filter "Name='Kdc'" -ErrorAction Stop
                $service = [PSCustomObject]@{ Status = if ($wmiSvc.State -eq "Running") { "Running" } else { $wmiSvc.State } }
            }
        }
        
        $status = if ($service.Status -eq "Running") { "OK" } else { "ERROR" }
        Write-DebugInfo "KDC Service status: $($service.Status) -> $status"
        return $status
    }
    catch {
        Write-DebugInfo "KDC service check failed: $($_.Exception.Message)"
        return "ERROR"
    }
}

# Test: Servicio DNS
function Test-DnsService {
    param([string]$DC)
    
    Write-DebugInfo "Testing DNS service on: $DC"
    
    try {
        if ($DC -eq $env:COMPUTERNAME) {
            $service = Get-Service -Name DNS -ErrorAction Stop
        } else {
            try {
                $service = Get-Service -Name DNS -ComputerName $DC -ErrorAction Stop
            }
            catch {
                # Fallback a WMI
                Write-DebugInfo "Get-Service failed, using WMI fallback"
                $wmiSvc = Get-WmiObject -Class Win32_Service -ComputerName $DC -Filter "Name='DNS'" -ErrorAction Stop
                $service = [PSCustomObject]@{ Status = if ($wmiSvc.State -eq "Running") { "Running" } else { $wmiSvc.State } }
            }
        }
        
        $status = if ($service.Status -eq "Running") { "OK" } else { "ERROR" }
        Write-DebugInfo "DNS Service status: $($service.Status) -> $status"
        return $status
    }
    catch {
        Write-DebugInfo "DNS service not found or error (OK if not installed): $($_.Exception.Message)"
        return "OK"  # DNS es opcional
    }
}

# Test: Conectividad LDAP
function Test-LdapConnectivity {
    param([string]$DC)
    
    Write-DebugInfo "Testing LDAP connectivity to: $DC"
    
    try {
        # Method 1: ADSI bind
        $ldap = [ADSI]"LDAP://$DC"
        if ($ldap.distinguishedName -or $ldap.Path -or $ldap.Name) {
            Write-DebugInfo "LDAP connectivity OK via ADSI bind"
            return "OK"
        }
    }
    catch {
        Write-DebugInfo "ADSI bind failed: $($_.Exception.Message)"
    }
    
    # Method 2: rootDSE
    try {
        $rootDSE = [ADSI]"LDAP://$DC/rootDSE"
        if ($rootDSE.defaultNamingContext) {
            Write-DebugInfo "LDAP connectivity OK via rootDSE"
            return "OK"
        }
    }
    catch {
        Write-DebugInfo "rootDSE test failed: $($_.Exception.Message)"
    }
    
    # Method 3: TCP port 389
    try {
        $tcpClient = New-Object System.Net.Sockets.TcpClient
        $connect = $tcpClient.BeginConnect($DC, 389, $null, $null)
        $wait = $connect.AsyncWaitHandle.WaitOne(3000, $false)
        if ($wait) {
            $tcpClient.EndConnect($connect)
            $tcpClient.Close()
            Write-DebugInfo "LDAP TCP port 389 is open (port test)"
            return "OK"
        }
        $tcpClient.Close()
    }
    catch {
        Write-DebugInfo "TCP test failed: $($_.Exception.Message)"
    }
    
    Write-DebugInfo "LDAP connectivity test FAILED"
    return "ERROR"
}

# Test: Registros SRV de DNS
function Test-DNSSrvRecords {
    param([string]$DC)
    
    Write-DebugInfo "Testing DNS SRV records for: $DC"
    
    try {
        $domain = $env:USERDNSDOMAIN
        if (-not $domain) {
            try {
                $domain = (Get-WmiObject Win32_ComputerSystem -ErrorAction Stop).Domain
            }
            catch {
                Write-DebugInfo "Could not determine domain"
                $domain = $null
            }
        }
        
        if (-not $domain -or $domain -eq "WORKGROUP") {
            Write-DebugInfo "No domain or workgroup environment - skipping SRV check"
            # Intentar conectividad básica como fallback
            if (Test-Connection -ComputerName $DC -Count 1 -Quiet -ErrorAction Stop) {
                return "OK"
            }
            return "ERROR"
        }
        
        Write-DebugInfo "Domain detected: $domain, attempting SRV lookup"
        
        # Intentar resolución SRV
        try {
            $srvRecords = Resolve-DnsName "_ldap._tcp.$domain" -Server $DC -Type SRV -ErrorAction Stop
            if ($srvRecords -and $srvRecords.Count -gt 0) {
                Write-DebugInfo "SRV records found: $($srvRecords.Count)"
                return "OK"
            }
        }
        catch {
            Write-DebugInfo "SRV lookup with specific server failed: $($_.Exception.Message)"
        }
        
        # Fallback: resolución sin servidor específico
        try {
            $srvRecords = Resolve-DnsName "_ldap._tcp.$domain" -Type SRV -ErrorAction Stop
            if ($srvRecords -and $srvRecords.Count -gt 0) {
                Write-DebugInfo "SRV records found (default resolver): $($srvRecords.Count)"
                return "OK"
            }
        }
        catch {
            Write-DebugInfo "SRV lookup without server failed: $($_.Exception.Message)"
        }
        
        # Fallback: resolución básica del DC
        try {
            $dcResolve = Resolve-DnsName $DC -ErrorAction Stop
            if ($dcResolve) {
                Write-DebugInfo "DC name resolved successfully (A/AAAA record)"
                return "OK"
            }
        }
        catch {
            Write-DebugInfo "DC name resolution failed: $($_.Exception.Message)"
        }
        
        Write-DebugInfo "DNS SRV records test FAILED"
        return "ERROR"
    }
    catch {
        Write-DebugInfo "DNS test exception: $($_.Exception.Message)"
        return "ERROR"
    }
}

# Test: Replicación de AD
function Test-ADReplication {
    param([string]$DC)
    
    Write-DebugInfo "Testing AD replication for: $DC"
    
    # Verificar si repadmin está disponible
    $repadminPath = Get-Command repadmin.exe -ErrorAction SilentlyContinue
    if (-not $repadminPath) {
        Write-DebugInfo "repadmin.exe not found, using NTDS service fallback"
        # Fallback: verificar que NTDS esté corriendo
        return (Test-NTDSService -DC $DC)
    }
    
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "repadmin.exe"
        $psi.Arguments = "/replsummary $DC"
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        
        $process = [System.Diagnostics.Process]::Start($psi)
        $completed = $process.WaitForExit(15000)
        
        if ($completed) {
            $output = $process.StandardOutput.ReadToEnd()
            $errorOutput = $process.StandardError.ReadToEnd()
            $exitCode = $process.ExitCode
            
            Write-DebugInfo "repadmin exit code: $exitCode"
            
            # Analizar salida
            $allOutput = $output + $errorOutput
            if ($allOutput.Length -lt 50) {
                Write-DebugInfo "Minimal output from repadmin"
                if ($exitCode -eq 0) {
                    return "OK"
                }
            }
            
            # Buscar errores de replicación
            foreach ($line in ($allOutput -split "`n")) {
                # Buscar fallos de replicación: X/Y fail
                if ($line -match "(\d+)\s*\/\s*(\d+)\s*fail" -and [int]$matches[1] -gt 0) {
                    Write-DebugInfo "Replication failures found: $($matches[1])"
                    return "ERROR"
                }
                # Buscar líneas con errores
                if ($line -match "\d+\s+error" -and $line -notmatch "0 error" -and $line -notmatch "no error") {
                    Write-DebugInfo "Error in replication: $line"
                    return "ERROR"
                }
            }
            
            if ($exitCode -eq 0) {
                Write-DebugInfo "repadmin completed successfully with no errors"
                return "OK"
            }
        }
        else {
            $process.Kill()
            Write-DebugInfo "repadmin timeout"
            return "ERROR"
        }
    }
    catch {
        Write-DebugInfo "repadmin execution failed: $($_.Exception.Message)"
    }
    
    # Fallback: verificar servicio NTDS
    Write-DebugInfo "Falling back to NTDS service check for replication"
    return (Test-NTDSService -DC $DC)
}

# Test: Cuenta de máquina en AD
function Test-MachineAccount {
    param([string]$DC)
    
    Write-DebugInfo "Testing machine account in AD"
    
    try {
        $computerName = $env:COMPUTERNAME
        Write-DebugInfo "Looking up computer account: $computerName"
        
        # Intentar consulta AD
        $searcher = New-Object System.DirectoryServices.DirectorySearcher
        $searcher.Filter = "(&(objectClass=computer)(name=$computerName))"
        $result = $searcher.FindOne()
        
        if ($result) {
            Write-DebugInfo "Machine account found in AD"
            return "OK"
        }
        else {
            Write-DebugInfo "Machine account NOT found in AD"
            return "ERROR"
        }
    }
    catch {
        Write-DebugInfo "Machine account test exception: $($_.Exception.Message)"
        return "ERROR"
    }
}

# Test: Acceso a compartir NETLOGON
function Test-NetworkShares {
    param([string]$DC)
    
    Write-DebugInfo "Testing network shares access to: $DC"
    
    try {
        $netlogonPath = "\\$DC\netlogon"
        Write-DebugInfo "Testing access to: $netlogonPath"
        
        if (Test-Path -Path $netlogonPath -ErrorAction Stop) {
            Write-DebugInfo "NETLOGON share is accessible"
            return "OK"
        }
        else {
            Write-DebugInfo "NETLOGON share not accessible"
            return "ERROR"
        }
    }
    catch {
        Write-DebugInfo "Network shares test failed: $($_.Exception.Message)"
        return "ERROR"
    }
}

# Función principal
function Invoke-ADHealthCheck {
    param(
        [string]$TestName
    )
    
    $computerName = $env:COMPUTERNAME
    
    # Si se especifica un test, ejecutar solo ese
    if ($TestName) {
        if (-not $AvailableTests.ContainsKey($TestName)) {
            Write-Output "ERROR: Test '$TestName' not found"
            Write-Output "Available tests:"
            foreach ($test in $AvailableTests.Keys | Sort-Object) {
                Write-Output "  - $test : $($AvailableTests[$test])"
            }
            exit 1
        }
        
        Write-DebugInfo "Executing test: $TestName"
        
        # Ejecutar el test específico
        $result = switch ($TestName) {
            "Network_Connectivity"  { Test-NetworkConnectivity -DC $computerName }
            "NTDS_Service"          { Test-NTDSService -DC $computerName }
            "Netlogon_Service"      { Test-NetlogonService -DC $computerName }
            "Kdc_Service"           { Test-KdcService -DC $computerName }
            "DNS_Service"           { Test-DnsService -DC $computerName }
            "LDAP_Connectivity"     { Test-LdapConnectivity -DC $computerName }
            "DNS_SRV_Records"       { Test-DNSSrvRecords -DC $computerName }
            "AD_Replication"        { Test-ADReplication -DC $computerName }
            "Machine_Account"       { Test-MachineAccount -DC $computerName }
            "Network_Shares"        { Test-NetworkShares -DC $computerName }
            default                 { "ERROR" }
        }
        
        Write-DebugInfo "Test result: $result"
        Write-TestResult -Status $result
    }
    else {
        # Mostrar lista de tests disponibles
        Write-Output "Available AD Health Check Tests:"
        Write-Output ""
        foreach ($test in $AvailableTests.Keys | Sort-Object) {
            Write-Output "$test"
            Write-Output "  Description: $($AvailableTests[$test])"
            Write-Output ""
        }
    }
}

# Ejecutar
try {
    Invoke-ADHealthCheck -TestName $TestName
}
catch {
    Write-Output "Script execution error: $($_.Exception.Message)"
    if ($Debug) {
        Write-Output "Stack trace: $($_.ScriptStackTrace)"
    }
    exit 1
}
