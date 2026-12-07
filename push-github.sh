#!/usr/bin/env bash
# ============================================================
# Virtualoc — Push vers GitHub via GitHub CLI (macOS / Linux)
# ------------------------------------------------------------
# Prérequis : GitHub CLI (gh) et Git installés.
#   macOS : brew install gh git
#   Linux : voir https://cli.github.com/
#
# Utilisation : depuis le dossier dézippé de Virtualoc :
#   chmod +x push-github.sh && ./push-github.sh
#
# Le script vérifie gh/git, connecte GitHub si besoin,
# initialise le dépôt local, crée le dépôt PUBLIC "Virtualoc"
# et pousse. Si le dépôt existe déjà, simple mise à jour.
# ============================================================

set -uo pipefail
cd "$(dirname "$0")"

command -v gh  >/dev/null 2>&1 || { echo "[X] GitHub CLI (gh) introuvable. Installez-le : https://cli.github.com/"; exit 1; }
command -v git >/dev/null 2>&1 || { echo "[X] Git introuvable."; exit 1; }

echo "==> Vérification de la connexion GitHub..."
gh auth status >/dev/null 2>&1 || gh auth login
LOGIN=$(gh api user -q .login)
echo "    Connecté en tant que : $LOGIN"

[ -f project.yml ] || { echo "[X] project.yml introuvable. Lancez ce script depuis le dossier dézippé de Virtualoc."; exit 1; }
[ -f .github/workflows/build-ipa.yml ] || echo "    [!] Workflow CI introuvable : la compilation automatique ne démarrera pas."

REPO="Virtualoc"
MSG="Virtualoc : mise à jour du projet"

echo "==> Préparation du dépôt local..."
[ -d .git ] || git init -b main >/dev/null
git branch -M main 2>/dev/null || true
git add -A

# Garde-fou : ne jamais versionner un VRAI fichier de pairing (secret d'appareil).
# Motif précis : PairingStore.swift et PairingFileCheck.swift sont des sources légitimes.
if git diff --cached --name-only | grep -E "(^|/)(rp_pairing_file|rppairing|pairingFile)\.plist$|\.mobiledevicepairing$" >/dev/null; then
    echo "[X] Un fichier de pairing est dans le commit. Annulation."
    git reset >/dev/null
    exit 1
fi

if git diff --cached --quiet; then
    echo "    Aucun changement à committer."
else
    git commit -m "$MSG" >/dev/null
    echo "    Commit créé : $MSG"
fi

echo "==> Dépôt GitHub '$REPO'..."
if gh repo view "$LOGIN/$REPO" >/dev/null 2>&1; then
    echo "    Le dépôt existe déjà : simple mise à jour par push."
    git remote get-url origin >/dev/null 2>&1 || git remote add origin "https://github.com/$LOGIN/$REPO.git"
    # Réalignement d'historique avant le push (dossier redézippe, .git recréé :
    # historique local sans lien avec GitHub -> push refusé). reset --soft
    # rebranche HEAD sur origin/main SANS toucher aux fichiers sur le disque.
    git fetch origin >/dev/null 2>&1
    if git rev-parse --verify origin/main >/dev/null 2>&1; then
        if ! git merge-base --is-ancestor origin/main HEAD 2>/dev/null; then
            echo "    Historique local différent de GitHub : réalignement (vos fichiers sont conservés)..."
            git reset --soft origin/main >/dev/null
            if ! git diff --cached --quiet; then
                git commit -m "$MSG" >/dev/null
                echo "    Commit recréé sur la base GitHub : $MSG"
            fi
        fi
    fi
    git push -u origin main
else
    echo "    Création du dépôt public et premier push..."
    gh repo create "$REPO" --public --source=. --remote=origin --push
fi

echo ""
echo "============================================================"
echo "  Push terminé !"
echo "  Dépôt : https://github.com/$LOGIN/$REPO"
echo "  Compilation : onglet Actions → job « Compiler Virtualoc (IPA) »"
echo "  → artifact Virtualoc-unsigned-ipa à télécharger."
echo "============================================================"
