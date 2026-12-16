# Puts gwgrecomp's two Cloudflare Workers on your account (free plan):
#   gwg-match        join codes and public games (tools/matchmaker)
#   gwg-leaderboard  online leaderboards, with its D1 database (leaderboard)
# Safe to run again: it redeploys, and makes the database only the first time.
#
#   .\tools\deploy-cloudflare.ps1
#
# Needs Node.js 20 or newer. The first time, wrangler opens the browser to
# sign in to Cloudflare (the same account as your other Workers is fine).
# Not 'Stop': Windows PowerShell 5 turns anything a program writes to stderr
# (wrangler's "Not logged in", npm's warnings) into a stopping error. Each
# step's exit code is checked instead (Check), and real failures throw.
$ErrorActionPreference = 'Continue'
$Root = Split-Path -Parent $PSScriptRoot
Set-Location $Root

function Step([string]$text) { Write-Host "`n== $text" -ForegroundColor Cyan }
function Check([string]$what) { if ($LASTEXITCODE -ne 0) { throw "$what failed (exit $LASTEXITCODE)" } }

if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    throw 'Node.js is not installed: get the LTS version from https://nodejs.org, then run this again.'
}

Step 'Wrangler (Cloudflare''s tool)'
Push-Location leaderboard
npm install --no-fund --no-audit; Check 'npm install'
$Wrangler = Join-Path (Get-Location) 'node_modules\.bin\wrangler.cmd'
& $Wrangler whoami 2>&1 | Out-Null
if ($LASTEXITCODE -ne 0) {
    # Not signed in, or the sign-in expired: the browser opens for it.
    & $Wrangler login; Check 'wrangler login'
}
& $Wrangler whoami; Check 'wrangler whoami'
Pop-Location

Step 'Join codes and public games (gwg-match)'
Push-Location tools\matchmaker
& $Wrangler deploy; Check 'deploying gwg-match'
Pop-Location

Step 'Leaderboards (gwg-leaderboard)'
Push-Location leaderboard
$toml = Get-Content wrangler.toml -Raw
if ($toml -match 'database_id = "00000000-0000-0000-0000-000000000000"') {
    # The database: the one already there (an earlier run), or a new one.
    $list = & $Wrangler d1 list --json 2>&1 | Where-Object { $_ -is [string] } | Out-String
    $id = $null
    try { $id = ($list | ConvertFrom-Json | Where-Object { $_.name -eq 'gwg-leaderboard' } | Select-Object -First 1).uuid } catch {}
    if (-not $id) {
        $made = & $Wrangler d1 create gwg-leaderboard | Out-String
        Write-Host $made
        Check 'making the database'
        if ($made -match '([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})') { $id = $Matches[1] }
    }
    if (-not $id) { throw 'Could not find the new database''s id: put it in leaderboard\wrangler.toml (database_id) and run this again.' }
    $toml = $toml -replace '00000000-0000-0000-0000-000000000000', $id
    [IO.File]::WriteAllText((Join-Path (Get-Location) 'wrangler.toml'), $toml)
    Write-Host "database_id $id written to leaderboard\wrangler.toml"
}
& $Wrangler d1 execute gwg-leaderboard --remote --file=schema.sql --yes; Check 'setting up the database'
& $Wrangler deploy; Check 'deploying gwg-leaderboard'
Pop-Location

Step 'Checking them'
$sub = $null
foreach ($name in 'gwg-match', 'gwg-leaderboard') {
    $url = "https://$name.wootbeer.workers.dev/"
    try {
        $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 20 $url
        Write-Host "$url  $($r.StatusCode) OK" -ForegroundColor Green
    } catch {
        Write-Host "$url  not answering yet ($($_.Exception.Message)). A new Worker can take a minute; if your workers.dev subdomain isn't 'wootbeer', the builds need the address wrangler printed above." -ForegroundColor Yellow
    }
}
Write-Host "`nDone. Commit leaderboard\wrangler.toml if it changed (the database id isn't a secret)."
