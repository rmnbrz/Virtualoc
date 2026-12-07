# ============================================================
# Virtualoc - Publier une release GitHub (Windows)
# ------------------------------------------------------------
# Cree un tag (v1.0.0 par defaut) et le pousse vers GitHub.
# Le workflow .github/workflows/release.yml se declenche alors :
# il compile l'IPA et cree la release avec l'IPA en piece jointe.
#
# Prerequis :
#   1. Avoir pousse le code a jour AVANT (.\push-github.ps1)
#      -> le tag doit pointer sur un commit contenant release.yml
#   2. Mettre a jour RELEASE_NOTES.md avant de taguer (notes affichees
#      sur la page de la release).
#
# Utilisation :
#   .\create-release.ps1                 # tag v1.0.0
#   .\create-release.ps1 -Tag v1.1.0     # tag personnalise
# ============================================================

param([string]$Tag = "v1.0.0")

$ErrorActionPreference = "Continue"
Set-Location $PSScriptRoot

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host "`n[X] Git introuvable. Installez Git : winget install Git.Git (puis rouvrez PowerShell)" -ForegroundColor Red
    exit 1
}
if (-not (Test-Path "project.yml")) {
    Write-Host "`n[X] project.yml introuvable. Lancez ce script depuis le dossier Virtualoc dezippe." -ForegroundColor Red
    exit 1
}
if (-not (Test-Path ".github\workflows\release.yml")) {
    Write-Host "`n[X] .github\workflows\release.yml introuvable : cette copie du projet ne sait pas publier de release." -ForegroundColor Red
    Write-Host "    Dezippez la derniere archive Virtualoc-vX.Y.zip puis relancez." -ForegroundColor Yellow
    exit 1
}
if ($Tag -notmatch '^v\d+\.\d+\.\d+$') {
    Write-Host "`n[X] Tag invalide : '$Tag'. Format attendu : vMAJOR.MINOR.PATCH (ex. v1.0.0)" -ForegroundColor Red
    exit 1
}

Write-Host "==> Verification de la synchronisation avec GitHub..."
git fetch origin 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host "`n[X] Impossible de contacter le depot distant (origin). Verifiez votre connexion, ou poussez d'abord le code avec .\push-github.ps1" -ForegroundColor Red
    exit 1
}
$head = (git rev-parse HEAD).Trim()
$remoteHead = (git rev-parse origin/main 2>$null)
if (-not $remoteHead) {
    Write-Host "`n[X] Branche distante origin/main introuvable. Poussez d'abord le code avec .\push-github.ps1" -ForegroundColor Red
    exit 1
}
$remoteHead = $remoteHead.Trim()
if ($head -ne $remoteHead) {
    Write-Host "`n[X] Le code local n'est PAS celui de GitHub (commit local $head != distant $remoteHead)." -ForegroundColor Red
    Write-Host "    Poussez d'abord la derniere version : .\push-github.ps1" -ForegroundColor Yellow
    Write-Host "    Puis relancez .\create-release.ps1" -ForegroundColor Yellow
    exit 1
}

$existing = git tag --list $Tag
if ($existing) {
    Write-Host "`n[X] Le tag '$Tag' existe deja en local. Choisissez un autre numero : .\create-release.ps1 -Tag v1.0.1" -ForegroundColor Red
    exit 1
}
$remoteTag = git ls-remote --tags origin "refs/tags/$Tag" 2>$null
if ($remoteTag) {
    Write-Host "`n[X] Le tag '$Tag' existe deja sur GitHub. Choisissez un autre numero : .\create-release.ps1 -Tag v1.0.1" -ForegroundColor Red
    exit 1
}

Write-Host "==> Creation et envoi du tag $Tag (commit $head)..."
git tag $Tag
if ($LASTEXITCODE -ne 0) { Write-Host "`n[X] La creation du tag a echoue." -ForegroundColor Red; exit 1 }
git push origin $Tag
if ($LASTEXITCODE -ne 0) {
    Write-Host "`n[X] Le push du tag a echoue. Le tag local existe : reessayez avec 'git push origin $Tag' une fois le probleme resolu." -ForegroundColor Red
    exit 1
}

$Login = ""
if (Get-Command gh -ErrorAction SilentlyContinue) {
    $Login = (gh api user -q .login 2>$null)
    if ($Login) { $Login = $Login.Trim() }
}
if (-not $Login) { $Login = "<votre-compte>" }

Write-Host ""
Write-Host "============================================================" -ForegroundColor Green
Write-Host "  Tag $Tag envoye ! La release se construit maintenant." -ForegroundColor Green
Write-Host "  Suivi du build : https://github.com/$Login/Virtualoc/actions" -ForegroundColor Green
Write-Host "  Quand le job 'Release Virtualoc (IPA)' est vert, l'IPA sera ici :" -ForegroundColor Green
Write-Host "  https://github.com/$Login/Virtualoc/releases/tag/$Tag" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
