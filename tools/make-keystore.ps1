# Sets up signing for the Android release: makes the key, writes
# android\keystore.properties and gives GitHub the secrets its release build needs.
#
#   .\tools\make-keystore.ps1
#   .\tools\make-keystore.ps1 -Key C:\keys\my-other-key.jks -Alias other    (a key you have)
#
# The key and its password stay on this PC and in GitHub's secrets. Keep a copy
# of both: updates have to be signed with the same key.
param(
    [string]$Key = 'C:\keys\gwg-release-key.jks',
    [string]$Alias = 'gwg',
    [string]$Repo = 'wootbeer/gwgrecomp'
)
# Not 'Stop': Windows PowerShell 5 stops at anything a program writes to stderr.
$ErrorActionPreference = 'Continue'
$Root = Split-Path -Parent $PSScriptRoot

$places = @("$env:JAVA_HOME\bin\keytool.exe",
            "$env:ProgramFiles\Android\Android Studio\jbr\bin\keytool.exe",
            "$env:LOCALAPPDATA\Programs\Android Studio\jbr\bin\keytool.exe")
$found = Get-Command keytool.exe -ErrorAction SilentlyContinue
if ($found) { $places = @($found.Source) + $places }
$keytool = $places | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $keytool) { throw 'keytool was not found: it comes with Android Studio or any Java JDK.' }

if (Test-Path $Key) {
    Write-Host "Using the key at $Key"
    $secure = Read-Host 'Its password' -AsSecureString
    $password = [Net.NetworkCredential]::new('', $secure).Password
} else {
    $bytes = New-Object byte[] 24
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    $password = ([BitConverter]::ToString($bytes) -replace '-').ToLower()
    New-Item -ItemType Directory -Force (Split-Path -Parent $Key) | Out-Null
}

$env:GWG_KEYSTORE_PASSWORD = $password
if (-not (Test-Path $Key)) {
    # The name in the key can be read from every APK, so it's just "wootbeer".
    & $keytool -genkeypair -keystore $Key -storetype PKCS12 -alias $Alias -keyalg RSA -keysize 4096 `
        -validity 20000 -dname 'CN=wootbeer' -storepass:env GWG_KEYSTORE_PASSWORD
    if ($LASTEXITCODE -ne 0) { throw 'Making the key failed.' }
    Write-Host "Made $Key" -ForegroundColor Green
}
$list = & $keytool -list -v -keystore $Key -alias $Alias -storepass:env GWG_KEYSTORE_PASSWORD | Out-String
$code = $LASTEXITCODE
Remove-Item Env:GWG_KEYSTORE_PASSWORD
if ($code -ne 0) { throw "The key didn't open: wrong password, or no '$Alias' in it. $list" }
$owner = ([regex]'CN=[^\r\n]*').Match($list).Value
Write-Host "The name anyone can read in the APK: $owner" -ForegroundColor Yellow

$path = $Key -replace '\\', '/'
$escaped = $password -replace '\\', '\\'
[IO.File]::WriteAllText("$Root\android\keystore.properties",
    "storeFile=$path`nstorePassword=$escaped`nkeyAlias=$Alias`n")
Write-Host 'Wrote android\keystore.properties (git ignores it)'

$secrets = [ordered]@{
    ANDROID_KEYSTORE          = [Convert]::ToBase64String([IO.File]::ReadAllBytes($Key))
    ANDROID_KEYSTORE_PASSWORD = $password
    ANDROID_KEY_ALIAS         = $Alias
}
$gh = Get-Command gh -ErrorAction SilentlyContinue
if ($gh) { & gh auth status 2>&1 | Out-Null; if ($LASTEXITCODE -ne 0) { $gh = $null } }
if (-not $gh) {
    Write-Host "`nNow the secrets. In the browser: New repository secret, once for each."
    Start-Process "https://github.com/$Repo/settings/secrets/actions"
}
foreach ($name in $secrets.Keys) {
    if ($gh) {
        & gh secret set $name --repo $Repo --body $secrets[$name]
        if ($LASTEXITCODE -ne 0) { throw "Setting $name failed." }
    } else {
        Set-Clipboard $secrets[$name]
        Read-Host "Name: $name   (its value is on the clipboard: paste it, save, then press Enter here)" | Out-Null
    }
}
if (-not $gh) { Set-Clipboard ' ' }
Write-Host "`nDone. Back up $Key and the password in android\keystore.properties." -ForegroundColor Green
