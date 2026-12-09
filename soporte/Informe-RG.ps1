#Requires -Version 5.1
<#
  Diagnóstico local y de solo lectura de los productos RG. No lee licencias, ajustes
  ni identificadores del equipo. Lee solo fechas y patrones fijos de errores;
  nunca copia el texto de los registros. No sube nada.
  La consulta de versiones publicadas es opcional e informativa: no verifica firmas ni instala.
#>
[CmdletBinding()]
param(
    [string]$Salida = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Informe RG'),
    [switch]$ConsultarActualizaciones,
    [string]$Recibos
)
$ErrorActionPreference = 'Stop'

function Version-Segura([string]$valor) {
    if ($valor -match '^(\d+(?:\.\d+){1,3})(?:\D|$)') { return $Matches[1] }
    return $null
}
function Version-DeExe([string[]]$rutas) {
    foreach ($ruta in $rutas) {
        try {
            if (-not (Test-Path -LiteralPath $ruta -PathType Leaf)) { continue }
            $f = (Get-Item -LiteralPath $ruta).VersionInfo
            $v = Version-Segura $f.ProductVersion
            if (-not $v) { $v = Version-Segura $f.FileVersion }
            if ($v) { return $v }
        } catch { }
    }
    return $null
}
function Fecha-Archivo([string]$ruta) {
    try {
        $f = Get-Item -LiteralPath $ruta -ErrorAction Stop
        if ($f.Length -gt 0) { return $f.LastWriteTime.ToString('yyyy-MM-dd HH:mm') }
    } catch { }
    return $null
}
function Error-MotorMotion([string]$ruta) {
    try {
        $ultimo = $null
        foreach ($linea in (Get-Content -LiteralPath $ruta -Tail 1200 -ErrorAction Stop)) {
            if ($linea -match '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}):\d{2}\.\d{3} (fallo:|grabador: (el clip falló|la grabación no se pudo guardar|no se pudo))') {
                $ultimo = $Matches[1]
            }
        }
        return $ultimo
    } catch { return $null }
}
function Estado-Motion([string]$ruta) {
    $r = @{ motor = 'sin_datos'; atajos_ocupados = 'sin_datos' }
    try {
        if ((Get-Item -LiteralPath $ruta -ErrorAction Stop).Length -gt 16384) { return $r }
        foreach ($linea in [IO.File]::ReadAllLines($ruta)) {
            if ($linea -match '^estado=(activo|en espera|pausado|apagado)$') { $r.motor = $Matches[1] }
            if ($linea -match '^teclas_ocupadas=(.*)$') {
                $r.atajos_ocupados = if ($Matches[1].Length -eq 0) { 'no' } else { 'si' }
            }
        }
    } catch { }
    return $r
}
function Version-Blender {
    $base = Join-Path $env:APPDATA 'Blender Foundation\Blender'
    try {
        foreach ($serie in (Get-ChildItem -LiteralPath $base -Directory -ErrorAction Stop | Sort-Object Name -Descending)) {
            $ruta = Join-Path $serie.FullName 'config\rgblender.json'
            if (-not (Test-Path -LiteralPath $ruta -PathType Leaf)) { continue }
            if ((Get-Item -LiteralPath $ruta).Length -gt 16384) { continue }
            $dato = Get-Content -LiteralPath $ruta -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
            $v = Version-Segura ([string]$dato.rgblender)
            if ($v) { return $v }
        }
    } catch { }
    return $null
}
function Nombre-RGOS {
    try {
        $n = [string](Get-ItemPropertyValue -LiteralPath 'HKLM:\SOFTWARE\RG Visual Systems\RG Windows' -Name Nombre -ErrorAction Stop)
        if ($n -match '^RG (10|11) (Estándar|Gaming|Lite)$') { return $n }
    } catch { }
    return $null
}
function Leer-Recibos([string]$ruta) {
    $validos = @{}
    if (-not $ruta) { return $validos }
    $f = Get-Item -LiteralPath $ruta -ErrorAction Stop
    if ($f.Length -gt 65536) { throw 'El archivo de recibos supera 64 KB.' }
    $datos = Get-Content -LiteralPath $ruta -Raw | ConvertFrom-Json
    foreach ($d in $datos) {
        $id = [string]$d.producto
        $version = Version-Segura ([string]$d.version)
        $resultado = [string]$d.resultado
        $tipo = [string]$d.tipo
        $fecha = [string]$d.fecha
        if ($id -notin @('optimizer','motion','rgtool','rgtool_ropa','rgos','rgapps','rgblender') -or
            -not $version -or $resultado -notin @('bien','falla','incompleta') -or
            $tipo -notin @('vm','bateria','manual') -or $fecha -notmatch '^\d{4}-\d{2}-\d{2}$') { continue }
        # Se construye solo con campos permitidos. Ni texto libre ni rutas del archivo entran al informe.
        if (-not $validos.ContainsKey($id) -or $fecha -gt $validos[$id].fecha) {
            $validos[$id] = [ordered]@{ version=$version; resultado=$resultado; tipo=$tipo; fecha=$fecha }
        }
    }
    return $validos
}
function Version-Publicada([string]$archivo) {
    try {
        $uri = 'https://api.github.com/repos/rojgiagraphics-code/rg-release/contents/' + $archivo
        $r = Invoke-RestMethod -Uri $uri -Headers @{ 'User-Agent' = 'RG-Diagnostico/1'; Accept = 'application/vnd.github+json' } -TimeoutSec 8
        if ($r.encoding -ne 'base64' -or [string]$r.content -notmatch '^[A-Za-z0-9+/=\s]+$') { return $null }
        $j = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(([string]$r.content -replace '\s', ''))) | ConvertFrom-Json
        return Version-Segura ([string]$j.version)
    } catch { return $null }
}
function Comparar-Version([string]$actual, [string]$publicada) {
    if (-not $actual) { return 'sin_instalar' }
    if (-not $ConsultarActualizaciones) { return 'no_consultado' }
    if (-not $publicada) { return 'no_disponible' }
    try {
        $a = [Version](($actual.Split('.') + @('0','0','0','0'))[0..3] -join '.')
        $b = [Version](($publicada.Split('.') + @('0','0','0','0'))[0..3] -join '.')
        if ($b -gt $a) { return 'version_nueva' }
        if ($b -eq $a) { return 'al_dia' }
        return 'version_local_mas_nueva'
    } catch { return 'no_disponible' }
}

$pf = $env:ProgramFiles
$local = $env:LOCALAPPDATA
$roaming = $env:APPDATA
$recibosValidos = Leer-Recibos $Recibos
$productos = @(
    [ordered]@{ id='optimizer'; nombre='RG Optimizer'; version=(Version-DeExe @((Join-Path $pf 'RGOptimizer\RGOptimizer.exe'))); manifiesto='version.json'; error=(Fecha-Archivo (Join-Path $roaming 'RGOptimizer\crash.log')); estado='sin_datos' },
    [ordered]@{ id='motion'; nombre='RG Motion'; version=(Version-DeExe @((Join-Path $pf 'RG Motion\RGMotion.exe'), (Join-Path $local 'Programs\RG Motion\RGMotion.exe'))); manifiesto='rgmotion-version.json'; error=(Fecha-Archivo (Join-Path $roaming 'RG Motion\actualizacion.log')); estado='sin_datos' },
    [ordered]@{ id='rgtool'; nombre='RG TOOL Studio'; version=(Version-DeExe @((Join-Path $pf 'RGTOOL\RGTOOL.exe'), (Join-Path $local 'Programs\RGTOOL\RGTOOL.exe'))); manifiesto='rgtool-version.json'; error=(Fecha-Archivo (Join-Path $local 'RGTOOL\crash.log')); estado='sin_datos' },
    [ordered]@{ id='rgtool_ropa'; nombre='RG TOOL Ropa'; version=(Version-DeExe @((Join-Path $pf 'RGTOOL Ropa\RGTOOL.exe'), (Join-Path $local 'Programs\RGTOOL Ropa\RGTOOL.exe'))); manifiesto='rgtool-ropa-version.json'; error=$null; estado='sin_datos' },
    [ordered]@{ id='rgos'; nombre='RG OS'; version=$null; manifiesto=$null; error=$null; estado='sin_datos' },
    [ordered]@{ id='rgapps'; nombre='RG Apps'; version=(Version-DeExe @((Join-Path $pf 'RG Visual Systems\RG Apps\RGApps.exe'))); manifiesto='rgos-version.json'; error=$null; estado='sin_datos' },
    [ordered]@{ id='rgblender'; nombre='RG Blender'; version=(Version-Blender); manifiesto='rgblender-version.json'; error=$null; estado='sin_datos' }
)
$motion = Estado-Motion (Join-Path $roaming 'RG Motion\estado.txt')
$productos[1].estado = $motion.motor
$productos[1].atajos_ocupados = $motion.atajos_ocupados
$errorCaptura = Error-MotorMotion (Join-Path $roaming 'RG Motion\motor.log')
if ($errorCaptura -and (!$productos[1].error -or $errorCaptura -gt $productos[1].error)) {
    $productos[1].error = $errorCaptura
    $productos[1].categoria_error = 'captura_o_motor'
} elseif ($productos[1].error) { $productos[1].categoria_error = 'actualizacion' }
$nombreOs = Nombre-RGOS
if ($nombreOs) { $productos[4].estado = 'instalado'; $productos[4].edicion = $nombreOs }
foreach ($p in $productos) {
    $p.version_publicada = $null
    if ($ConsultarActualizaciones -and $p.manifiesto -and $p.version) { $p.version_publicada = Version-Publicada $p.manifiesto }
    $p.actualizacion = if ($p.id -eq 'rgos') { if ($nombreOs) { 'no_aplica' } else { 'sin_instalar' } } else { Comparar-Version $p.version $p.version_publicada }
    $tipo = if ($p.Contains('categoria_error')) { $p.categoria_error } elseif ($p.error) { 'aplicacion' } else { $null }
    $p.error = if ($p.error) { [ordered]@{ registro_presente=$true; ultima_modificacion=$p.error; tipo=$tipo } } else { [ordered]@{ registro_presente=$false; ultima_modificacion=$null; tipo=$null } }
    if ($p.Contains('categoria_error')) { $p.Remove('categoria_error') }
    $p.validacion = if ($recibosValidos.ContainsKey($p.id) -and $p.version -and $recibosValidos[$p.id].version -eq $p.version) {
        $recibosValidos[$p.id]
    } else { $null }
    $p.Remove('manifiesto')
}
$informe = [ordered]@{
    esquema = 'rg-diagnostico/1'
    generado = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    red_consultada = [bool]$ConsultarActualizaciones
    productos = $productos
    limites = @('Un registro presente no demuestra que el error siga ocurriendo.', 'La consulta de versiones es informativa: este informe no verifica firmas ni instala.', 'Las pruebas de desarrollo y el rendimiento real no se infieren de esta PC.')
}
New-Item -ItemType Directory -Path $Salida -Force | Out-Null
$nombre = 'Informe-RG-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
$json = Join-Path $Salida ($nombre + '.json')
$md = Join-Path $Salida ($nombre + '.md')
$informe | ConvertTo-Json -Depth 7 | Set-Content -LiteralPath $json -Encoding UTF8
$lineas = New-Object 'Collections.Generic.List[string]'
$lineas.Add('# Informe de diagnóstico RG')
$lineas.Add('')
$lineas.Add('Generado: ' + $informe.generado + ' · Consulta de versiones: ' + $(if ($ConsultarActualizaciones) { 'sí, informativa' } else { 'no' }))
$lineas.Add('')
$lineas.Add('| Producto | Versión local | Versión publicada | Actualización | Estado | Registro de errores | Prueba aportada |')
$lineas.Add('| --- | --- | --- | --- | --- | --- | --- |')
$etiquetas = @{
    al_dia='Al día'; version_nueva='Nueva versión'; version_local_mas_nueva='Local más nueva'
    no_consultado='Sin consultar'; no_disponible='No disponible'; sin_instalar='Sin instalar'; no_aplica='No aplica'
    sin_datos='Sin datos'; instalado='Instalado'; activo='Activo'; pausado='Pausado'; apagado='Apagado'; 'en espera'='En espera'
    aplicacion='Aplicación'; actualizacion='Actualización'; captura_o_motor='Captura o motor'
}
foreach ($p in $productos) {
    $localV = if ($p.version) { $p.version } elseif ($p.id -eq 'rgos' -and $p.edicion) { $p.edicion } else { 'No detectado' }
    $publicada = if ($p.version_publicada) { $p.version_publicada } else { '—' }
    $err = if ($p.error.registro_presente) { $etiquetas[$p.error.tipo] + ' (' + $p.error.ultima_modificacion + ')' } else { 'Sin registro local' }
    $prueba = if ($p.validacion) { $p.validacion.resultado + ' · ' + $p.validacion.tipo + ' · ' + $p.validacion.fecha } else { 'Sin recibo' }
    $lineas.Add('| ' + $p.nombre + ' | ' + $localV + ' | ' + $publicada + ' | ' + $etiquetas[$p.actualizacion] + ' | ' + $etiquetas[$p.estado] + ' | ' + $err + ' | ' + $prueba + ' |')
}
$lineas.Add('')
$lineas.Add('## Límites y privacidad')
$lineas.Add('')
foreach ($limite in $informe.limites) { $lineas.Add('- ' + $limite) }
$lineas.Add('- No se incluyen claves, identificadores del equipo, rutas personales, ajustes ni texto de registros. Revisa ambos archivos antes de compartirlos.')
$lineas.Add('- Las pruebas aportadas son recibos locales, no comprobaciones repetidas por este script.')
$lineas | Set-Content -LiteralPath $md -Encoding UTF8
Write-Output "Informe Markdown: $md"
Write-Output "Informe JSON: $json"
