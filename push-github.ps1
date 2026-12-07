# ============================================================
# Virtualoc - Push vers GitHub via GitHub CLI (Windows)
# ------------------------------------------------------------
# Prerequis (une seule fois) :
#   winget install GitHub.cli
#   winget install Git.Git
#   (puis rouvrir PowerShell)
#
# Utilisation :
#   1. Dezippez Virtualoc.zip dans un dossier, par exemple C:\Virtualoc
#   2. Ouvrez PowerShell DANS ce dossier (clic droit > Ouvrir dans le Terminal)
#   3. Si PowerShell bloque le script, lancez d'abord :
#        Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
#   4. Puis :
#        .\push-github.ps1
#
# Le script : verifie gh/git, vous connecte a GitHub si besoin,
# initialise le depot local, cree le depot PUBLIC "Virtualoc"
# sur votre compte et pousse le code. Si le depot existe deja,
# il se contente de pousser la mise a jour.
# ============================================================

$ErrorActionPreference = "Continue"
Set-Location $PSScriptRoot

function Assert-Command {
    param([string]$Name, [string]$Hint)
    if (-not (Get-Command $Name -ErrorAction SilentlyContinue)) {
        Write-Host "`n[X] $Name introuvable. $Hint" -ForegroundColor Red
        exit 1
    }
}

Write-Host "==> Verification des outils..."
Assert-Command "gh"  "Installez GitHub CLI : winget install GitHub.cli (puis rouvrez PowerShell)"
Assert-Command "git" "Installez Git : winget install Git.Git (puis rouvrez PowerShell)"

Write-Host "==> Verification de la connexion GitHub..."
gh auth status 2>$null | Out-Null
if ($LASTEXITCODE -ne 0) {
    Write-Host "    Pas encore connecte. Suivez les questions (GitHub.com, HTTPS, connexion par navigateur) :"
    gh auth login
    if ($LASTEXITCODE -ne 0) {
        Write-Host "`n[X] Connexion GitHub annulee. Relancez le script une fois connecte." -ForegroundColor Red
        exit 1
    }
}
$Login = (gh api user -q .login).Trim()
Write-Host "    Connecte en tant que : $Login"

Write-Host "==> Verification du dossier projet..."
if (-not (Test-Path "project.yml")) {
    Write-Host "`n[X] project.yml introuvable. Lancez ce script depuis le dossier dezippe de Virtualoc (a cote de project.yml)." -ForegroundColor Red
    exit 1
}
if (-not (Test-Path ".github\workflows\build-ipa.yml")) {
    Write-Host "    [!] .github\workflows\build-ipa.yml introuvable : la compilation automatique ne demarrera pas." -ForegroundColor Yellow
}

$RepoName  = "Virtualoc"
$CommitMsg = "Virtualoc : premier envoi (moteur reel branche, CI sans Mac)"

Write-Host "==> Preparation du depot local..."
if (-not (Test-Path ".git")) {
    git init -b main | Out-Null
} else {
    git branch -M main 2>$null | Out-Null
}

git add -A

# Garde-fou securite : ne jamais versionner un VRAI fichier de pairing
# (credentials d'appareil). Attention au motif precis : nos fichiers sources
# PairingStore.swift et PairingFileCheck.swift sont legitimes et doivent passer.
$staged = git diff --cached --name-only
$pairingPattern = '(^|/)rp_pairing_file\.plist$|(^|/)rppairing\.plist$|(^|/)pairingFile\.plist$|\.mobiledevicepairing$'
if ($staged -match $pairingPattern) {
    Write-Host "`n[X] Un fichier de pairing a ete detecte dans le commit. Annulation." -ForegroundColor Red
    Write-Host "    Ces fichiers sont des secrets d'appareil : ils restent sur l'iPad / le PC, jamais sur GitHub." -ForegroundColor Yellow
    git reset | Out-Null
    exit 1
}

git diff --cached --quiet
if ($LASTEXITCODE -eq 0) {
    Write-Host "    Aucun changement a committer."
} else {
    git commit -m $CommitMsg | Out-Null
    Write-Host "    Commit cree : $CommitMsg"
}

Write-Host "==> Depot GitHub '$RepoName'..."
gh repo view "$Login/$RepoName" --json name -q .name 2>$null | Out-Null
if ($LASTEXITCODE -eq 0) {
    Write-Host "    Le depot existe deja : simple mise a jour par push."
    $remote = git remote get-url origin 2>$null
    if (-not $remote) {
        git remote add origin "https://github.com/$Login/$RepoName.git"
    }
    git push -u origin main
    if ($LASTEXITCODE -ne 0) { exit 1 }
} else {
    Write-Host "    Creation du depot public et premier push..."
    gh repo create $RepoName --public --source=. --remote=origin --push
    if ($LASTEXITCODE -ne 0) {
        Write-Host "`n[X] La creation du depot a echoue. Verifiez les messages ci-dessus." -ForegroundColor Red
        exit 1
    }
}

Write-Host ""
Write-Host "============================================================" -ForegroundColor Green
Write-Host "  Push termine !" -ForegroundColor Green
Write-Host "  Depot : https://github.com/$Login/$RepoName" -ForegroundColor Green
Write-Host "  Compilation : ouvrez l'onglet Actions du depot," -ForegroundColor Green
Write-Host "  attendez le job ? Compiler Virtualoc (IPA) ? (vert)," -ForegroundColor Green
Write-Host "  puis telechargez l'artifact Virtualoc-unsigned-ipa." -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
