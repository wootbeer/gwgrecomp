# Geometry Wars: Galaxies recomp: Windows build driver (the Makefile's steps).
# Run from a "Developer PowerShell for VS 2022" (MSVC, CMake and Ninja on PATH),
# in the repository root:
#
#   tools\build-windows.ps1 submodules
#   tools\build-windows.ps1 tools
#   tools\build-windows.ps1 extract -Rom "C:\path\to\Geometry Wars - Galaxies (USA).rvz"
#   tools\build-windows.ps1 run
#   tools\build-windows.ps1 launch      (the launcher: settings, Hacks page, netplay)
#   tools\build-windows.ps1 package     (a zip for players, in dist\)
#
# -RunArgs "--graphics D3D12"
# The game's code is translated from your disc as it runs. `recompile` still
# compiles it ahead into a module, which is slower to play (BUILDING.md,
# "A module compiled ahead"); run and launch take it with -UseModule.
# -Backend c|llvm (default c) and
# -Toolchain auto|clang|msvc: the compiler for that module. auto (the
# default) takes clang when it's installed (Visual Studio's "C++ Clang
# Compiler for Windows" component, or LLVM): minutes, where MSVC takes an hour.
param(
    [Parameter(Position = 0, Mandatory = $true)]
    [ValidateSet('submodules', 'patches', 'tools', 'extract', 'verify', 'recompile', 'run', 'launch', 'package')]
    [string]$Step,
    [string]$Rom = '',
    [string]$Backend = 'c',
    [string]$UserDir = 'user',
    [string]$RunArgs = '',
    [switch]$UseModule,
    [ValidateSet('auto', 'clang', 'msvc')]
    [string]$Toolchain = 'auto',
    # The online leaderboard server built in (leaderboard/README.md).
    [string]$LeaderboardUrl = 'https://gwg-leaderboard.wootbeer.workers.dev',
    # The netplay join-code and public-games server built in (tools/matchmaker/README.md).
    [string]$MatchmakerUrl = 'https://gwg-match.wootbeer.workers.dev'
)
$ErrorActionPreference = 'Stop'

# MSVC, CMake and Ninja: a plain PowerShell has none of them on PATH, so
# without cl.exe the script sets up Visual Studio's x64 developer shell itself
# (vswhere finds it; needs "Desktop development with C++", whose "C++ CMake
# tools for Windows" brings CMake and Ninja).
$Compiles = $Step -in 'tools', 'recompile', 'run', 'launch', 'package'
# A "Developer PowerShell for VS" window defaults to the 32-bit compiler
# (Hostx86\x86): it runs out of memory on the game code and builds a module the
# 64-bit game can't load, so anything but Hostx64\x64 gets the x64 shell too.
function Test-X64Cl {
    $cl = Get-Command cl.exe -ErrorAction SilentlyContinue
    return $cl -and ($cl.Source -match '\\Hostx64\\x64\\cl\.exe$')
}
if ($Compiles -and -not (Test-X64Cl)) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vs = if (Test-Path $vswhere) {
        & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    }
    if (-not $vs) {
        throw 'Visual Studio 2022 with "Desktop development with C++" was not found: install it (the free Community edition is fine), or run this from a "Developer PowerShell for VS 2022".'
    }
    # A "Developer PowerShell" window already holds one Visual Studio's
    # (often 32-bit) setup: clear it, or the two sets of headers mix (C2011).
    # vswhere picks the same Visual Studio every time, so the cache key holds.
    foreach ($v in 'INCLUDE', 'LIB', 'LIBPATH', 'EXTERNAL_INCLUDE', 'VSCMD_ARG_TGT_ARCH', 'VSCMD_ARG_HOST_ARCH', 'VSCMD_VER', 'VCToolsInstallDir') {
        Remove-Item "Env:$v" -ErrorAction SilentlyContinue
    }
    $env:PATH = (($env:PATH -split ';') | Where-Object { $_ -and ($_ -notmatch '\\Microsoft Visual Studio\\') -and ($_ -notmatch '\\Windows Kits\\') }) -join ';'
    Import-Module (Join-Path $vs 'Common7\Tools\Microsoft.VisualStudio.DevShell.dll')
    Enter-VsDevShell -VsInstallPath $vs -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64' | Out-Null
    if (-not (Test-X64Cl)) {
        throw "Visual Studio's 64-bit compiler wasn't set up (cl.exe is $((Get-Command cl.exe -ErrorAction SilentlyContinue).Source)). Run this from a plain PowerShell window."
    }
    Write-Host "Using Visual Studio at $vs (x64)"
}
foreach ($tool in 'cmake', 'ninja') {
    if ($Compiles -and -not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "$tool was not found: add ""C++ CMake tools for Windows"" in the Visual Studio Installer (Modify, Individual components)."
    }
}
# A configure that ran without a compiler leaves a cache CMake won't redo.
$cache = 'build/moderngekko/CMakeCache.txt'
if ((Test-Path $cache) -and -not (Select-String -Quiet -Path $cache -Pattern '^CMAKE_CXX_COMPILER:\w+=.+')) {
    Remove-Item -Force $cache
    Remove-Item -Recurse -Force 'build/moderngekko/CMakeFiles' -ErrorAction SilentlyContinue
}

$GameId   = 'RGLE7D'
$DolSha1  = 'a09042346f63a1569fe51b5a6da8b65e2c4f31db'
$DolSha256 = '58649fdf286dd9cfa04dc7f9c8b7e0f8faae0cdf62f03d11167312db815d0592'
$MgDir    = 'lib/ModernGekko'
$MgBuild  = 'build/moderngekko'
$PortBin  = "$MgBuild/moderngekko-port.exe"
# Dolphin puts its programs in <source>\Binary\x64 on Windows, named DolphinTool.exe.
$DiscTool = @("$MgDir/Binary/x64/DolphinTool.exe", "$MgBuild/Binaries/DolphinTool.exe",
              "$MgBuild/Binaries/dolphin-tool.exe") |
    Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $DiscTool) { $DiscTool = "$MgDir/Binary/x64/DolphinTool.exe" }
$GameDir  = "game/$GameId"
# Which paths of the game's code run most, for clang (BUILDING.md "Profile").
$ModuleProfile = "config/ModuleProfiles/$GameId.profdata"
$Modules  = 'modules'

function Invoke-Checked([string]$exe, [string[]]$arguments) {
    & $exe @arguments
    if ($LASTEXITCODE -ne 0) { throw "$exe failed ($LASTEXITCODE)" }
}

# Our changes to the submodules: lib-patches/ModernGekko for ModernGekko,
# lib-patches/dolphin for its Dolphin, lib-patches/DolRecomp for the DolRecomp
# inside that, applied in order (like
# tools/apply-patches.sh). The applied set is recorded in the submodule's git
# folder; when lib-patches changes, the files the old and new sets touch are
# put back to the submodule's committed state and the new set is applied.
function Install-Patches {
    # git's "did not match" and "patch does not apply" on stderr are answers
    # here, not failures: under 'Stop', Windows PowerShell 5 makes any
    # redirected stderr a stopping error. Exit codes are checked instead.
    $ErrorActionPreference = 'Continue'
    $targets = [ordered]@{ 'ModernGekko' = $MgDir; 'dolphin' = "$MgDir/vendor/dolphin";
                           'DolRecomp' = "$MgDir/vendor/dolphin/DolRecomp" }
    foreach ($name in $targets.Keys) {
        $repo = $targets[$name]
        $patches = @(Get-ChildItem "lib-patches/$name/*.patch" -ErrorAction SilentlyContinue | Sort-Object Name)
        $gitDir = (git -C $repo rev-parse --absolute-git-dir).Trim()
        $record = Join-Path $gitDir 'gwgrecomp-patches'
        $recorded = @(Get-ChildItem "$record/*.patch" -ErrorAction SilentlyContinue | Sort-Object Name)

        $same = $recorded.Count -eq $patches.Count
        if ($same) {
            for ($i = 0; $i -lt $patches.Count; $i++) {
                if ($recorded[$i].Name -ne $patches[$i].Name -or
                    (Get-FileHash $recorded[$i].FullName).Hash -ne (Get-FileHash $patches[$i].FullName).Hash) {
                    $same = $false; break
                }
            }
        }
        if ($same) { Write-Host "patches up to date: $name"; continue }

        $files = @($recorded + $patches | ForEach-Object { Get-Content $_.FullName } |
            Where-Object { $_ -like '+++ b/*' } | ForEach-Object { $_.Substring(6) } | Sort-Object -Unique)
        foreach ($f in $files) {
            git -C $repo ls-files --error-unmatch $f 2>$null | Out-Null
            if ($LASTEXITCODE -eq 0) { Invoke-Checked git @('-C', $repo, 'checkout', '--', $f) }
            else { Remove-Item -Force (Join-Path $repo $f) -ErrorAction SilentlyContinue }  # a file a patch adds
        }
        Remove-Item -Recurse -Force $record -ErrorAction SilentlyContinue
        New-Item -ItemType Directory -Force $record | Out-Null
        foreach ($p in $patches) {
            # A clone made with core.autocrlf=true has CRLF sources; the
            # patches are LF, so retry ignoring line-end whitespace.
            git -C $repo apply --check $p.FullName 2>$null
            if ($LASTEXITCODE -eq 0) { Invoke-Checked git @('-C', $repo, 'apply', $p.FullName) }
            else { Invoke-Checked git @('-C', $repo, 'apply', '--ignore-whitespace', $p.FullName) }
            Copy-Item $p.FullName $record
            Write-Host "applied: $name/$($p.Name)"
        }
    }
}

# Our default game settings (the Lambda unlock) and code list (the Hacks
# page), unless the user has their own.
function Install-UserSettings([string]$dir) {
    New-Item -ItemType Directory -Force "$dir/GameSettings", "$dir/Hacks" | Out-Null
    if (-not (Test-Path "$dir/GameSettings/$GameId.ini")) {
        Copy-Item "config/GameSettings/$GameId.ini" "$dir/GameSettings/"
    }
    if (-not (Test-Path "$dir/Hacks/$GameId.txt")) {
        Copy-Item "config/Hacks/$GameId.txt" "$dir/Hacks/"
    }
}

function Test-Game {
    $dol = "$GameDir/sys/main.dol"
    if (-not (Test-Path $dol)) { throw "No game at $GameDir; run: tools\build-windows.ps1 extract -Rom <disc>" }
    $sum = (Get-FileHash -Algorithm SHA1 $dol).Hash.ToLower()
    if ($sum -ne $DolSha1) { throw "main.dol SHA-1 $sum is not Geometry Wars: Galaxies (USA) $GameId ($DolSha1)" }
    Write-Host "main.dol OK ($GameId)"
}

# The module to play with: the one the last recompile built (older builds keep
# their folders), or "none", which translates the code as it runs.
function Find-Module {
    if (-not $UseModule) { return 'none' }
    $active = "$Modules/$GameId/active-module.txt"
    $module = if (Test-Path $active) { Get-Content $active -TotalCount 1 }
    if (-not $module -or -not (Test-Path $module)) { throw 'No module yet; run: tools\build-windows.ps1 recompile' }
    return (Resolve-Path $module).Path
}

# The game module's compiler. Clang builds it in minutes; MSVC's cl.exe takes
# an hour or more on its huge functions (and crashes on some, rebuilt by
# msvc_retry.py). Visual Studio's own clang, else LLVM's.
function Resolve-Toolchain {
    if ($Toolchain -eq 'msvc') { return 'msvc' }
    $dirs = @()
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    if (Test-Path $vswhere) {
        $vsPath = & $vswhere -latest -products * -property installationPath
        if ($vsPath) { $dirs += Join-Path $vsPath 'VC\Tools\Llvm\x64\bin' }
    }
    $dirs += Join-Path $env:ProgramFiles 'LLVM\bin'
    foreach ($dir in $dirs) {
        if (Test-Path (Join-Path $dir 'clang.exe')) {
            if (($env:PATH -split ';') -notcontains $dir) { $env:PATH = "$dir;$env:PATH" }
            Write-Host "Game module compiler: clang ($dir)"
            return 'clang'
        }
    }
    if ($Toolchain -eq 'clang') { throw 'clang was not found: add "C++ Clang Compiler for Windows" in the Visual Studio Installer (Modify, Individual components), or install LLVM.' }
    Write-Warning ('Building the game module with MSVC, which takes an hour or more. For a build of minutes, add "C++ Clang Compiler for Windows" ' +
        'in the Visual Studio Installer (Modify, then Individual components), and run this again.')
    return 'msvc'
}

# The patched libraries and the programs (the game, the launcher, the module
# builder). Quick when nothing changed; recompile, run and package do it first
# too, so a pull never leaves the programs behind.
function Build-Tools {
    Install-Patches
    Invoke-Checked cmake @('-S', $MgDir, '-B', $MgBuild, '-G', 'Ninja', '-DCMAKE_BUILD_TYPE=Release',
        # Debug info in every object (/Z7) and a .pdb beside each program,
        # so crash reports name the functions. Still fully optimised; the
        # game module is built separately and doesn't change.
        '-DCMAKE_C_FLAGS_RELEASE=/O2 /Ob2 /DNDEBUG /Z7', '-DCMAKE_CXX_FLAGS_RELEASE=/O2 /Ob2 /DNDEBUG /Z7',
        '-DBUILD_TESTING=OFF', '-DMODERNGEKKO_ENABLE_DISC_TOOL=ON', '-DMODERNGEKKO_WII_CLASSIC_CONTROLLERS=ON',
        '-DMODERNGEKKO_USER_DIRECTORY_NAME=gwgrecomp',
        '-DMODERNGEKKO_FRONTEND_NAME=Geometry Wars: Galaxies',
        '-DMODERNGEKKO_DEFAULT_WINDOW_TITLE=Geometry Wars: Galaxies',
        "-DMODERNGEKKO_REQUIRED_DISC_ID=$GameId", "-DMODERNGEKKO_REQUIRED_DOL_SHA256=$DolSha256",
        "-DMODERNGEKKO_LEADERBOARD_URL=$LeaderboardUrl",
        "-DMODERNGEKKO_MATCHMAKER_URL=$MatchmakerUrl",
        "-DMODERNGEKKO_APP_VERSION=$((Get-Content VERSION -Raw).Trim())",
        # Printed first in the game's log: which build a log came from.
        "-DMODERNGEKKO_BUILD_COMMIT=$(git rev-parse --short HEAD 2>$null)",
        '-DMODERNGEKKO_RELEASES_REPO=wootbeer/gwgrecomp',
        # Our own program names: gwgrecomp.exe (the launcher) and
        # gwgrecomp-game.exe (the game), not ModernGekko's.
        '-DMODERNGEKKO_LAUNCHER_OUTPUT_NAME=gwgrecomp', '-DMODERNGEKKO_RUNNER_OUTPUT_NAME=gwgrecomp-game',
        '-DMODERNGEKKO_LOG_FILENAME=gwgrecomp.log',
        # Lossless Scaling frame generation (lib/lsfg, with SPIR-V's headers).
        "-DGWG_LSFG_DIR=$((Resolve-Path 'lib/lsfg').Path -replace '\\', '/')",
        "-DGWG_SPIRV_HEADERS=$((Resolve-Path 'external/SPIRV-Headers/include').Path -replace '\\', '/')",
        # The .exe and window icon (tools/make-icon.py makes icons/app.res).
        "-DMODERNGEKKO_APP_ICON_RES=$((Resolve-Path 'icons/app.res').Path -replace '\\', '/')")
    Invoke-Checked cmake @('--build', $MgBuild, '--target', 'moderngekko-port', 'moderngekko-run', 'moderngekko-launcher', 'dolphin-tool')
    # The game's settings, put in the user folder at the first start.
    New-Item -ItemType Directory -Force "$MgBuild/defaults", "$MgBuild/steam" | Out-Null
    # Its pictures in Steam (the launcher's Add to Steam).
    Copy-Item -Force 'icons/steam/*.png' "$MgBuild/steam/"
    Copy-Item -Recurse -Force 'config/GameSettings', 'config/Hacks', 'config/CodeAddresses' "$MgBuild/defaults/"
    # The programs under their old names, from builds before the rename.
    Remove-Item -Force -ErrorAction SilentlyContinue "$MgBuild/moderngekko-run.exe", "$MgBuild/moderngekko-run.pdb", "$MgBuild/ModernGekko.exe"
}

switch ($Step) {
    'submodules' {
        Invoke-Checked git @('-c', 'core.autocrlf=false', 'submodule', 'update', '--init', '--depth', '1', $MgDir, 'external/SPIRV-Headers')
        Invoke-Checked git @('-c', 'core.autocrlf=false', '-C', $MgDir, 'submodule', 'update', '--init', '--depth', '1', 'vendor/dolphin')
        $dolphin = "$MgDir/vendor/dolphin"
        $paths = (git -C $dolphin config -f .gitmodules --get-regexp 'submodule\..*\.path') |
            ForEach-Object { ($_ -split ' ', 2)[1] } |
            Where-Object { $_ -notmatch '^Externals/(Qt|FFmpeg-bin|mGBA/mgba|libadrenotools)$' }
        Invoke-Checked git (@('-c', 'core.autocrlf=false', '-C', $dolphin, 'submodule', 'update', '--init', '--recursive', '--depth', '1', '--jobs', '4') + $paths)
        Install-Patches
    }
    'tools' { Build-Tools }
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
        Build-Tools
        Test-Game
        Invoke-Checked $PortBin @('build', $GameDir, '--module-profile', $ModuleProfile, '--backend', $Backend, '--toolchain', (Resolve-Toolchain), '--output', $Modules)
        # Files cl.exe failed on and how each was built in the end
        # (module-template/msvc_retry.py); /Od blocks run several times slower.
        $active = "$Modules/$GameId/active-module.txt"
        if (Test-Path $active) {
            $retries = Join-Path (Split-Path (Get-Content $active -TotalCount 1)) 'module-build/msvc-retries.txt'
            if (Test-Path $retries) {
                Write-Host 'The compiler failed on some files and they were built again:'
                Get-Content $retries | Where-Object { $_ -match ': built with' } | ForEach-Object { Write-Host "  $_" }
                if (Select-String -Path $retries -Pattern 'built with /O|without /d2OptimizeHugeFunctions' -Quiet) {
                    Write-Warning 'Some game code was built with less optimisation and may run slower. Running recompile again after deleting that module folder may build it fully.'
                }
            } else {
                Write-Host 'Every file of the module was built with full optimisation.'
            }
        }
    }
    'run' {
        Build-Tools
        Test-Game
        Install-UserSettings $UserDir
        $extra = @('--game', $GameDir, '--module', (Find-Module), '--user-dir', $UserDir)
        if ($RunArgs) { $extra += ($RunArgs -split ' ') }
        Invoke-Checked "$MgBuild/gwgrecomp-game.exe" $extra
    }
    'launch' {
        # The launcher keeps its settings in user\ beside it (portable mode).
        Test-Game
        $launcherUser = "$MgBuild/user"
        Install-UserSettings $launcherUser
        if (-not (Test-Path "$launcherUser/default-game.txt")) {
            Set-Content "$launcherUser/default-game.txt" (Resolve-Path $GameDir).Path
        }
        $env:STATICRECOMP_MODULE = Find-Module
        Invoke-Checked "$MgBuild/gwgrecomp.exe" @()
    }
    'package' {
        Build-Tools
        $python = Get-Command py, python -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $python) { throw 'Python 3 was not found.' }
        Invoke-Checked $python.Source @('tools/package.py')
    }
}
