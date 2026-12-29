# Starts the demo: server, Pixel 9a and the app.
$ErrorActionPreference = 'Stop'
$root    = Split-Path $PSScriptRoot
$sdk     = "$env:LOCALAPPDATA\Android\Sdk"
$jdk     = "$env:ProgramFiles\Android\Android Studio\jbr"
$env:JAVA_HOME = $jdk; $env:ANDROID_HOME = $sdk
$env:Path = "C:\dev\flutter\bin;$sdk\platform-tools;$env:Path"
Start-Transcript -Path (Join-Path $PSScriptRoot 'run-log.txt') | Out-Null
function Check($what) { if ($LASTEXITCODE -ne 0) { throw "$what failed (code $LASTEXITCODE)" } }
function Up { try { (Invoke-RestMethod 'http://127.0.0.1:8080/api/health' -TimeoutSec 2).ok } catch { $false } }
try {
  Write-Host "`n=== Server: build and test ===" -ForegroundColor Cyan
  Set-Location "$root\server"
  $src = Get-ChildItem 'src\main\java' -Recurse -Filter *.java | ForEach-Object { $_.FullName }
  $tst = Get-ChildItem 'src\test\java' -Recurse -Filter *.java | ForEach-Object { $_.FullName }
  & "$jdk\bin\javac.exe" -encoding UTF-8 --release 17 -cp 'lib\*' -d 'target\classes' $src; Check 'Building the server'
  & "$jdk\bin\javac.exe" -encoding UTF-8 --release 17 -cp 'target\classes;lib\*' -d 'target\test-classes' $tst; Check 'Building the tests'
  & "$jdk\bin\java.exe" '-Dfile.encoding=UTF-8' -cp 'target\classes;target\test-classes;lib\*' org.junit.runner.JUnitCore il.hotel.ApiTest il.hotel.StatusTest; Check 'Server tests'
  if (-not (Up)) {
    Start-Process "$jdk\bin\java.exe" -ArgumentList '-cp', '"target\classes;lib\*"', 'il.hotel.Main' -WorkingDirectory "$root\server" -WindowStyle Minimized
    foreach ($n in 1..20) { if (Up) { break }; Start-Sleep 1 }
    if (-not (Up)) { throw 'The server did not start. Is another program using port 8080?' }
  }

  Write-Host "`n=== App: prepare, check and test ===" -ForegroundColor Cyan
  Set-Location "$root\app"
  if (-not (Test-Path 'android\app\src\main\AndroidManifest.xml')) {
    & flutter create --platforms=android --org il.hotel --project-name hotel_requests .; Check 'Creating the Android project'
    if (Test-Path 'test\widget_test.dart') { Remove-Item 'test\widget_test.dart' }
  }
  & flutter pub get; Check 'Downloading app packages'
  & flutter analyze --no-fatal-infos; Check 'Code check'
  & flutter test; Check 'App tests'

  Write-Host "`n=== Pixel 9a ===" -ForegroundColor Cyan
  if (-not ((& adb devices) -match 'emulator-\d+\s+device')) {
    Start-Process "$sdk\emulator\emulator.exe" -ArgumentList '-avd', 'Pixel_9a', '-no-boot-anim'
    & adb wait-for-device
    foreach ($n in 1..150) { if ("$(& adb shell getprop sys.boot_completed)".Trim() -eq '1') { break }; Start-Sleep 2 }
  }
  $dev = ((& adb devices) -match 'emulator-\d+\s+device' | Select-Object -First 1) -split '\s+' | Select-Object -First 1
  if (-not $dev) { throw 'The virtual phone did not start.' }
  Write-Host 'Installing the app. The first time takes several minutes.'
  & flutter build apk --debug; Check 'Building the app'
  & adb -s $dev install -r 'build\app\outputs\flutter-apk\app-debug.apk'; Check 'Installing the app'
  & adb -s $dev shell am start -n il.hotel.hotel_requests/.MainActivity; Check 'Opening the app'
  Write-Host "`nREADY. The app is open on the Pixel 9a." -ForegroundColor Green
}
catch { Write-Host "`nSTOPPED: $_" -ForegroundColor Red; Write-Host 'Tell Claude. The details are in setup\run-log.txt' }
finally { Stop-Transcript | Out-Null }
