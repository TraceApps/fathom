# Checks a file SignPath signed, then puts it in place of the unsigned one.
# Usage: check-signature.ps1 <signed file> <unsigned file to replace>
param([string]$Signed, [string]$Target)
$ErrorActionPreference = 'Stop'

$sig = Get-AuthenticodeSignature $Signed
$who = $sig.SignerCertificate.Subject
Write-Host "$Signed : $($sig.Status), signed by $who"
if (-not $who) { throw "$Signed isn't signed" }
if ($sig.Status -eq 'HashMismatch') { throw "$Signed changed after it was signed" }
if ($env:SIGN_POLICY -eq 'release-signing') {
  if ($sig.Status -ne 'Valid') { throw "$Signed has a signature Windows doesn't trust: $($sig.StatusMessage)" }
  if ($who -notmatch 'SignPath Foundation') { throw "$Signed is signed by someone else: $who" }
  if (-not $sig.TimeStamperCertificate) { throw "$Signed has no timestamp, so it would stop being trusted when the certificate expires" }
}
Copy-Item $Signed $Target -Force
