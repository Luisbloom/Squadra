param(
    [string]$Supabase = 'supabase',
    [switch]$Probar,
    [switch]$Chrome,
    [string]$ChromeDriver = 'chromedriver'
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path -Parent $PSScriptRoot
$demo = Join-Path $raiz '.dart_tool/demo-local'
$config = Join-Path $demo 'supabase'
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Guardar-Json($ruta, $valor) {
    [IO.File]::WriteAllText($ruta, ($valor | ConvertTo-Json -Depth 5), $utf8)
}

function Comprobar-Salida($paso) {
    if ($LASTEXITCODE -ne 0) { throw "Ha fallado: $paso (salida $LASTEXITCODE)." }
}

function Ejecutar-Sql([string]$sql, [string]$paso) {
    # Por archivo y no por tubería: PowerShell 5.1 estropea los acentos al
    # pasar texto a un ejecutable, y las pruebas comparan mensajes como «sesión».
    $contenedor = 'supabase_db_squadra-demo-local'
    $temporal = [IO.Path]::GetTempFileName()
    try {
        [IO.File]::WriteAllText($temporal, $sql, $utf8)
        docker cp $temporal "${contenedor}:/tmp/paso.sql" | Out-Null
        Comprobar-Salida "copia de $paso"
        docker exec $contenedor psql -Xq -U postgres -d postgres -v ON_ERROR_STOP=1 -f /tmp/paso.sql
        Comprobar-Salida $paso
    } finally {
        Remove-Item $temporal -ErrorAction SilentlyContinue
    }
}

Push-Location $raiz
$antesModo = $env:SQUADRA_SUPABASE
$antesConfig = $env:SQUADRA_CONFIG_PRUEBAS
try {
    New-Item -ItemType Directory -Force -Path $config | Out-Null
    Copy-Item 'supabase/migrations' -Destination $config -Recurse -Force
    # La migracion historica contiene la URL del proyecto alojado. La copia
    # local solo puede contactar con su propia pasarela Docker.
    $cron = Join-Path $config 'migrations/20261125081938_recordatorios_diarios.sql'
    $sqlCron = [IO.File]::ReadAllText($cron).Replace(
        'https://yjajovrwnpobcwxffhsz.supabase.co/', 'http://kong:8000/')
    [IO.File]::WriteAllText($cron, $sqlCron, $utf8)
    $toml = @'
project_id = "squadra-demo-local"
[api]
port = 55321
[db]
port = 55322
shadow_port = 55320
major_version = 17
[studio]
enabled = false
[analytics]
enabled = false
[local_smtp]
enabled = false
[auth]
site_url = "http://localhost:5301/"
[auth.mfa.totp]
enroll_enabled = true
verify_enabled = true
'@
    [IO.File]::WriteAllText((Join-Path $config 'config.toml'), $toml, $utf8)
    # Esta carpeta se genera desde cero fuera de supabase/.temp del proyecto.
    # start/status son locales en la CLI 3. Nunca se enlaza el proyecto.
    $arranque = & $Supabase start --workdir $demo --exclude 'studio,postgres-meta,imgproxy,edge-runtime,vector,logflare,supavisor,mailpit'
    if ($LASTEXITCODE -ne 0) { Write-Warning ($arranque -join [Environment]::NewLine) }
    Comprobar-Salida 'arranque del Supabase local'
    & $Supabase migration up --workdir $demo | Out-Null
    Comprobar-Salida 'migraciones locales'
    $salida = & $Supabase status --workdir $demo -o json
    Comprobar-Salida 'estado del Supabase local'
    $estado = $salida | Out-String | ConvertFrom-Json
    $url = [uri]$estado.API_URL
    if (!$url.IsLoopback -or $url.Port -ne 55321) { throw 'La API no es la demo local esperada.' }
    $publica = $estado.PUBLISHABLE_KEY
    if (!$publica) { $publica = $estado.ANON_KEY }
    if (!$publica) { throw 'Falta la clave publica del Supabase local.' }
    $app = @{ SUPABASE_URL = $url.GetLeftPart('Authority'); SUPABASE_PUBLISHABLE_KEY = $publica }
    $envApp = "SUPABASE_URL=$($app.SUPABASE_URL)`nSUPABASE_PUBLISHABLE_KEY=$publica`n"
    [IO.File]::WriteAllText((Join-Path $demo '.env'), $envApp, $utf8)

    $rutaCuentas = Join-Path $demo 'cuentas_prueba.json'
    if (Test-Path $rutaCuentas) {
        $clave = (Get-Content $rutaCuentas -Raw | ConvertFrom-Json).clave
    } else {
        $clave = [guid]::NewGuid().ToString('N')
    }
    if ($clave -notmatch '^[a-fA-F0-9]{32}$') { throw 'El fichero de cuentas locales es invalido.' }
    $cuentas = @{
        clave = $clave; ajena = 'nora@squadra.test'
        prueba = @{
            responsable = 'prueba.responsable@squadra.test'; capitana = 'prueba.capitana@squadra.test'
            jugador = 'prueba.jugador@squadra.test'
        }
    }
    Guardar-Json $rutaCuentas $cuentas
    $altas = [IO.File]::ReadAllText((Join-Path $raiz 'supabase/demo/cuentas.sql')).Replace('CLAVE_DE_PRUEBA', $clave)
    Ejecutar-Sql $altas 'cuentas de la demo'
    foreach ($archivo in 'semilla', 'relleno', 'cuotas') {
        Ejecutar-Sql ([IO.File]::ReadAllText((Join-Path $raiz "supabase/demo/$archivo.sql"))) $archivo
    }
    Ejecutar-Sql ([IO.File]::ReadAllText((Join-Path $raiz 'test/supabase/demo.sql'))) 'verificacion de la demo'
    foreach ($correo in @('lucia','ana','marcos','nora','prueba.responsable','prueba.capitana','prueba.jugador')) {
        $peticion = @{ email = "$correo@squadra.test"; password = $clave } | ConvertTo-Json
        $sesion = Invoke-RestMethod -Method Post -Uri "$($app.SUPABASE_URL)/auth/v1/token?grant_type=password" -Headers @{apikey = $publica} -ContentType 'application/json' -Body $peticion
        if (!$sesion.access_token) { throw "No se pudo autenticar la cuenta $correo." }
    }
    Write-Host 'Demo verificada. Configuracion local en .dart_tool/demo-local.'
    if ($Probar -or $Chrome) {
        # Recién arrancado, Realtime pierde la primera suscripción: se calienta
        # antes de las pruebas en directo.
        & node (Join-Path $PSScriptRoot 'calentar-realtime.mjs') $app.SUPABASE_URL $publica
        Comprobar-Salida 'arranque de Realtime'
        foreach ($archivo in Get-ChildItem 'test/supabase/*.sql' | Where-Object Name -ne 'demo.sql') {
            Ejecutar-Sql ([IO.File]::ReadAllText($archivo.FullName)) $archivo.Name
        }
        $env:SQUADRA_SUPABASE = '1'
        $env:SQUADRA_CONFIG_PRUEBAS = $demo
        & flutter test --no-pub test/supabase --reporter expanded
        Comprobar-Salida 'recorridos de servicios'
    }
    if ($Chrome) {
        $defines = $app.Clone()
        $defines.AGENDA_TEMPORADA_ID = 'd0000000-0000-4000-8000-000000000001'
        $defines.AGENDA_CORREO_CAPITANA = 'ana@squadra.test'
        $defines.AGENDA_CLAVE_CAPITANA = $clave
        $defines.AGENDA_CORREO_JUGADOR = 'marcos@squadra.test'
        $defines.AGENDA_CLAVE_JUGADOR = $clave
        $defines.PERFIL_CORREO_PRUEBA = $cuentas.ajena
        $defines.PERFIL_CLAVE_PRUEBA = $clave
        $ruta = Join-Path $demo 'chrome.json'
        Guardar-Json $ruta $defines
        $driver = Start-Process -FilePath $ChromeDriver -ArgumentList '--port=4457' -WindowStyle Hidden -PassThru
        try {
            foreach ($caso in 'agenda','foto_perfil') {
                & flutter drive --no-pub --driver=test_driver/integration_test.dart "--target=integration_test/${caso}_test.dart" -d web-server --browser-name=chrome --driver-port=4457 --headless "--dart-define-from-file=$ruta"
                Comprobar-Salida "interfaz de $caso"
            }
        } finally {
            if (!$driver.HasExited) { Stop-Process -Id $driver.Id }
        }
    }
} finally {
    $env:SQUADRA_SUPABASE = $antesModo
    $env:SQUADRA_CONFIG_PRUEBAS = $antesConfig
    Pop-Location
}
