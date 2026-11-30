$ErrorActionPreference = 'Stop'
$android = Join-Path $PSScriptRoot '../android'
$almacen = Join-Path $android 'squadra-release.jks'
$propiedades = Join-Path $android 'key.properties'
if ((Test-Path -LiteralPath $almacen) -or (Test-Path -LiteralPath $propiedades)) {
    throw 'Ya existe material de firma. Conserva o restaura la pareja original.'
}
$keytool = (Get-Command keytool -ErrorAction SilentlyContinue).Source
if (!$keytool) { $keytool = Join-Path $env:ProgramFiles 'Android/Android Studio/jbr/bin/keytool.exe' }
$bytes = New-Object byte[] 32
$azar = [Security.Cryptography.RandomNumberGenerator]::Create()
try { $azar.GetBytes($bytes) } finally { $azar.Dispose() }
$clave = [Convert]::ToBase64String($bytes)
$env:SQUADRA_CLAVE_TEMPORAL = $clave
try {
    & $keytool -genkeypair -storetype PKCS12 -keystore $almacen -alias squadra -keyalg RSA -keysize 3072 -validity 10000 -dname 'CN=Squadra' -storepass:env SQUADRA_CLAVE_TEMPORAL
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo crear la clave de publicación.' }
    @("storeFile=squadra-release.jks","keyAlias=squadra","storePassword=$clave","keyPassword=$clave") |
        Set-Content -LiteralPath $propiedades -Encoding ascii
} finally {
    Remove-Item Env:SQUADRA_CLAVE_TEMPORAL
}
Write-Output 'Firma creada. Guarda una copia privada del almacén y de key.properties.'
