# Geometry Wars: Galaxies recomp: Windows build driver (the Makefile's steps).
# Run from a "Developer PowerShell for VS 2022" (MSVC, CMake and Ninja on PATH),
# in the repository root:
#
#   tools\build-windows.ps1 submodules
#   tools\build-windows.ps1 tools
#   tools\build-windows.ps1 extract -Rom "C:\path\to\Geometry Wars - Galaxies (USA).rvz"
#   tools\build-windows.ps1 run
#
# -Backend c|llvm (default c), -RunArgs "--graphics D3D12"
param(
    [Parameter(Position = 0, Mandatory = $true)]
    [ValidateSet('submodules', 'patches', 'tools', 'extract', 'verify', 'recompile', 'run')]
    [string]$Step,
    [string]$Rom = '',
    [string]$Backend = 'c',
    [string]$UserDir = 'user',
    [string]$RunArgs = ''
)
$ErrorActionPreference = 'Stop'

$GameId   = 'RGLE7D'
$DolSha1  = 'a09042346f63a1569fe51b5a6da8b65e2c4f31db'
$MgDir    = 'lib/ModernGekko'
$MgBuild  = 'build/moderngekko'
$PortBin  = "$MgBuild/moderngekko-port.exe"
$DiscTool = "$MgBuild/Binaries/dolphin-tool.exe"
$GameDir  = "game/$GameId"
$Modules  = 'modules'

function Invoke-Checked([string]$exe, [string[]]$arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "$exe failed ($LASTEXITCODE)" }
}

# Our changes to the submodules: lib-patches/<submodule>/*.patch, applied in
# order; one that is already applied is skipped.
function Install-Patches {
    # lib-patches/ModernGekko patches ModernGekko; lib-patches/dolphin its
    # Dolphin (vendor/dolphin).
    $targets = [ordered]@{ 'ModernGekko' = $MgDir; 'dolphin' = "$MgDir/vendor/dolphin" }
    foreach ($name in $targets.Keys) {
        $repo = $targets[$name]
        foreach ($p in (Get-ChildItem "lib-patches/$name/*.patch" -ErrorAction SilentlyContinue | Sort-Object Name)) {
            git -C $repo apply --reverse --check $p.FullName 2>$null
            if ($LASTEXITCODE -eq 0) { Write-Host "applied: $name/$($p.Name)"; continue }
            Invoke-Checked git @('-C', $repo, 'apply', $p.FullName)
            Write-Host "applying: $name/$($p.Name)"
        }
    }
}

function Test-Game {
    $dol = "$GameDir/sys/main.dol"
    if (-not (Test-Path $dol)) { throw "No game at $GameDir; run: tools\build-windows.ps1 extract -Rom <disc>" }
    $sum = (Get-FileHash -Algorithm SHA1 $dol).Hash.ToLower()
    if ($sum -ne $DolSha1) { throw "main.dol SHA-1 $sum is not Geometry Wars: Galaxies (USA) $GameId ($DolSha1)" }
    Write-Host "main.dol OK ($GameId)"
}

switch ($Step) {
    'submodules' {
        Invoke-Checked git @('submodule', 'update', '--init', '--depth', '1', $MgDir)
        Invoke-Checked git @('-C', $MgDir, 'submodule', 'update', '--init', '--depth', '1', 'vendor/dolphin')
        $dolphin = "$MgDir/vendor/dolphin"
        $paths = (git -C $dolphin config -f .gitmodules --get-regexp 'submodule\..*\.path') |
            ForEach-Object { ($_ -split ' ', 2)[1] } |
            Where-Object { $_ -notmatch '^Externals/(Qt|FFmpeg-bin|mGBA/mgba|libadrenotools)$' }
        Invoke-Checked git (@('-C', $dolphin, 'submodule', 'update', '--init', '--recursive', '--depth', '1', '--jobs', '4') + $paths)
        Install-Patches
    }
    'tools' {
        Install-Patches
        Invoke-Checked cmake @('-S', $MgDir, '-B', $MgBuild, '-G', 'Ninja', '-DCMAKE_BUILD_TYPE=Release',
            '-DBUILD_TESTING=OFF', '-DMODERNGEKKO_ENABLE_DISC_TOOL=ON', '-DMODERNGEKKO_WII_CLASSIC_CONTROLLERS=ON')
        Invoke-Checked cmake @('--build', $MgBuild, '--target', 'moderngekko-port', 'moderngekko-run', 'dolphin-tool')
    }
    'extract' {
        if (-not $Rom) { throw 'Pass -Rom <path to your disc image (ISO, RVZ, WBFS...)>' }
        if (-not (Test-Path $Rom)) { throw "Not found: $Rom" }
        if (-not (Test-Path $DiscTool)) { throw 'Build the tools first: tools\build-windows.ps1 tools' }
        $tmp = "$GameDir.tmp"
        Remove-Item -Recurse -Force $tmp, $GameDir -ErrorAction SilentlyContinue
        Invoke-Checked $DiscTool @('extract', '-q', '-g', '-i', $Rom, '-o', $tmp)
        New-Item -ItemType Directory -Force game | Out-Null
        if (Test-Path "$tmp/DATA") { Move-Item "$tmp/DATA" $GameDir; Remove-Item -Recurse -Force $tmp }
        else { Move-Item $tmp $GameDir }
        Test-Game
    }
    'patches' { Install-Patches }
    'verify' { Test-Game }
    'recompile' {
        Test-Game
        Invoke-Checked $PortBin @('build', $GameDir, '--backend', $Backend, '--toolchain', 'msvc', '--output', $Modules)
    }
    'run' {
        Test-Game
        # Our default game settings (the Lambda unlock), unless the user has their own.
        New-Item -ItemType Directory -Force "$UserDir/GameSettings" | Out-Null
        if (-not (Test-Path "$UserDir/GameSettings/$GameId.ini")) {
            Copy-Item "config/GameSettings/$GameId.ini" "$UserDir/GameSettings/"
        }
        $extra = @('--user-dir', $UserDir)
        if ($RunArgs) { $extra += ($RunArgs -split ' ') }
        Invoke-Checked $PortBin (@('run', $GameDir, '--backend', $Backend, '--toolchain', 'msvc', '--output', $Modules, '--') + $extra)
    }
}
