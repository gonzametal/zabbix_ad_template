# Zabbix AD Template - Domain Controller Health Monitoring

Template para monitorear la salud y estado de Domain Controllers en Zabbix 7.4 utilizando cmdlets nativos de PowerShell.

## 📋 Descripción General

Este template proporciona monitoreo integral de Domain Controllers (DC) en Active Directory sin depender de `dcdiag` o análisis de SystemLog ruidosos. Utiliza exclusivamente cmdlets nativos de PowerShell para:

- Verificar estado de servicios críticos (NTDS, Netlogon, KDC, DNS)
- Probar conectividad LDAP
- Validar registros SRV de DNS
- Monitorear estado de replicación de AD
- Verificar cuenta de máquina en AD
- Probar acceso a compartires de red (NETLOGON)

## 🎯 Ventajas del Enfoque Actual

- ✅ **Sin ruido**: No analiza SystemLog, evita falsos positivos por conexiones OOB, equipos fuera del dominio, etc.
- ✅ **Cmdlets nativos**: Usa PowerShell puro, más confiable y performante que parsear texto de `dcdiag`
- ✅ **Control granular**: Un item y un trigger por cada componente específico
- ✅ **Escalable**: Fácil de agregar nuevos tests
- ✅ **Debug-friendly**: Opción `-Debug` para troubleshooting

## 📁 Archivos

### `DCHealthCheck-Zabbix.ps1`
Script PowerShell principal que ejecuta los tests de salud del DC.

**Uso:**
```powershell
# Listar todos los tests disponibles
.\DCHealthCheck-Zabbix.ps1

# Ejecutar un test específico
.\DCHealthCheck-Zabbix.ps1 -TestName "NTDS_Service"

# Con debug
.\DCHealthCheck-Zabbix.ps1 -TestName "NTDS_Service" -Debug
```

**Tests Disponibles:**

| Test | Descripción | Retorna |
|------|-------------|---------|
| `Network_Connectivity` | Conectividad de red ICMP (ping) | 0=OK, 1=ERROR |
| `NTDS_Service` | Estado del servicio NTDS (Directory) | 0=OK, 1=ERROR |
| `Netlogon_Service` | Estado del servicio Netlogon | 0=OK, 1=ERROR |
| `Kdc_Service` | Estado del servicio Kerberos (KDC) | 0=OK, 1=ERROR |
| `DNS_Service` | Estado del servicio DNS (opcional) | 0=OK, 1=ERROR |
| `LDAP_Connectivity` | Conectividad LDAP al DC | 0=OK, 1=ERROR |
| `DNS_SRV_Records` | Resolución de registros SRV (_ldap._tcp.domain) | 0=OK, 1=ERROR |
| `AD_Replication` | Estado de replicación usando `repadmin` o fallback a NTDS | 0=OK, 1=ERROR |
| `Machine_Account` | Búsqueda de la cuenta de máquina en AD | 0=OK, 1=ERROR |
| `Network_Shares` | Accesibilidad del compartir NETLOGON | 0=OK, 1=ERROR |

### `dgsiaf.userparams.conf`
Configuración de parámetros de usuario para Zabbix Agent.

**Ubicación:**
```
C:\Program Files\Zabbix Agent 2\zabbix_agent2.d\userparams.conf
```

O incluir en el archivo principal:
```
Include=zabbix_agent2.d/userparams.conf
```

**Items definidos:**
- `ad.health.network` - Conectividad de red
- `ad.health.ntds` - Servicio NTDS
- `ad.health.netlogon` - Servicio Netlogon
- `ad.health.kdc` - Servicio KDC
- `ad.health.dns` - Servicio DNS
- `ad.health.ldap` - Conectividad LDAP
- `ad.health.dns.srv` - Registros SRV
- `ad.health.replication` - Replicación AD
- `ad.health.machine.account` - Cuenta de máquina
- `ad.health.shares` - Compartires de red

### `zabbix_ad_template.yaml`
Template en formato YAML para importar en Zabbix.

**Para importar:**
1. Ir a Zabbix → Configuration → Templates
2. Clic en "Import"
3. Seleccionar `zabbix_ad_template.yaml`
4. Asignar template a los DCs

## 🚀 Instalación

### 1. En el Domain Controller (Windows Server)

```powershell
# Crear directorio de scripts
$scriptPath = "C:\Program Files\Zabbix Agent 2\zabbix_agent2.d\Scripts"
New-Item -ItemType Directory -Path $scriptPath -Force

# Copiar script
Copy-Item -Path "DCHealthCheck-Zabbix.ps1" -Destination $scriptPath
```

### 2. Configurar Zabbix Agent

```powershell
# Copiar archivo de configuración
$configPath = "C:\Program Files\Zabbix Agent 2\zabbix_agent2.d"
Copy-Item -Path "dgsiaf.userparams.conf" -Destination $configPath
```

### 3. Reiniciar Zabbix Agent

```powershell
Restart-Service -Name "Zabbix Agent 2" -Force
```

### 4. Verificar en Zabbix

```powershell
# Testear manualmente desde PowerShell
cd "C:\Program Files\Zabbix Agent 2\zabbix_agent2.d\Scripts"
.\DCHealthCheck-Zabbix.ps1 -TestName "NTDS_Service"

# Debería retornar 0 (OK) o 1 (ERROR)
```

### 5. Importar Template

En Zabbix Server:
1. Administration → Import
2. Seleccionar `zabbix_ad_template.yaml`
3. Templates → Seleccionar el template → Link to hosts
4. Asignar a los DCs

## 📊 Items y Triggers

Se crea un **item** para cada test y un **trigger** asociado:

```yaml
Item: ad.health.ntds (Zabbix Agent)
Type: Zabbix Agent
Value type: Numeric (unsigned)
Interval: 5m (ajustable)
Description: Estado del servicio NTDS

Trigger: {TEMPLATE-windows_server-domain_controller:ad.health.ntds.last()}=1
Severity: HIGH
Name: "NTDS Service failed on {HOST.NAME}"
```

### Configuración de Triggers Recomendada

| Item | Trigger | Severidad |
|------|---------|-----------|
| `ad.health.network` | `{host:ad.health.network.last()}=1` | DISASTER |
| `ad.health.ntds` | `{host:ad.health.ntds.last()}=1` | DISASTER |
| `ad.health.netlogon` | `{host:ad.health.netlogon.last()}=1` | HIGH |
| `ad.health.kdc` | `{host:ad.health.kdc.last()}=1` | HIGH |
| `ad.health.dns` | `{host:ad.health.dns.last()}=1` | MEDIUM |
| `ad.health.ldap` | `{host:ad.health.ldap.last()}=1` | DISASTER |
| `ad.health.dns.srv` | `{host:ad.health.dns.srv.last()}=1` | HIGH |
| `ad.health.replication` | `{host:ad.health.replication.last()}=1` | HIGH |
| `ad.health.machine.account` | `{host:ad.health.machine.account.last()}=1` | HIGH |
| `ad.health.shares` | `{host:ad.health.shares.last()}=1` | MEDIUM |

## 🔧 Troubleshooting

### El script no se ejecuta desde Zabbix

**Posible causa:** Política de ejecución de PowerShell

**Solución:**
```powershell
# Ejecutar como administrador
Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope LocalMachine -Force
```

### Items vacíos o sin datos

**Verificar:**
1. Que Zabbix Agent esté corriendo: `Get-Service | grep "Zabbix"`
2. Revisar logs del agente: `C:\ProgramData\Zabbix Agent 2\zabbix_agentd.log`
3. Testear manualmente el comando desde PowerShell
4. Verificar permisos de ejecución del script

### Test de máquina cuenta falla

**Posible causa:** El usuario que ejecuta Zabbix Agent no tiene permisos

**Solución:**
- Correr Zabbix Agent con usuario de dominio en lugar de SYSTEM
- O ejecutar el script como administrador

### Replicación siempre falla

**Verificar:**
1. Si `repadmin.exe` está disponible (incluido en RSAT)
2. Si el DC está sano: `repadmin /replsummary`
3. Revisar el debug: `.\DCHealthCheck-Zabbix.ps1 -TestName "AD_Replication" -Debug`

## 🛠️ Personalización

### Agregar un nuevo test

1. Crear función `Test-MiTest`
2. Agregar entrada a `$AvailableTests`
3. Agregar case en `Invoke-ADHealthCheck`
4. Agregar UserParameter en `dgsiaf.userparams.conf`
5. Crear item y trigger en Zabbix

### Cambiar intervalos de ejecución

En Zabbix, editar el item y modificar "Interval" (default 5 minutos).

### Agregar parámetros adicionales

Actualmente se ejecuta localmente (`$env:COMPUTERNAME`). Para monitorear DCs remotos, modificar:

```powershell
param(
    [string]$DomainController = $env:COMPUTERNAME,
    ...
)
```

Y en userparams.conf:
```
UserParameter=ad.health.ntds[*],powershell.exe -ExecutionPolicy Bypass -File "..." -DomainController "$1" -TestName "NTDS_Service"
```

## 📝 Notas Importantes

- ✅ El script no utiliza `dcdiag` → **Sin ruido del SystemLog**
- ✅ Usa cmdlets nativos → **Más confiable**
- ✅ Un item per test → **Control granular**
- ✅ Sin acumuladores → **Triggers específicos por componente**
- ⚠️ Requiere Zabbix Agent 2 o superior
- ⚠️ Requiere PowerShell 3.0 o superior
- ⚠️ Algunos tests (DNS SRV) requieren DNS funcional

## 📄 Versionado

**Versión Actual:** 3.0-Native-ADCmdlets

### Cambios en 3.0
- ✅ Reescrito para usar cmdlets nativos en lugar de dcdiag
- ✅ Eliminada dependencia de análisis de SystemLog
- ✅ Estructura simplificada: un test = un item = un trigger
- ✅ Mejor documentación y troubleshooting

## 🤝 Soporte

Para reportar issues o sugerencias:
1. Revisar los logs con `-Debug`
2. Ejecutar manualmente para verificar la causa
3. Abrir issue en el repositorio

## 📚 Referencias

- [Microsoft AD Diagnostics](https://docs.microsoft.com/en-us/windows-server/identity/ad-ds/manage/ad-forest-recovery-guide)
- [PowerShell Directory Services](https://docs.microsoft.com/en-us/powershell/module/activedirectory/)
- [Zabbix Agent Documentation](https://www.zabbix.com/documentation/current/manual/config/items/itemtypes/zabbix_agent)

---

**Autor:** Template de monitoreo de AD para Zabbix  
**Licencia:** MIT  
**Última actualización:** 2026-07-07
