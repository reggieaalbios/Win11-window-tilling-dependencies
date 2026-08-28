[CmdletBinding()]
param([Parameter(Mandatory)][string]$PythonPath,[string]$OutputDirectory)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$release = Get-Content -LiteralPath (Join-Path $root 'release.json') -Raw | ConvertFrom-Json
if (-not $OutputDirectory) { $OutputDirectory = Join-Path $root 'dist' }
if (-not (Test-Path -LiteralPath $PythonPath)) { throw "Python executable not found: $PythonPath" }
$pythonVersion = & $PythonPath -c 'import sys; print(str(sys.version_info.major)+chr(46)+str(sys.version_info.minor))'
if ($LASTEXITCODE -ne 0 -or $pythonVersion.Trim() -ne $release.build.python) { throw "Python $($release.build.python) is required; detected $pythonVersion." }
foreach ($overlay in @($release.overlays)) {
    $path = Join-Path $root ($overlay.file -replace '/','\')
    if (-not (Test-Path $path) -or (Get-FileHash $path -Algorithm SHA256).Hash -ne $overlay.sha256) { throw "Overlay hash mismatch: $($overlay.file)" }
}
$work = Join-Path ([IO.Path]::GetTempPath()) ('wwt-yasb-' + [guid]::NewGuid().ToString('N'))
try {
    $archive = Join-Path $work 'source.zip'
    New-Item -ItemType Directory -Path $work -Force | Out-Null
    Invoke-WebRequest -UseBasicParsing -Uri $release.upstream.url -OutFile $archive
    if ((Get-FileHash $archive -Algorithm SHA256).Hash -ne $release.upstream.sha256) { throw 'Upstream source hash mismatch.' }
    Expand-Archive -LiteralPath $archive -DestinationPath $work
    $source = Join-Path $work 'yasb-2.0.6'
    $pyproject = Join-Path $source 'pyproject.toml'
    $text = [IO.File]::ReadAllText($pyproject)
    $text = $text.Replace('pyvda @ git+https://github.com/amnweb/pyvda@master',('pyvda @ git+https://github.com/amnweb/pyvda@{0}' -f $release.dependencies.pyvda))
    $text = $text.Replace('qt-css-engine @ git+https://github.com/Video-Nomad/qt-css-engine@dev',('qt-css-engine @ git+https://github.com/Video-Nomad/qt-css-engine@{0}' -f $release.dependencies.qtCssEngine))
    [IO.File]::WriteAllText($pyproject,$text,(New-Object Text.UTF8Encoding($false)))
    Copy-Item (Join-Path $root 'overlays\shortcut_guide.py') (Join-Path $source 'src\core\widgets\yasb\shortcut_guide.py') -Force
    Copy-Item (Join-Path $root 'overlays\shortcut_guide_validation.py') (Join-Path $source 'src\core\validation\widgets\yasb\shortcut_guide.py') -Force
    $venv = Join-Path $work '.venv'
    & $PythonPath -m venv $venv
    $venvPython = Join-Path $venv 'Scripts\python.exe'
    & $venvPython -m pip install --disable-pip-version-check ($source + '[packaging]')
    if ($LASTEXITCODE -ne 0) { throw 'Pinned build dependency installation failed.' }
    Push-Location (Join-Path $source 'src')
    try {
        & $venvPython build.py build
        if ($LASTEXITCODE -ne 0) { throw 'YASB executable build failed.' }
        & $venvPython build.py bdist_msi
        if ($LASTEXITCODE -ne 0) { throw 'YASB MSI build failed.' }
    } finally { Pop-Location }
    $msi = Get-ChildItem (Join-Path $source 'src\dist\out') -Filter '*.msi' -File | Select-Object -First 1
    if (-not $msi) { throw 'Build produced no MSI.' }
    New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
    $output = Join-Path ([IO.Path]::GetFullPath($OutputDirectory)) $release.asset.file
    Copy-Item $msi.FullName $output -Force
    [pscustomobject]@{ Output=$output; Size=(Get-Item $output).Length; SHA256=(Get-FileHash $output -Algorithm SHA256).Hash; ExpectedSHA256=$release.asset.sha256 }
} finally {
    if (Test-Path $work) { Remove-Item $work -Recurse -Force }
}
