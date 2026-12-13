param(
    [string]$HostName = "localhost",
    [int]$Port = 5432,
    [string]$User = "postgres",
    [string]$SourceDb = "service_center",
    [string]$RestoreDb = "service_center_restore_test"
)
$ErrorActionPreference = "Stop"
$BackupDir = Join-Path $PSScriptRoot ""
$DumpFile = Join-Path $BackupDir "database.dump"
if ($RestoreDb -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { throw "Недопустимое имя тестовой БД: $RestoreDb" }

foreach ($tool in @("pg_dump", "createdb", "pg_restore", "psql")) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "Не найдена утилита $tool. Добавьте каталог bin PostgreSQL в PATH."
    }
}

Write-Host "Создание дампа $SourceDb -> $DumpFile"
& pg_dump -h $HostName -p $Port -U $User -d $SourceDb -Fc -f $DumpFile
if ($LASTEXITCODE -ne 0) { throw "pg_dump завершился с кодом $LASTEXITCODE" }

Write-Host "Проверка, что тестовая БД $RestoreDb ещё не существует"
$dbExists = & psql -h $HostName -p $Port -U $User -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '$RestoreDb'"
if ($LASTEXITCODE -ne 0) { throw "Не удалось проверить наличие тестовой БД" }
if (([string]$dbExists).Trim() -eq "1") { throw "БД $RestoreDb уже существует. Не удаляю её автоматически; выберите другое имя или проверьте вручную." }

Write-Host "Создание отдельной тестовой БД $RestoreDb"
& createdb -h $HostName -p $Port -U $User -T template0 $RestoreDb
if ($LASTEXITCODE -ne 0) { throw "createdb завершился с кодом $LASTEXITCODE" }

Write-Host "Восстановление дампа в $RestoreDb"
& pg_restore -h $HostName -p $Port -U $User -d $RestoreDb --exit-on-error $DumpFile
if ($LASTEXITCODE -ne 0) { throw "pg_restore завершился с кодом $LASTEXITCODE" }

Write-Host "Проверка A12. Если SQL завершится ошибкой, восстановление не считается успешным."
& psql -h $HostName -p $Port -U $User -d $RestoreDb -v ON_ERROR_STOP=1 -f (Join-Path $PSScriptRoot "..\sql\12_restore_verify.sql")
if ($LASTEXITCODE -ne 0) { throw "Проверка 12_restore_verify.sql завершилась с кодом $LASTEXITCODE" }
Write-Host "A12: команды завершились успешно. Сохраните этот лог и результаты SQL в evidence."
