# Names the functions in a crash report's call stack, from the .pdb the build
# left beside the game's exe (gwgrecomp-game.exe). Run it before rebuilding: a rebuilt exe has
# other offsets. It closes the .pdb when done (an open .pdb stops the next build
# linking: LNK1201).
#   .\tools\resolve-crash.ps1                      (user-host\crash_log.txt)
#   .\tools\resolve-crash.ps1 -Log path\to\crash_log.txt
param(
    [string]$Log = 'user-host\crash_log.txt',
    [string]$Exe = ''
)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path $Log)) { throw "Not found: $Log" }
if (-not $Exe) {
    # The game's exe: gwgrecomp-game.exe, or moderngekko-run.exe from older builds.
    $Exe = @('build\moderngekko\gwgrecomp-game.exe', 'build\moderngekko\moderngekko-run.exe') |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $Exe) { throw 'No game exe in build\moderngekko: build with tools\build-windows.ps1 tools first.' }
}
if (-not (Test-Path $Exe)) { throw "Not found: $Exe" }
$Exe = (Resolve-Path $Exe).Path
$pdb = [IO.Path]::ChangeExtension($Exe, '.pdb')
if (-not (Test-Path $pdb)) { Write-Warning "No $pdb : build with tools\build-windows.ps1 tools first." }

$text = Get-Content $Log
$timeLine = $text | Where-Object { $_ -match '^Time: (.+) UTC$' } | Select-Object -First 1
if ($timeLine -and $timeLine -match '^Time: (.+) UTC$') {
    $crashTime = [DateTime]::SpecifyKind([DateTime]::Parse($Matches[1]), 'Utc')
    if ((Get-Item $Exe).LastWriteTimeUtc -gt $crashTime) {
        Write-Warning 'The exe was rebuilt after this crash: the names below are probably wrong.'
    }
}

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class CrashSymbols {
    [DllImport("dbghelp.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool SymInitializeW(IntPtr process, string searchPath, bool invade);
    [DllImport("dbghelp.dll")]
    static extern uint SymSetOptions(uint options);
    [DllImport("dbghelp.dll")]
    static extern bool SymCleanup(IntPtr process);
    [DllImport("dbghelp.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern ulong SymLoadModuleExW(IntPtr process, IntPtr file, string image, string module,
                                         ulong baseOfDll, uint dllSize, IntPtr data, uint flags);
    [DllImport("dbghelp.dll", SetLastError = true)]
    static extern bool SymFromAddrW(IntPtr process, ulong address, out ulong displacement, IntPtr symbol);
    [DllImport("dbghelp.dll", SetLastError = true)]
    static extern bool SymGetLineFromAddrW64(IntPtr process, ulong address, out uint displacement, IntPtr line);

    static readonly IntPtr Handle = new IntPtr(0x6777);
    const ulong Base = 0x140000000UL;

    public static bool Load(string exe, string searchPath) {
        SymSetOptions(0x2 | 0x10 | 0x200);  // UNDNAME, LOAD_LINES, FAIL_CRITICAL_ERRORS
        if (!SymInitializeW(Handle, searchPath, false)) return false;
        return SymLoadModuleExW(Handle, IntPtr.Zero, exe, null, Base, 0, IntPtr.Zero, 0) != 0;
    }

    // Closes the .pdb: while it is open, the linker can't rewrite it.
    public static void Unload() { SymCleanup(Handle); }

    public static string Name(ulong offset) {
        ulong address = Base + offset;
        IntPtr symbol = Marshal.AllocHGlobal(88 + 2 * 512);
        IntPtr line = Marshal.AllocHGlobal(64);
        try {
            for (int i = 0; i < 88; i += 4) Marshal.WriteInt32(symbol, i, 0);
            Marshal.WriteInt32(symbol, 0, 88);    // SizeOfStruct
            Marshal.WriteInt32(symbol, 80, 511);  // MaxNameLen
            ulong displacement;
            if (!SymFromAddrW(Handle, address, out displacement, symbol)) return "?";
            string result = Marshal.PtrToStringUni(new IntPtr(symbol.ToInt64() + 84)) + "+0x" + displacement.ToString("x");
            for (int i = 0; i < 64; i += 4) Marshal.WriteInt32(line, i, 0);
            Marshal.WriteInt32(line, 0, 40);      // SizeOfStruct
            uint lineDisplacement;
            if (SymGetLineFromAddrW64(Handle, address, out lineDisplacement, line)) {
                string file = Marshal.PtrToStringUni(Marshal.ReadIntPtr(line, 24));
                result += "  (" + System.IO.Path.GetFileName(file) + ":" + Marshal.ReadInt32(line, 16) + ")";
            }
            return result;
        } finally {
            Marshal.FreeHGlobal(symbol);
            Marshal.FreeHGlobal(line);
        }
    }
}
'@

if (-not [CrashSymbols]::Load($Exe, (Split-Path $Exe))) { throw 'dbghelp could not load the exe and its .pdb.' }
try {
foreach ($line in $text) {
    if ($line -match ([regex]::Escape((Split-Path $Exe -Leaf)) + '\+0x([0-9a-fA-F]+)')) {
        $name = [CrashSymbols]::Name([Convert]::ToUInt64($Matches[1], 16))
        Write-Output "$line  ->  $name"
    } elseif ($line -match '^Last output:') {
        break
    } else {
        Write-Output $line
    }
}
} finally {
    [CrashSymbols]::Unload()
}
