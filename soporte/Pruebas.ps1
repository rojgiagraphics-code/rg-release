#Requires -Version 5.1
$ErrorActionPreference = 'Stop'
$raiz = Join-Path ([IO.Path]::GetTempPath()) ('rg-diagnostico-test-' + [guid]::NewGuid().ToString('N'))
$anteriorApp = $env:APPDATA
$anteriorLocal = $env:LOCALAPPDATA
$secreto = 'SECRETO-DE-PRUEBA-908172'
try {
    $env:APPDATA = Join-Path $raiz 'roaming'
    $env:LOCALAPPDATA = Join-Path $raiz 'local'
    $motion = Join-Path $env:APPDATA 'RG Motion'
    $optimizer = Join-Path $env:APPDATA 'RGOptimizer'
    $tool = Join-Path $env:LOCALAPPDATA 'RGTOOL'
    foreach ($d in @($motion, $optimizer, $tool)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    @("estado=activo", "motivo=$secreto", 'teclas_ocupadas=F10') | Set-Content -LiteralPath (Join-Path $motion 'estado.txt')
    $secreto | Set-Content -LiteralPath (Join-Path $motion 'actualizacion.log')
    "2099-01-01 01:02:03.123 grabador: el clip falló: $secreto" | Set-Content -LiteralPath (Join-Path $motion 'motor.log')
    $secreto | Set-Content -LiteralPath (Join-Path $optimizer 'crash.log')
    $secreto | Set-Content -LiteralPath (Join-Path $tool 'crash.log')
    $secreto | Set-Content -LiteralPath (Join-Path $tool 'settings.json')
    $secreto | Set-Content -LiteralPath (Join-Path $optimizer 'license.key')
    $salida = Join-Path $raiz 'salida'
    $recibos = Join-Path $raiz 'recibos.json'
    $exe = Join-Path $env:ProgramFiles 'RG Motion\RGMotion.exe'
    $version = if (Test-Path -LiteralPath $exe) { ([string](Get-Item -LiteralPath $exe).VersionInfo.ProductVersion -split '[^0-9.]')[0] } else { '1.0.17' }
    ('[{"producto":"motion","version":"' + $version + '","resultado":"bien","tipo":"vm","fecha":"2026-12-09","texto":"' + $secreto + '"}]') | Set-Content -LiteralPath $recibos
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'Informe-RG.ps1') -Salida $salida -Recibos $recibos | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "El informe terminó con código $LASTEXITCODE" }
    $archivos = @(Get-ChildItem -LiteralPath $salida -File)
    if ($archivos.Count -ne 2) { throw 'Se esperaban exactamente un Markdown y un JSON.' }
    $md = Get-Content -LiteralPath ($archivos | Where-Object Extension -eq '.md' | Select-Object -First 1).FullName -Raw
    $json = Get-Content -LiteralPath ($archivos | Where-Object Extension -eq '.json' | Select-Object -First 1).FullName -Raw
    if ($md.Contains($secreto) -or $json.Contains($secreto)) { throw 'El informe copió contenido sensible.' }
    if ($md.Contains($raiz) -or $json.Contains($raiz)) { throw 'El informe copió una ruta personal.' }
    $j = $json | ConvertFrom-Json
    if ($j.esquema -ne 'rg-diagnostico/1' -or $j.red_consultada) { throw 'Esquema o modo de red incorrecto.' }
    $m = $j.productos | Where-Object id -eq 'motion' | Select-Object -First 1
    if ($m.estado -ne 'activo' -or $m.atajos_ocupados -ne 'si' -or -not $m.error.registro_presente -or
        $m.error.tipo -ne 'captura_o_motor' -or $m.error.ultima_modificacion -ne '2099-01-01 01:02') {
        throw 'No leyó correctamente los campos permitidos.'
    }
    if ((Test-Path -LiteralPath $exe) -and ($m.validacion.resultado -ne 'bien' -or $m.validacion.version -ne $m.version)) {
        throw 'No asoció el recibo a la versión instalada.'
    }
    if ($md -notmatch 'RG Optimizer' -or $md -notmatch 'RG TOOL Studio') { throw 'Faltan productos en Markdown.' }
    'BIEN: dos formatos, campos permitidos y sin secretos ni rutas personales.'
} finally {
    $env:APPDATA = $anteriorApp
    $env:LOCALAPPDATA = $anteriorLocal
    $temporal = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\') + '\'
    $resuelta = [IO.Path]::GetFullPath($raiz)
    if ($resuelta.StartsWith($temporal, [StringComparison]::OrdinalIgnoreCase) -and
        [IO.Path]::GetFileName($resuelta).StartsWith('rg-diagnostico-test-')) {
        Remove-Item -LiteralPath $resuelta -Recurse -Force -ErrorAction SilentlyContinue
    }
}
