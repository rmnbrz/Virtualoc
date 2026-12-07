#!/usr/bin/env bash
# ============================================================
# Virtualoc — Publier une release GitHub (macOS / Linux)
# ------------------------------------------------------------
# Crée un tag (v1.0.0 par défaut) et le pousse vers GitHub.
# Le workflow .github/workflows/release.yml se déclenche alors :
# il compile l'IPA et crée la release avec l'IPA en pièce jointe.
#
# Prérequis :
#   1. Avoir poussé le code à jour AVANT (./push-github.sh)
#   2. Mettre à jour RELEASE_NOTES.md avant de taguer.
#
# Utilisation :
#   ./create-release.sh            # tag v1.0.0
#   ./create-release.sh v1.1.0     # tag personnalisé
# ============================================================

set -uo pipefail
cd "$(dirname "$0")"

TAG="${1:-v1.0.0}"

command -v git >/dev/null 2>&1 || { echo "[X] Git introuvable."; exit 1; }
[ -f project.yml ] || { echo "[X] project.yml introuvable. Lancez ce script depuis le dossier Virtualoc."; exit 1; }
[ -f .github/workflows/release.yml ] || { echo "[X] Workflow release.yml introuvable : dézippez la dernière archive Virtualoc-vX.Y.zip."; exit 1; }
[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "[X] Tag invalide : '$TAG' (format attendu : v1.0.0)"; exit 1; }

echo "==> Vérification de la synchronisation avec GitHub..."
git fetch origin >/dev/null 2>&1 || { echo "[X] Dépôt distant injoignable. Poussez d'abord le code avec ./push-github.sh"; exit 1; }
HEAD_SHA=$(git rev-parse HEAD)
REMOTE_SHA=$(git rev-parse origin/main 2>/dev/null) || { echo "[X] origin/main introuvable. Poussez d'abord le code avec ./push-github.sh"; exit 1; }
[ "$HEAD_SHA" = "$REMOTE_SHA" ] || { echo "[X] Le code local n'est pas celui de GitHub. Poussez d'abord avec ./push-github.sh, puis relancez."; exit 1; }

git tag --list "$TAG" | grep -qx "$TAG" && { echo "[X] Le tag '$TAG' existe déjà en local. Choisissez un autre numéro : ./create-release.sh v1.0.1"; exit 1; }
git ls-remote --tags origin "refs/tags/$TAG" | grep -q . && { echo "[X] Le tag '$TAG' existe déjà sur GitHub. Choisissez un autre numéro : ./create-release.sh v1.0.1"; exit 1; }

echo "==> Création et envoi du tag $TAG (commit $HEAD_SHA)..."
git tag "$TAG" || { echo "[X] La création du tag a échoué."; exit 1; }
git push origin "$TAG" || { echo "[X] Le push du tag a échoué. Réessayez avec : git push origin $TAG"; exit 1; }

LOGIN=$(command -v gh >/dev/null 2>&1 && gh api user -q .login 2>/dev/null || echo "<votre-compte>")
echo ""
echo "============================================================"
echo "  Tag $TAG envoyé ! La release se construit maintenant."
echo "  Suivi du build : https://github.com/$LOGIN/Virtualoc/actions"
echo "  Quand le job « Release Virtualoc (IPA) » est vert, l'IPA sera ici :"
echo "  https://github.com/$LOGIN/Virtualoc/releases/tag/$TAG"
echo "============================================================"
