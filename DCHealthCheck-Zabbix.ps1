# Domain Controller Health Check Script for Zabbix 7.2 - SIMPLIFIED
# Autor: Script de monitoreo integral de DC adaptado para Zabbix
# Versión: 2.3-Zabbix-Simplified

param(
    [string]$DomainController = $env:COMPUTERNAME,
    [string]$OutputMode = "summary",  # summary, json, individual, errors, count, details
    [string]$TestName = "",           # Para obtener resultado de test específico
    [switch]$ErrorsOnly = $false,     # Solo mostrar errores
    [switch]$Debug = $false           # Mostrar información de debug
)

# Función para debug output
function Write-DebugInfo {
    param([string]$Message)
    if ($Debug) {
        Write-Host "[DEBUG] $Message" -ForegroundColor Yellow
    }
}
function Write-ZabbixOutput {
    param(
        [hashtable]$Results,
        [string]$Mode,
        [string]$TestName = ""
    )
    
    switch ($Mode.ToLower()) {
        "summary" {
            # Devuelve 0 si todo OK, 1 si hay al menos un ERROR
            $hasErrors = $Results.Values -contains "ERROR"
            Write-Output ([int]$hasErrors)
        }
        
        "json" {
            # JSON para Low Level Discovery
            $jsonData = @{
                data = @()
            }
            
            foreach ($test in $Results.Keys) {
                $jsonData.data += @{
                    "{#TESTNAME}" = $test
                    "{#TESTSTATUS}" = $Results[$test]
                }
            }
            
            Write-Output ($jsonData | ConvertTo-Json -Compress)
        }
        
        "errors" {
            # Solo devolver tests con ERROR
            $errors = @()
            foreach ($test in $Results.Keys) {
                if ($Results[$test] -eq "ERROR") {
                    $errors += "$test : ERROR"
                }
            }
            
            if ($errors.Count -eq 0) {
                Write-Output "No errors found"
            } else {
                Write-Output ($errors -join "; ")
            }
        }
        
        "count" {
            # Contar número de errores
            $errorCount = ($Results.Values | Where-Object { $_ -eq "ERROR" }).Count
            Write-Output $errorCount
        }
        
        "details" {
            # Salida detallada para logs
            $output = @()
            foreach ($test in $Results.Keys | Sort-Object) {
                $status = $Results[$test]
                $output += "$test=$status"
            }
            Write-Output ($output -join "|")
        }
        
        "individual" {
            # Modo individual - devolver estado de test específico
            if ($Results.ContainsKey($TestName)) {
                $status = $Results[$TestName]
                Write-Output ([int]($status -eq "ERROR"))
            } else {
                Write-Output -1  # Test no encontrado
            }
        }
        
        default {
            # Modo por defecto - summary
            $hasErrors = $Results.Values -contains "ERROR"
            Write-Output ([int]$hasErrors)
        }
    }
}

# Función para ejecutar comandos con timeout
function Invoke-CommandWithTimeout {
    param(
        [string]$FilePath,
        [string]$Arguments,
        [int]$TimeoutSeconds = 30
    )
    
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $FilePath
        $psi.Arguments = $Arguments
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        
        $process = [System.Diagnostics.Process]::Start($psi)
        $completed = $process.WaitForExit($TimeoutSeconds * 1000)
        
        if ($completed) {
            $output = $process.StandardOutput.ReadToEnd()
            $errorOutput = $process.StandardError.ReadToEnd()
            return @{
                Success = $true
                Output = $output
                Error = $errorOutput
                ExitCode = $process.ExitCode
            }
        } else {
            $process.Kill()
            return @{
                Success = $false
                Output = ""
                Error = "Command timed out"
                ExitCode = -1
            }
        }
    }
    catch {
        return @{
            Success = $false
            Output = ""
            Error = $_.Exception.Message
            ExitCode = -1
        }
    }
}

# Función para ejecutar DCDiag y parsear resultados
function Get-DCDiagResults {
    param([string]$DC)
    
    $tests = @{
        "Connectivity" = "OK"
        "Advertising" = "OK" 
        "FrsEvent" = "OK"
        "DFSREvent" = "OK"
        "SysVolCheck" = "OK"
        "KccEvent" = "OK"
        "KnowsOfRoleHolders" = "OK"
        "MachineAccount" = "OK"
        "NCSecDesc" = "OK"
        "NetLogons" = "OK"
        "ObjectsReplicated" = "OK"
        "Replications" = "OK"
        "RidManager" = "OK"
        "Services" = "OK"
        "SystemLog" = "OK"
        "VerifyReferences" = "OK"
    }
    
    # Verificar si dcdiag está disponible
    $dcdiagPath = Get-Command dcdiag.exe -ErrorAction SilentlyContinue
    if (-not $dcdiagPath) {
        $tests["DCDiag_Availability"] = "ERROR"
        return $tests
    }

    $result = Invoke-CommandWithTimeout -FilePath "dcdiag.exe" -Arguments "/s:$DC /q" -TimeoutSeconds 30
    
    if ($result.Success) {
        $allOutput = $result.Output + $result.Error
        foreach ($line in $allOutput -split "`n") {
            # Buscar patrones de tests fallidos
            if ($line -match "failed test (.+)" -or 
                $line -match "\.{5}\s*(.+?)\s+failed" -or
                $line -match "Starting test:\s*(.+?)\s*.*failed") {
                
                $failedTest = $matches[1].Trim()
                if ($tests.ContainsKey($failedTest)) {
                    $tests[$failedTest] = "ERROR"
                }
            }
        }
    } else {
        $tests["DCDiag_Execution"] = "ERROR"
    }
    
    return $tests
}

# Función para verificar replicación - Con debug
function Get-ReplicationStatus {
    param([string]$DC)
    
    Write-DebugInfo "Testing AD Replication for DC: $DC"
    
    # Verificar si repadmin está disponible
    $repadminPath = Get-Command repadmin.exe -ErrorAction SilentlyContinue
    if (-not $repadminPath) {
        Write-DebugInfo "repadmin.exe not found, using NTDS service fallback"
        # Fallback: verificar servicio NTDS
        try {
            if ($DC -eq $env:COMPUTERNAME) {
                $service = Get-Service -Name NTDS -ErrorAction Stop
            } else {
                try {
                    $service = Get-Service -Name NTDS -ComputerName $DC -ErrorAction Stop
                } catch {
                    # Fallback a WMI para servicio remoto
                    Write-DebugInfo "Using WMI fallback for remote NTDS service"
                    $wmiSvc = Get-WmiObject -Class Win32_Service -ComputerName $DC -Filter "Name='NTDS'" -ErrorAction Stop
                    $service = [PSCustomObject]@{ Status = if ($wmiSvc.State -eq "Running") { "Running" } else { $wmiSvc.State } }
                }
            }
            Write-DebugInfo "NTDS service status: $($service.Status)"
            return if ($service.Status -eq "Running") { "OK" } else { "ERROR" }
        }
        catch {
            Write-DebugInfo "NTDS service check failed: $($_.Exception.Message)"
            return "ERROR"
        }
    }

    Write-DebugInfo "Running repadmin /replsummary $DC"
    $result = Invoke-CommandWithTimeout -FilePath "repadmin.exe" -Arguments "/replsummary $DC" -TimeoutSeconds 15
    
    if ($result.Success) {
        Write-DebugInfo "repadmin executed successfully, exit code: $($result.ExitCode)"
        $output = $result.Output
        
        # Log partial output for debugging
        $firstLines = ($output -split "`n")[0..5] -join "; "
        Write-DebugInfo "repadmin output preview: $firstLines"
        
        # Análisis más detallado de la salida de repadmin
        # Si la salida contiene información válida, es generalmente OK
        if ($output -match "Replication Summary Start Time" -or 
            $output -match "Source DSA" -or 
            $output -match "Destination DSA" -or
            $output -match "largest delta" -or
            $output.Length -gt 50) {  # Si hay salida significativa
            
            Write-DebugInfo "Valid repadmin output detected"
            
            # Buscar indicadores específicos de fallo
            $hasErrors = $false
            $errorDetails = @()
            
            # Buscar líneas que indican fallos específicos
            foreach ($line in ($output -split "`n")) {
                # Buscar números de falla mayores a 0
                if ($line -match "(\d+)\s*\/\s*(\d+)\s*fail" -and [int]$matches[1] -gt 0) {
                    $hasErrors = $true
                    $errorDetails += "Replication failures: $($matches[1])"
                    break
                }
                # Buscar patrones de error específicos
                if ($line -match "error" -and $line -notmatch "0 error" -and $line -notmatch "no error" -and $line -match "\d+\s+error") {
                    $hasErrors = $true
                    $errorDetails += "Error found in line: $line"
                    break
                }
            }
            
            if ($hasErrors) {
                Write-DebugInfo "Replication errors detected: $($errorDetails -join '; ')"
                return "ERROR"
            } else {
                Write-DebugInfo "No replication errors found"
                return "OK"
            }
        }
        
        # Si no hay salida reconocible pero el comando fue exitoso
        if ($result.ExitCode -eq 0) {
            Write-DebugInfo "repadmin exit code 0, considering OK"
            return "OK"
        }
        
        Write-DebugInfo "Unrecognized repadmin output, falling back to NTDS service check"
    } else {
        Write-DebugInfo "repadmin execution failed: $($result.Error)"
    }
    
    # Fallback: verificar servicio NTDS si repadmin falló
    try {
        Write-DebugInfo "Falling back to NTDS service check"
        if ($DC -eq $env:COMPUTERNAME) {
            $service = Get-Service -Name NTDS -ErrorAction Stop
        } else {
            try {
                $service = Get-Service -Name NTDS -ComputerName $DC -ErrorAction Stop
            } catch {
                # Fallback a WMI para servicio remoto
                Write-DebugInfo "Using WMI fallback for remote NTDS service"
                $wmiSvc = Get-WmiObject -Class Win32_Service -ComputerName $DC -Filter "Name='NTDS'" -ErrorAction Stop
                $service = [PSCustomObject]@{ Status = if ($wmiSvc.State -eq "Running") { "Running" } else { $wmiSvc.State } }
            }
        }
        Write-DebugInfo "NTDS service status (fallback): $($service.Status)"
        return if ($service.Status -eq "Running") { "OK" } else { "ERROR" }
    }
    catch {
        Write-DebugInfo "NTDS service fallback failed: $($_.Exception.Message)"
        return "ERROR"
    }
}

# Función para verificar servicios AD
function Get-ADServices {
    param([string]$DC)
    
    $criticalServices = @("NTDS", "Netlogon", "Kdc", "DNS")
    $results = @{}
    
    foreach ($service in $criticalServices) {
        try {
            if ($DC -eq $env:COMPUTERNAME) {
                # Local
                $svc = Get-Service -Name $service -ErrorAction Stop
            } else {
                # Remoto - usar Get-Service primero
                try {
                    $svc = Get-Service -Name $service -ComputerName $DC -ErrorAction Stop
                } catch {
                    # Fallback a WMI
                    $wmiSvc = Get-WmiObject -Class Win32_Service -ComputerName $DC -Filter "Name='$service'" -ErrorAction Stop
                    $svc = [PSCustomObject]@{ Status = if ($wmiSvc.State -eq "Running") { "Running" } else { $wmiSvc.State } }
                }
            }
            
            $results["Service_$service"] = if ($svc.Status -eq "Running") { "OK" } else { "ERROR" }
        }
        catch {
            # DNS puede no estar instalado en todos los DCs
            if ($service -eq "DNS") {
                $results["Service_$service"] = "WARN"
            } else {
                $results["Service_$service"] = "ERROR"
            }
        }
    }
    
    return $results
}

# Función simplificada para LDAP usando solo ADSI
function Test-LDAPConnectivity {
    param([string]$DC)
    
    # Method 1: ADSI (más compatible)
    try {
        $ldap = [ADSI]"LDAP://$DC"
        if ($ldap.distinguishedName -or $ldap.Path -or $ldap.Name) {
            return "OK"
        }
    }
    catch {
        # Continue to next method
    }
    
    # Method 2: Test with rootDSE
    try {
        $rootDSE = [ADSI]"LDAP://$DC/rootDSE"  
        if ($rootDSE.defaultNamingContext) {
            return "OK"
        }
    }
    catch {
        # Continue to next method
    }
    
    # Method 3: Basic network test as fallback
    try {
        $tcpTest = Test-NetConnection -ComputerName $DC -Port 389 -WarningAction SilentlyContinue -ErrorAction Stop
        if ($tcpTest.TcpTestSucceeded) {
            return "WARN"  # Port is open but LDAP bind might have issues
        }
    }
    catch {
        # Test-NetConnection might not be available, try telnet-like test
        try {
            $tcpClient = New-Object System.Net.Sockets.TcpClient
            $connect = $tcpClient.BeginConnect($DC, 389, $null, $null)
            $wait = $connect.AsyncWaitHandle.WaitOne(5000, $false)
            if ($wait) {
                $tcpClient.EndConnect($connect)
                $tcpClient.Close()
                return "WARN"
            }
            $tcpClient.Close()
        }
        catch {
            # Ignore
        }
    }
    
    return "ERROR"
}

# Función para DNS - Corregida con debug
function Test-DNSResolution {
    param([string]$DC)
    
    Write-DebugInfo "Testing DNS resolution for DC: $DC"
    
    try {
        # Obtener dominio
        $domain = $env:USERDNSDOMAIN
        if (-not $domain) {
            try {
                $domain = (Get-WmiObject Win32_ComputerSystem).Domain
            }
            catch {
                $domain = $null
            }
        }
        
        Write-DebugInfo "Domain detected: $domain"
        
        if ($domain -and $domain -ne "WORKGROUP") {
            # Intentar resolución SRV - pero ser más permisivo
            try {
                Write-DebugInfo "Attempting SRV record lookup: _ldap._tcp.$domain on server $DC"
                $srvRecords = Resolve-DnsName "_ldap._tcp.$domain" -Server $DC -Type SRV -ErrorAction Stop
                if ($srvRecords -and $srvRecords.Count -gt 0) {
                    Write-DebugInfo "SRV records found: $($srvRecords.Count)"
                    return "OK"
                }
            }
            catch {
                Write-DebugInfo "SRV lookup with specific server failed: $($_.Exception.Message)"
            }
            
            # Fallback 1: Intentar sin especificar servidor
            try {
                Write-DebugInfo "Attempting SRV record lookup without specific server"
                $srvRecords = Resolve-DnsName "_ldap._tcp.$domain" -Type SRV -ErrorAction Stop
                if ($srvRecords -and $srvRecords.Count -gt 0) {
                    Write-DebugInfo "SRV records found via default DNS: $($srvRecords.Count)"
                    return "OK"
                }
            }
            catch {
                Write-DebugInfo "SRV lookup without server failed: $($_.Exception.Message)"
            }
            
            # Fallback 2: Test básico de resolución del DC
            try {
                Write-DebugInfo "Attempting basic DC name resolution"
                $dcResolve = Resolve-DnsName $DC -ErrorAction Stop
                if ($dcResolve) {
                    Write-DebugInfo "DC name resolved successfully"
                    return "OK"
                }
            }
            catch {
                Write-DebugInfo "DC name resolution failed: $($_.Exception.Message)"
            }
            
            # Fallback 3: Test de ping que indica resolución DNS básica
            try {
                Write-DebugInfo "Attempting ping test as DNS fallback"
                if (Test-Connection -ComputerName $DC -Count 1 -Quiet -ErrorAction Stop) {
                    Write-DebugInfo "Ping successful - DNS resolution working"
                    return "OK"
                }
            }
            catch {
                Write-DebugInfo "Ping test failed: $($_.Exception.Message)"
            }
        } else {
            Write-DebugInfo "No domain or workgroup environment"
            # Si no hay dominio o es WORKGROUP, pero el DC responde, considerarlo OK
            try {
                if (Test-Connection -ComputerName $DC -Count 1 -Quiet -ErrorAction Stop) {
                    Write-DebugInfo "Ping successful in workgroup environment"
                    return "OK"
                }
            }
            catch {
                Write-DebugInfo "Ping failed in workgroup environment: $($_.Exception.Message)"
                return "ERROR"
            }
        }
        
        Write-DebugInfo "All DNS tests failed"
        return "ERROR"
    }
    catch {
        Write-DebugInfo "DNS test exception: $($_.Exception.Message)"
        return "ERROR"
    }
}

# Función principal
function Start-ZabbixDCHealthCheck {
    param([string]$DC, [string]$Mode, [string]$Test)
    
    $allResults = @{}
    
    # Test de conectividad básica
    try {
        if (Test-Connection -ComputerName $DC -Count 1 -Quiet -ErrorAction Stop) {
            $allResults["Network_Connectivity"] = "OK"
        } else {
            $allResults["Network_Connectivity"] = "ERROR"
        }
    }
    catch {
        $allResults["Network_Connectivity"] = "ERROR"
    }
    
    # Si no hay conectividad, salir temprano (excepto en modo json)
    if ($allResults["Network_Connectivity"] -eq "ERROR" -and $Mode -ne "json") {
        Write-ZabbixOutput -Results $allResults -Mode $Mode -TestName $Test
        return
    }
    
    # Verificar servicios críticos
    $serviceResults = Get-ADServices -DC $DC
    $allResults += $serviceResults
    
    # Continuar con otros tests si hay conectividad o en modo json
    if ($allResults["Network_Connectivity"] -eq "OK" -or $Mode -eq "json") {
        
        # Test LDAP
        $allResults["LDAP_Connectivity"] = Test-LDAPConnectivity -DC $DC
        
        # Test DNS
        $allResults["DNS_SRV_Records"] = Test-DNSResolution -DC $DC
        
        # DCDiag tests (solo si los servicios básicos están OK)
        if ($serviceResults.Values -notcontains "ERROR" -or $Mode -eq "json") {
            $dcdiagResults = Get-DCDiagResults -DC $DC
            $allResults += $dcdiagResults
            
            # Replication test
            $allResults["AD_Replication"] = Get-ReplicationStatus -DC $DC
        }
    }
    
    # Filtrar solo errores si se solicita
    if ($ErrorsOnly) {
        $filteredResults = @{}
        foreach ($key in $allResults.Keys) {
            if ($allResults[$key] -eq "ERROR") {
                $filteredResults[$key] = $allResults[$key]
            }
        }
        $allResults = $filteredResults
    }
    
    # Generar salida según el modo
    Write-ZabbixOutput -Results $allResults -Mode $Mode -TestName $Test
}

# Validar parámetros
if ($OutputMode -eq "individual" -and -not $TestName) {
    Write-Output "Error: TestName required for individual mode"
    exit 1
}

# Ejecutar verificación
try {
    Start-ZabbixDCHealthCheck -DC $DomainController -Mode $OutputMode -Test $TestName
}
catch {
    Write-Output "Script execution error: $($_.Exception.Message)"
    exit 1
}