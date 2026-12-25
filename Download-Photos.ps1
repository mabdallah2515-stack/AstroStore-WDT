$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$photos = Get-Content 'docs/PHOTO-SOURCES.json' -Raw -Encoding UTF8 | ConvertFrom-Json
$dir = Join-Path $PSScriptRoot 'online_store/wwwroot/images/astro'
New-Item -ItemType Directory -Force $dir | Out-Null
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Drawing
function Test-Jpeg([string]$path) {
  if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $false }
  $img = $null
  try {
    $img = [System.Drawing.Image]::FromFile($path)
    return ($img.RawFormat.Guid -eq [System.Drawing.Imaging.ImageFormat]::Jpeg.Guid -and $img.Width -gt 0 -and $img.Height -gt 0)
  } catch { return $false } finally { if ($null -ne $img) { $img.Dispose() } }
}
$failed = @()
$ready = 0
foreach ($photo in $photos) {
  $out = Join-Path $dir $photo.filename
  if (Test-Jpeg $out) { $ready++; continue }
  $part = "$out.part"
  $fileName = [Uri]::UnescapeDataString(([Uri]$photo.url).Segments[-1])
  $fallback = 'https://commons.wikimedia.org/wiki/Special:FilePath/' + [Uri]::EscapeDataString($fileName)
  $success = $false
  foreach ($url in @($photo.url, $fallback)) {
    try {
      Write-Host "Downloading $($photo.name)..."
      Invoke-WebRequest -Uri $url -UserAgent 'AstroGearCoursework/1.1 (educational product-photo cache)' -OutFile $part -UseBasicParsing -TimeoutSec 20
      if (-not (Test-Jpeg $part)) { throw 'Downloaded file is not a readable JPEG' }
      Move-Item -LiteralPath $part -Destination $out -Force
      $success = $true
      $ready++
      Start-Sleep -Milliseconds 750
      break
    } catch {
      Remove-Item -LiteralPath $part -ErrorAction SilentlyContinue
      Write-Warning "$($photo.name): $($_.Exception.Message)"
    }
  }
  if (-not $success) { $failed += $photo.name }
}
Write-Host "Real photographs available locally: $ready / $($photos.Count)"
if ($failed.Count -gt 0) {
  Write-Warning 'Some photos could not be downloaded. The store will try their original URLs in the browser. Re-run Download-Photos.cmd later.'
  $failed | ForEach-Object { Write-Warning $_ }
  exit 1
}
Write-Host 'All product photographs are cached locally.' -ForegroundColor Green
exit 0
