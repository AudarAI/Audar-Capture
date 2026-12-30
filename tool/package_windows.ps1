$ErrorActionPreference = 'Stop'
Set-Location "$PSScriptRoot/.."
$version = $env:VERSION
if ($version -notmatch '^\d+\.\d+\.\d+$') { throw 'Expected VERSION=x.y.z' }
flutter build windows --release --no-pub
if ($LASTEXITCODE) { exit $LASTEXITCODE }
$bundle = 'build/windows/x64/runner/Release'
if (!(Test-Path "$bundle/audar.exe")) { throw 'Missing executable' }
$vs = & "${env:ProgramFiles(x86)}/Microsoft Visual Studio/Installer/vswhere.exe" -latest -property installationPath
$crt = Get-ChildItem "$vs/VC/Redist/MSVC/*/x64/Microsoft.VC*.CRT" -Directory |
  Sort-Object FullName -Descending | Select-Object -First 1
if (!$crt) { throw 'VC redistributable missing' }
Copy-Item "$($crt.FullName)/*.dll" $bundle
$iscc = "${env:ProgramFiles(x86)}/Inno Setup 6/ISCC.exe"
if (!(Test-Path $iscc)) { throw 'Inno Setup 6 missing' }
& $iscc "/DVersion=$version" 'tool/package_windows.iss'
if ($LASTEXITCODE) { exit $LASTEXITCODE }
$installer = (Get-Item 'out/*.exe').FullName
Get-AuthenticodeSignature $installer | Format-List Status,StatusMessage
# Isolate the silent install on this ephemeral Windows runner.
$target = "$env:RUNNER_TEMP/AudarSmoke"
function Invoke-InstallerCheck($exe, $arguments) {
  $process = Start-Process -FilePath $exe -ArgumentList $arguments -Wait -PassThru
  if ($process.ExitCode) { throw "Installer returned $($process.ExitCode)" }
}
1..2 | ForEach-Object {
  Invoke-InstallerCheck $installer "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR=`"$target`""
  foreach ($file in 'audar.exe','flutter_windows.dll','vcruntime140.dll','msvcp140.dll','data/app.so') {
    if (!(Test-Path "$target/$file")) { throw "Missing $file" }
  }
}
Invoke-InstallerCheck "$target/unins000.exe" '/VERYSILENT /NORESTART'
if (Test-Path "$target/audar.exe") { throw 'Uninstall failed' }
