#Requires -Version 5.1
<#
.SYNOPSIS
    Publishes a Roblox place file (.rbxl or .rbxlx) with the Open Cloud Place Publishing API.

.DESCRIPTION
    Sends the place file as a binary POST body to:
      https://apis.roblox.com/universes/v1/{universeId}/places/{placeId}/versions?versionType=Published

    The request uses the x-api-key header and Content-Type application/octet-stream.
    On success the API returns JSON such as {"versionNumber":7}; this script prints
    that version number.

    The API key needs the universe-places:write scope and must be created under your
    user account, not a group. Never commit an API key to source control.

.PARAMETER ApiKey
    Open Cloud API key. Optional: defaults to $env:ROBLOX_API_KEY. Setting the
    environment variable keeps the key out of your command history.

.PARAMETER UniverseId
    Universe ID (experience ID) that owns the place.

.PARAMETER PlaceId
    Place ID to update. This is usually the experience's start place.

.PARAMETER FilePath
    Path to the .rbxl or .rbxlx file. Defaults to SmashKarts.rbxlx in the current
    directory, so run the script from the repository root.

.PARAMETER VersionType
    Published (default) saves and publishes the new version.
    Saved saves the version without publishing it.

.EXAMPLE
    PS> $env:ROBLOX_API_KEY = "paste-your-key-here"
    PS> .\tools\publish_opencloud.ps1 `
            -UniverseId 1234567890 -PlaceId 9876543210

.EXAMPLE
    PS> .\tools\publish_opencloud.ps1 `
            -UniverseId 1234567890 -PlaceId 9876543210 `
            -FilePath .\SmashKarts.rbxlx -VersionType Saved

.NOTES
    API key dashboard: https://create.roblox.com/dashboard/credentials?activeTab=ApiKeysTab
    Guide: docs/PUBLISHING.md
#>
[CmdletBinding()]
param(
    [string]$ApiKey = $env:ROBLOX_API_KEY,

    [Parameter(Mandatory = $true)]
    [long]$UniverseId,

    [Parameter(Mandatory = $true)]
    [long]$PlaceId,

    [string]$FilePath = 'SmashKarts.rbxlx',

    [ValidateSet('Published', 'Saved')]
    [string]$VersionType = 'Published'
)

$ErrorActionPreference = 'Stop'

function Stop-WithError {
    param([string]$Message)

    Write-Host ''
    Write-Host "ERROR: $Message" -ForegroundColor Red
    exit 1
}

# Validate the API key before doing any work. Optional parameter + env var keeps it out of history.
if ([string]::IsNullOrWhiteSpace($ApiKey)) {
    Stop-WithError ("No API key. Set the environment variable first (current terminal only):`n" +
        "  `$env:ROBLOX_API_KEY = 'paste-your-key-here'`n" +
        "or pass -ApiKey. See docs/PUBLISHING.md section 5.2.")
}

# Validate IDs before doing any work.
if ($UniverseId -le 0) {
    Stop-WithError "UniverseId must be a positive number (got '$UniverseId')."
}
if ($PlaceId -le 0) {
    Stop-WithError "PlaceId must be a positive number (got '$PlaceId')."
}

# Resolve the file and check the extension. Only places can be published.
try {
    $resolvedPath = (Resolve-Path -LiteralPath $FilePath -ErrorAction Stop).ProviderPath
}
catch {
    Stop-WithError "Place file not found: '$FilePath'. Run this script from the repository root or pass -FilePath with a full path."
}

$extension = [System.IO.Path]::GetExtension($resolvedPath).ToLowerInvariant()
if ($extension -ne '.rbxl' -and $extension -ne '.rbxlx') {
    Stop-WithError "Unsupported file type '$extension'. The API accepts Roblox place files only: .rbxl (binary) or .rbxlx (XML). A .rbxm file is a model, not a place."
}

$file = Get-Item -LiteralPath $resolvedPath
if ($file.Length -eq 0) {
    Stop-WithError "Place file is empty: $resolvedPath"
}
if ($file.Length -gt 10485760) {   # 10 MiB
    Write-Warning (("This file is {0:N2} MB. The Beta place-versions endpoint documents a 10 MiB " +
        "(10,485,760-byte) limit (Studio allows 100 MB). This size warning is not a documented 413 " +
        "response; if the upload fails, publish from Studio.") -f ($file.Length / 1MB))
}

# Windows PowerShell 5.1 may default to older TLS; Roblox requires TLS 1.2+.
if ($PSVersionTable.PSVersion.Major -lt 6) {
    try {
        [Net.ServicePointManager]::SecurityProtocol =
            [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    }
    catch {
        # Ignore; the request will surface a clear TLS error if this fails.
    }
}

$uri = "https://apis.roblox.com/universes/v1/$UniverseId/places/$PlaceId/versions?versionType=$VersionType"
$headers = @{ 'x-api-key' = $ApiKey }
$body = [System.IO.File]::ReadAllBytes($resolvedPath)

Write-Host "Publishing place file..."
Write-Host "  File:     $resolvedPath ($([math]::Round($file.Length / 1MB, 2)) MB)"
Write-Host "  Universe: $UniverseId"
Write-Host "  Place:    $PlaceId"
Write-Host "  Mode:     $VersionType"
Write-Host "  Endpoint: $uri"

try {
    $response = Invoke-WebRequest `
        -Uri $uri `
        -Method Post `
        -Headers $headers `
        -ContentType 'application/octet-stream' `
        -Body $body `
        -TimeoutSec 300 `
        -UseBasicParsing `
        -ErrorAction Stop
}
catch {
    $statusCode = $null
    $responseBody = $null

    if ($_.Exception.Response) {
        try {
            $statusCode = [int]$_.Exception.Response.StatusCode
        }
        catch {
            # Status code could not be read; fall through to the generic message.
        }

        try {
            if ($_.ErrorDetails -and $_.ErrorDetails.Message) {
                $responseBody = $_.ErrorDetails.Message
            }
            elseif ($_.Exception.Response.GetResponseStream) {
                $stream = $_.Exception.Response.GetResponseStream()
                if ($stream) {
                    $reader = New-Object System.IO.StreamReader($stream)
                    $responseBody = $reader.ReadToEnd()
                    $reader.Dispose()
                    $stream.Dispose()
                }
            }
        }
        catch {
            # Keep the original exception message if the body cannot be read.
        }
    }

    $hint = switch ($statusCode) {
        400 { 'Bad request: the body is not a valid .rbxl/.rbxlx place, or the request was malformed.' }
        401 { 'Unauthorized: the API key is missing, invalid, disabled, expired, or does not have the universe-places:write scope for this experience. Keys must be created under your user account, not a group.' }
        403 { 'Forbidden: this account/key may not publish this place (ownership, group role, moderation, or an IP allowlist on the key).' }
        404 { 'Not found: UniverseId or PlaceId is wrong, or the experience does not exist yet. Publish once in Studio first.' }
        409 { 'Conflict: the place is not part of that universe, or Roblox rejected the publish (for example, a public publish limit). Verify both IDs; otherwise publish from Studio.' }
        413 { 'Payload too large: this Beta endpoint documents a 10 MiB (10,485,760-byte) limit, though 413 is not one of its documented responses. Publish from Studio (100 MB limit) or use the Assets API.' }
        429 { 'Rate limited: wait a minute and retry.' }
        default { "Request failed$(if ($statusCode) { " with HTTP $statusCode" })." }
    }

    $details = $_.Exception.Message
    if ($responseBody) {
        $details = "$details`n$responseBody"
    }

    Write-Host ''
    Write-Host "ERROR: $hint" -ForegroundColor Red
    Write-Host $details -ForegroundColor DarkGray
    exit 1
}

# The endpoint returns text/plain containing {"versionNumber":N}.
$content = $response.Content
if ($content -is [byte[]]) {
    $content = [System.Text.Encoding]::UTF8.GetString($content)
}

$versionNumber = $null
try {
    $parsed = $content | ConvertFrom-Json
    if ($parsed.PSObject.Properties.Name -contains 'versionNumber') {
        $versionNumber = $parsed.versionNumber
    }
}
catch {
    # Fall through to the raw-number check below.
}

if ($null -eq $versionNumber) {
    $raw = "$content".Trim()
    if ($raw -match '^\d+$') {
        $versionNumber = $raw
    }
}

if ($null -eq $versionNumber) {
    Stop-WithError "Roblox returned HTTP $($response.StatusCode), but the response did not contain a versionNumber. Response: $content"
}

Write-Host ''
if ($VersionType -eq 'Saved') {
    Write-Host "Success: place $PlaceId was saved (not published) as version $versionNumber." -ForegroundColor Green
}
else {
    Write-Host "Success: place $PlaceId was published as version $versionNumber." -ForegroundColor Green
}
Write-Host "Game page (start place): https://www.roblox.com/games/$PlaceId"
Write-Host 'Reminder: Open Cloud only uploads a place version. Releasing, audience, and content ratings are done in Studio.'
exit 0
