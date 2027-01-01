# Inno Setup pads the installer's version details with spaces, so its product
# name never equals fathom.exe's and SignPath refuses to sign it. This blanks the
# padding in place, before the installer is signed.
# Usage: trim-version-info.ps1 <installer>
param([string]$Path)
$ErrorActionPreference = 'Stop'

$full = (Resolve-Path $Path).Path
$bytes = [IO.File]::ReadAllBytes($full)
$name = [Text.Encoding]::Latin1.GetString([Text.Encoding]::Unicode.GetBytes('VS_VERSION_INFO'))
$at = [Text.Encoding]::Latin1.GetString($bytes).LastIndexOf($name, [StringComparison]::Ordinal)
if ($at -lt 6) { throw "$Path has no version details" }

# The block starts with its own length, three 16-bit numbers before its name.
$start = $at - 6
$end = $start + [BitConverter]::ToUInt16($bytes, $start)
$blank = $false
for ($i = $end - 2; $i -ge $at; $i -= 2) {
  $char = [BitConverter]::ToUInt16($bytes, $i)
  if ($char -eq 32 -and $blank) { $bytes[$i] = 0 } else { $blank = $char -eq 0 }
}
[IO.File]::WriteAllBytes($full, $bytes)

$info = [Diagnostics.FileVersionInfo]::GetVersionInfo($full)
Write-Host "'$($info.ProductName)' '$($info.ProductVersion)' '$($info.FileVersion)'"
if ($info.ProductName -cne 'fathom' -or $info.ProductVersion -cne $env:FILE_VERSION) {
  throw "the installer's name or version doesn't match fathom.exe"
}
