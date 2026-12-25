#!/bin/bash
# diagnostico.sh - mostra onde o espaco esta. SO LEITURA: nao apaga nada.
# Uso: sudo bash diagnostico.sh | tee ~/Desktop/diagnostico.txt
set -uo pipefail
H="$HOME"
if [ -n "${SUDO_USER:-}" ] && [ -d "/Users/$SUDO_USER" ]; then H="/Users/$SUDO_USER"; fi

fmt() { awk -F'\t' '{ if ($1>=1048576) printf "  %6.1f GB  %s\n",$1/1048576,$2; else printf "  %6d MB  %s\n",$1/1024,$2 }'; }
# top <titulo> <pasta> <profundidade> <linhas>  (so itens >= 200MB)
top() {
    [ -d "$2" ] || return 0
    echo ""; echo "== $1"
    du -xk -d "$3" "$2" 2>/dev/null | awk -F'\t' '$1>=204800' | sort -rn | head -n "$4" | fmt
}

echo "== Disco"; df -h /System/Volumes/Data 2>/dev/null || df -h /
if ! ls "$H/Library/Safari" >/dev/null 2>&1; then
    echo "AVISO: parece faltar Acesso Total ao Disco para o terminal; numeros podem sair incompletos."
fi
top "Sua pasta pessoal (inclui ocultas)" "$H" 1 20
top "Documents"                "$H/Documents" 3 25
top "Projects"                 "$H/Projects" 3 25
top "Downloads"                "$H/Downloads" 2 10
top "Library: visao geral"     "$H/Library" 1 15
top "Application Support"      "$H/Library/Application Support" 2 20
top "Containers"               "$H/Library/Containers" 1 10
top "Group Containers"         "$H/Library/Group Containers" 1 10
top "Developer"                "$H/Library/Developer" 2 10
top "/Library do sistema"      "/Library" 2 15
top "/private/var"             "/private/var" 2 10
top "Assets do macOS"          "/System/Volumes/Data/System/Library/AssetsV2" 1 10

echo ""; echo "== node_modules e caches de build (>= 200MB)"
for r in "$H/Projects" "$H/Documents" "$H/Desktop" "$H/Developer" "$H/dev" "$H/code"; do
    [ -d "$r" ] || continue
    find "$r" -maxdepth 8 -type d \( -name node_modules -o -name .next -o -name .turbo \) -prune -exec du -sk {} + 2>/dev/null
done | awk -F'\t' '$1>=204800' | sort -rn | head -n 30 | fmt

echo ""; echo "== Arquivos soltos acima de 1GB"
find "$H" -xdev -type f -size +1048576k -exec du -k {} + 2>/dev/null | sort -rn | head -n 25 | fmt

echo ""; echo "== Snapshots locais"
tmutil listlocalsnapshots / 2>/dev/null
exit 0
