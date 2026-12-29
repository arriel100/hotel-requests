# Installs everything the demo needs. Safe to run again: finished steps are skipped.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$log = Join-Path $PSScriptRoot 'install-log.txt'
Start-Transcript -Path $log -Append | Out-Null

function Step($t) { Write-Host "`n=== $t ===" -ForegroundColor Cyan }
function Check($what) { if ($LASTEXITCODE -ne 0) { throw "$what failed (code $LASTEXITCODE)" } }

try {
  $dev     = 'C:\dev'
  $flutter = "$dev\flutter"
  $sdk     = "$env:LOCALAPPDATA\Android\Sdk"
  $studio  = "$env:ProgramFiles\Android\Android Studio"
  $avd     = 'Pixel_9a'
  $tmp     = Join-Path $env:TEMP 'hotel-setup'
  New-Item -ItemType Directory -Force $dev, $sdk, $tmp | Out-Null

  Step '1/7 Checking this computer'
  $free = [math]::Round((Get-PSDrive C).Free / 1GB)
  $cs   = Get-CimInstance Win32_ComputerSystem
  $ram  = [math]::Round($cs.TotalPhysicalMemory / 1GB)
  Write-Host "Free disk: $free GB   Memory: $ram GB   Hypervisor on: $($cs.HypervisorPresent)"
  if ($free -lt 20) { throw "Need about 20 GB free on C:, found $free GB. Free some space and run again." }
  if ($ram -lt 8)   { Write-Warning 'Less than 8 GB memory: the phone emulator will be slow. Close other programs.' }

  Step '2/7 Android Studio (approve the Windows prompt if it appears)'
  if (Test-Path "$studio\bin\studio64.exe") { Write-Host 'Already installed' }
  else {
    winget install --id Google.AndroidStudio -e --source winget
    if (-not (Test-Path "$studio\bin\studio64.exe")) { throw 'Android Studio was not found after the install.' }
  }
  $env:JAVA_HOME = "$studio\jbr"

  Step '3/7 Flutter'
  if (Test-Path "$flutter\bin\flutter.bat") { Write-Host 'Already installed' }
  else {
    $base = 'https://storage.googleapis.com/flutter_infra_release/releases'
    $rel  = Invoke-RestMethod "$base/releases_windows.json"
    $cur  = $rel.releases | Where-Object { $_.hash -eq $rel.current_release.stable -and $_.channel -eq 'stable' -and $_.dart_sdk_arch -ne 'arm64' } | Select-Object -First 1
    Write-Host "Downloading Flutter $($cur.version) (about 1 GB, please wait)"
    $zip = "$tmp\flutter.zip"
    Invoke-WebRequest "$base/$($cur.archive)" -OutFile $zip -UseBasicParsing
    if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne $cur.sha256) { throw 'Flutter download is damaged. Run again.' }
    tar -xf $zip -C $dev; Check 'Unpacking Flutter'
    Remove-Item $zip
  }
  $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
  if ($userPath -notlike "*$flutter\bin*") { [Environment]::SetEnvironmentVariable('Path', "$userPath;$flutter\bin", 'User') }
  $env:Path = "$flutter\bin;$env:Path"

  Step '4/7 Android command-line tools'
  $sm = "$sdk\cmdline-tools\latest\bin\sdkmanager.bat"
  if (Test-Path $sm) { Write-Host 'Already installed' }
  else {
    $zip = "$tmp\cmdline.zip"
    Invoke-WebRequest 'https://dl.google.com/android/repository/commandlinetools-win-14742923_latest.zip' -OutFile $zip -UseBasicParsing
    Expand-Archive $zip "$tmp\cl" -Force
    New-Item -ItemType Directory -Force "$sdk\cmdline-tools" | Out-Null
    Move-Item "$tmp\cl\cmdline-tools" "$sdk\cmdline-tools\latest"
  }
  $env:ANDROID_HOME = $sdk
  [Environment]::SetEnvironmentVariable('ANDROID_HOME', $sdk, 'User')

  Step '5/7 Google licenses: read them, then type y and Enter for each one you accept'
  & $sm "--sdk_root=$sdk" --licenses

  Step '6/7 Android 16 image with Google Play, and the emulator (several GB)'
  $image = 'system-images;android-36;google_apis_playstore;x86_64'
  & $sm "--sdk_root=$sdk" 'platform-tools' 'emulator' 'platforms;android-36' 'build-tools;36.0.0' $image; Check 'Android packages'

  Step '7/7 Pixel 9a virtual phone'
  $am = "$sdk\cmdline-tools\latest\bin\avdmanager.bat"
  if ((& "$sdk\emulator\emulator.exe" -list-avds) -contains $avd) { Write-Host 'Already created' }
  else { 'no' | & $am create avd -n $avd -k $image -d 'pixel_9a'; Check 'Creating the Pixel 9a' }
  $ini = "$env:USERPROFILE\.android\avd\$avd.avd\config.ini"
  if (Test-Path $ini) {
    $t = Get-Content $ini | Where-Object { $_ -notmatch '^hw\.keyboard\s*=' }
    [IO.File]::WriteAllLines($ini, [string[]]($t + 'hw.keyboard=yes'))
  }

  & flutter config --android-sdk $sdk --jdk-dir "$studio\jbr" --no-analytics | Out-Null
  & flutter doctor -v
  & "$sdk\emulator\emulator.exe" -accel-check
  Write-Host "`nDONE. Go back to Claude and write: install finished" -ForegroundColor Green
}
catch { Write-Host "`nSTOPPED: $_" -ForegroundColor Red; Write-Host "Tell Claude. The details are in $log" }
finally { Stop-Transcript | Out-Null }
