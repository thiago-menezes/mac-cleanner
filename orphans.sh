#!/bin/bash

# =============================================================================
# orphans.sh - Detector de residuos de apps desinstalados (macOS)
#
# Varre os diretorios onde apps deixam rastro, cruza com os apps realmente
# instalados (bundle ID + nome) e lista o que sobrou.
#
# NADA e apagado com rm: tudo vai para ~/.Trash/mac-cleanner-<data>/,
# entao da pra recuperar se algo for removido por engano.
#
# Uso:
#   ./orphans.sh                # so lista (dry-run, padrao)
#   ./orphans.sh --interactive  # pergunta item a item
#   ./orphans.sh --all          # move tudo pra Lixeira (pergunta 1x)
#   ./orphans.sh --min-size 10  # so mostra itens >= 10 MB (padrao: 1)
# =============================================================================

set -uo pipefail

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; BLUE='\033[0;34m'; NC='\033[0m'
log()  { echo -e "${GREEN}[RESIDUOS]${NC} $1"; }
warn() { echo -e "${YELLOW}[AVISO]${NC} $1"; }
info() { echo -e "${BLUE}[INFO]${NC} $1"; }

MODE="dry"
MIN_SIZE_MB=1
IGNORE_FDA=0   # --ignore-fda: segue mesmo sem Acesso Total ao Disco

while [ $# -gt 0 ]; do
    case "$1" in
        --interactive|-i) MODE="interactive" ;;
        --all|-a)         MODE="all" ;;
        --dry-run|-n)     MODE="dry" ;;
        --min-size)       shift; MIN_SIZE_MB="${1:-1}" ;;
        --ignore-fda)     IGNORE_FDA=1 ;;
        -h|--help)        sed -n '3,20p' "$0"; exit 0 ;;
        *) warn "Opcao desconhecida: $1" ;;
    esac
    shift
done

TRASH_DIR="$HOME/.Trash/mac-cleanner-$(date +%Y%m%d-%H%M%S)"
REPORT=""
ans=""

# Pergunta s/N lendo do terminal real (o stdin pode estar ocupado por um pipe).
# Sem tty disponivel responde "nao" - assim rodar via cron/CI nunca apaga nada.
confirm() {
    ans=""
    if [ ! -r /dev/tty ] || ! : >/dev/tty 2>/dev/null; then
        warn "  (sem terminal interativo - assumindo NAO)"
        return 1
    fi
    read -r -p "$1" ans </dev/tty || return 1
    [[ "$ans" =~ ^[sS]$ ]]
}

# -----------------------------------------------------------------------------
# 0. Full Disk Access - sem isso o script "funciona" mas nao apaga metade das
#    coisas, e o TCC nega em silencio (foi o que mascarou 39GB de residuo).
# -----------------------------------------------------------------------------
HAS_FDA=1
if ! ls "$HOME/.Trash" >/dev/null 2>&1 || ! ls "$HOME/Library/Cookies" >/dev/null 2>&1; then
    HAS_FDA=0
    echo ""
    echo -e "${RED}================================================================${NC}"
    echo -e "${RED} SEM ACESSO TOTAL AO DISCO${NC}"
    echo -e "${RED}================================================================${NC}"
    warn "O macOS esta bloqueando este terminal (TCC). Consequencias:"
    warn "  - ~/.Trash e ~/Downloads sao invisiveis para o script"
    warn "  - remocoes nesses locais falham SEM mensagem de erro"
    echo ""
    info "Corrija em: Ajustes do Sistema > Privacidade e Seguranca"
    info "            > Acesso Total ao Disco > adicione seu terminal"
    info "Depois REINICIE o terminal e rode de novo."
    echo ""
    if [ "$IGNORE_FDA" = "1" ]; then
        warn "--ignore-fda: seguindo com resultado PARCIAL."
    else
        confirm "Continuar mesmo assim (resultado parcial)? (s/N): " || exit 1
    fi
fi

# -----------------------------------------------------------------------------
# 1. Inventario dos apps instalados: bundle IDs + nomes
# -----------------------------------------------------------------------------
log "Mapeando apps instalados..."

INSTALLED_IDS=$(mktemp)
INSTALLED_NAMES=$(mktemp)
trap 'rm -f "$INSTALLED_IDS" "$INSTALLED_NAMES"' EXIT

APP_ROOTS=(
    "/Applications"
    "/Applications/Utilities"
    "/System/Applications"
    "/System/Applications/Utilities"
    "/System/Library/CoreServices"
    "/Library/Application Support"
    "$HOME/Applications"
)

while IFS= read -r app; do
    [ -n "$app" ] || continue
    name=$(basename "$app" .app)
    printf '%s\n' "$(echo "$name" | tr '[:upper:]' '[:lower:]')" >> "$INSTALLED_NAMES"
    bid=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist" 2>/dev/null)
    [ -n "$bid" ] && printf '%s\n' "$(echo "$bid" | tr '[:upper:]' '[:lower:]')" >> "$INSTALLED_IDS"
done < <(
    for root in "${APP_ROOTS[@]}"; do
        [ -d "$root" ] && find "$root" -maxdepth 3 -name "*.app" -type d 2>/dev/null
    done
)

# Bundles registrados no LaunchServices (pega apps fora dos caminhos acima).
#
# CUIDADO: o lsregister guarda registro FANTASMA de app desinstalado - ele so
# limpa o banco quando bem entende. Confiar nele cru faz o script concluir "o
# app existe" e nunca sugerir o rastro (foi o que escondeu 21GB de WhatsApp
# desinstalado). Por isso so aceitamos o bundle ID quando o .app apontado
# ainda existe no disco de verdade.
LSREG=/System/Library/Frameworks/CoreServices.framework/Versions/A/Frameworks/LaunchServices.framework/Versions/A/Support/lsregister
if [ -x "$LSREG" ]; then
    "$LSREG" -dump 2>/dev/null | awk '
        /^[[:space:]]*path:/ {
            p = $0; sub(/^[[:space:]]*path:[[:space:]]*/, "", p); path = p; next
        }
        /^[[:space:]]*bundle id:/ {
            b = $0; sub(/^[[:space:]]*bundle id:[[:space:]]*/, "", b)
            if (path != "") print tolower(b) "\t" path
            path = ""
        }' | while IFS=$'\t' read -r bid apath; do
            # so conta se o bundle ainda esta no disco
            [ -n "$bid" ] && [ -e "$apath" ] && printf '%s\n' "$bid"
        done >> "$INSTALLED_IDS"
fi

# Casks do Homebrew que nao geram .app (CLI-only, drivers, etc.)
if command -v brew &>/dev/null; then
    brew list --cask 2>/dev/null | tr '[:upper:]' '[:lower:]' >> "$INSTALLED_NAMES"
    brew list --formula 2>/dev/null | tr '[:upper:]' '[:lower:]' >> "$INSTALLED_NAMES"
fi

sort -u "$INSTALLED_IDS"   -o "$INSTALLED_IDS"
sort -u "$INSTALLED_NAMES" -o "$INSTALLED_NAMES"

info "$(wc -l < "$INSTALLED_IDS" | tr -d ' ') bundle IDs e $(wc -l < "$INSTALLED_NAMES" | tr -d ' ') nomes registrados."

# -----------------------------------------------------------------------------
# 2. Listas de protecao - nunca sugerir remocao
# -----------------------------------------------------------------------------
# Prefixos de bundle ID do sistema
PROTECTED_ID_PREFIXES="com.apple. group.com.apple. com.microsoft.autoupdate com.docker."

# Nomes de pastas que nao pertencem a um app (dados do sistema ou de dev)
PROTECTED_NAMES=(
    "AddressBook" "CallHistoryDB" "CallHistoryTransactions" "CloudDocs" "com.apple"
    "CrashReporter" "FileProvider" "Knowledge" "MobileSync" "SyncServices" "iCloud"
    "Apple" "AppleMediaServices" "Dock" "SpeechRecognitionCore" "Screen Sharing"
    "GeoServices" "Siri" "Spotlight" "PassKit" "AppleIntelligence"
    # Fabricantes de plugin de audio: o suporte fica em /Library mesmo quando o
    # app-companheiro sai, mas os VST/AU continuam usando (presets, licencas).
    "PositiveGrid" "Avid" "Native Instruments" "Waves" "iZotope" "Focusrite"
    "Steinberg" "Arturia" "Toontrack" "Steven Slate Audio Center"
    ".DS_Store" "Caches" "Containers" "Group Containers"
    # ferramentas de dev / gerenciadores - apagar quebra ambiente
    "Homebrew" "npm" "nvm" "node" "pnpm" "yarn" "pip" "pypoetry" "uv" "rustup" "cargo"
    "gem" "bundler" "go" "gradle" "maven" "docker" "kubernetes" "gcloud" "aws" "ssh" "gnupg"
    "JetBrains" "Code" "Cursor" "Zed" "Sublime Text" "iTerm2" "warp" "ghostty"
    "Claude" "claude" "claude-cli-nodejs" "Ollama"
    "Firefox" "Mozilla" "Google" "Chromium" "BraveSoftware" "Microsoft"
)
# Nota: proteger "Google"/"Claude" acima blinda a PASTA INTEIRA do app, inclusive
# subpastas que sao puro cache reconstruivel (ex.: 4GB de modelo de IA local do
# Chrome). A varredura de orfaos nao alcanca esses casos - por isso existe a
# secao "PESOS-PESADOS RECONSTRUIVEIS" no cleanner.sh, que trata cada subpasta
# nominalmente em vez de confiar na heuristica de orfao.

is_protected() {
    local n="$1" p
    for p in $PROTECTED_ID_PREFIXES; do
        case "$n" in "$p"*) return 0 ;; esac
    done
    for p in "${PROTECTED_NAMES[@]}"; do
        [ "$n" = "$p" ] && return 0
    done
    case "$n" in
        com.apple*|.*|*.savedState.plist) return 0 ;;
    esac
    return 1
}

# -----------------------------------------------------------------------------
# 3. Varredura dos locais de rastro
# -----------------------------------------------------------------------------
SCAN_DIRS=(
    "$HOME/Library/Application Support"
    "$HOME/Library/Caches"
    "$HOME/Library/Containers"
    "$HOME/Library/Group Containers"
    "$HOME/Library/HTTPStorages"
    "$HOME/Library/WebKit"
    "$HOME/Library/Logs"
    "$HOME/Library/Saved Application State"
    "$HOME/Library/Preferences"
    "$HOME/Library/Cookies"
    "$HOME/Library/LaunchAgents"
    "$HOME/Library/Application Scripts"
    # Nivel de sistema - exige sudo para remover, mas e onde mora o rastro
    # mais gordo (ex.: /Library/Application Support/Adobe com 6.4GB)
    "/Library/Application Support"
    "/Library/Caches"
    "/Library/Logs"
    "/Library/Preferences"
    "/Library/LaunchAgents"
    "/Library/LaunchDaemons"
    "/Library/PrivilegedHelperTools"
    "/Library/Internet Plug-Ins"
)
# NAO varrer /Library/Audio/Plug-Ins: VST/VST3/AU sao plugins de DAW e por
# definicao nao tem .app correspondente - a heuristica marcaria TODOS como
# orfaos. Limpeza de plugin tem que ser manual.

log "Varrendo diretorios de rastro..."

ENTRIES=$(mktemp)
ORPHANS=$(mktemp)
CANDIDATES=$(mktemp)
trap 'rm -f "$INSTALLED_IDS" "$INSTALLED_NAMES" "$ENTRIES" "$ORPHANS" "$CANDIDATES" "$REPORT" 2>/dev/null' EXIT

# Coleta: <chave normalizada> TAB <caminho>
for dir in "${SCAN_DIRS[@]}"; do
    [ -d "$dir" ] || continue
    for entry in "$dir"/*; do
        [ -e "$entry" ] || continue
        base=$(basename "$entry")
        key="$base"
        key="${key%.savedState}"
        key="${key%.plist}"
        key="${key%.binarycookies}"
        key="${key%.log}"
        is_protected "$key" && continue
        printf '%s\t%s\n' "$key" "$entry" >> "$ENTRIES"
    done
done

# -----------------------------------------------------------------------------
# 4. Matching em um unico passe (awk com hash) - o loop em bash era O(n*m)
# -----------------------------------------------------------------------------
log "Cruzando com os apps instalados..."

awk -F'\t' -v idfile="$INSTALLED_IDS" -v namefile="$INSTALLED_NAMES" '
function squash(s) { gsub(/[ _-]/, "", s); return s }
BEGIN {
    while ((getline l < idfile) > 0)   if (l != "") { ids[l]=1; nids++; idlist[nids]=l }
    while ((getline l < namefile) > 0) if (l != "") { names[l]=1; sq[squash(l)]=1 }
    # tokens genericos que nao identificam um app
    split("com org net io co us de app dev ai desktop mac macos helper www it fr es br pro inc ltd group", g, " ")
    for (i in g) generic[g[i]]=1
}
{
    key=$1; path=$2
    low=tolower(key)

    # (a) bundle ID exato
    if (low in ids) next

    # (b) rastro e sub-namespace de um app instalado, ou vice-versa
    #     testa cada prefixo do rastro: com.foo.bar.helper -> com.foo.bar, com.foo
    n=split(low, p, ".")
    if (n > 1) {
        pref=p[1]
        for (i=2; i<=n; i++) {
            pref = pref "." p[i]
            if (pref in ids) next
        }
    }
    # app instalado e mais especifico que o rastro (raro, mas acontece)
    for (i=1; i<=nids; i++) if (index(idlist[i], low ".") == 1) { skip=1; break }
    if (skip) { skip=0; next }

    # (c) nome legivel bate com nome de app
    if (low in names) next
    if (squash(low) in sq) next
    # (c2) prefixo: "Antigravity" (rastro) vs "Antigravity IDE.app" (instalado)
    #      exige >=4 chars pra nao casar coisas curtas por acidente
    slow = squash(low)
    if (length(slow) >= 4) {
        for (s in sq) {
            if (length(s) < 4) continue
            if (index(s, slow) == 1 || index(slow, s) == 1) { skip=1; break }
        }
        if (skip) { skip=0; next }
    }

    # (d) algum token do bundle ID bate com nome de app (com.figma.desktop -> figma)
    if (n > 2) {
        for (i=1; i<=n; i++) {
            t=p[i]
            if (t in generic || length(t) < 3) continue
            if (t in names || t in sq) { skip=1; break }
        }
        if (skip) { skip=0; next }
    }

    print key "\t" path
}' "$ENTRIES" > "$ORPHANS"

# -----------------------------------------------------------------------------
# 5. Tamanhos (du so nos orfaos - o caro roda no conjunto ja reduzido)
# -----------------------------------------------------------------------------
ORPHAN_COUNT=$(wc -l < "$ORPHANS" | tr -d ' ')
log "Calculando tamanho de $ORPHAN_COUNT itens sem app correspondente..."

while IFS=$'\t' read -r key entry; do
    size_kb=$(du -sk "$entry" 2>/dev/null | cut -f1)
    [ -n "$size_kb" ] || continue
    [ "$size_kb" -lt $((MIN_SIZE_MB * 1024)) ] && continue
    printf '%s\t%s\t%s\n' "$size_kb" "$key" "$entry" >> "$CANDIDATES"
done < "$ORPHANS"
if [ ! -s "$CANDIDATES" ]; then
    log "Nenhum residuo acima de ${MIN_SIZE_MB}MB encontrado. Sistema limpo!"
    exit 0
fi

# Agrupa por identificador para mostrar o total por app
log "Residuos encontrados (agrupados por app):"
echo ""

TOTAL_KB=0
GROUP_KEYS=$(cut -f2 "$CANDIDATES" | sort -u)

# monta relatorio ordenado por tamanho total do grupo
REPORT=$(mktemp)

while IFS= read -r g; do
    gkb=$(awk -F'\t' -v k="$g" '$2==k {s+=$1} END {print s+0}' "$CANDIDATES")
    printf '%s\t%s\n' "$gkb" "$g" >> "$REPORT"
done <<< "$GROUP_KEYS"

human() { awk -v k="$1" 'BEGIN{ if(k>=1048576) printf "%.1fGB", k/1048576; else if(k>=1024) printf "%.0fMB", k/1024; else printf "%dKB", k }'; }

process_group() {
    local gkb="$1" key="$2"
    echo -e "${YELLOW}▸ $key${NC}  ($(human "$gkb"))"
    awk -F'\t' -v k="$key" '$2==k {print "    " $3}' "$CANDIDATES"

    case "$MODE" in
        dry) return ;;
        all) ;;
        interactive)
            confirm "  Mover para a Lixeira? (s/N/q): "
            [ "$ans" = "q" ] && { warn "Interrompido."; exit 0; }
            [[ "$ans" =~ ^[sS]$ ]] || { echo "  mantido."; echo; return; }
            ;;
    esac

    mkdir -p "$TRASH_DIR"
    awk -F'\t' -v k="$key" '$2==k {print $3}' "$CANDIDATES" | while IFS= read -r path; do
        # Caminhos fora do home pertencem ao root: precisam de sudo.
        SUDO=""
        case "$path" in "$HOME"/*) ;; *) SUDO="sudo" ;; esac

        # Nomes iguais vindos de diretorios diferentes colidiriam na lixeira
        # (ex.: Adobe em ~/Library e em /Library) - prefixa a origem.
        dest="$TRASH_DIR/$(echo "${path#/}" | tr '/' '_')"

        if err=$($SUDO mv "$path" "$dest" 2>&1); then
            echo -e "  ${GREEN}✓${NC} movido: $path"
        else
            warn "  falhou: $path"
            [ -n "$err" ] && warn "    -> $err"
        fi
    done
    echo
}

sort -rn "$REPORT" > "$REPORT.sorted" && mv "$REPORT.sorted" "$REPORT"

TOTAL_KB=$(awk -F'\t' '{s+=$1} END {print s+0}' "$REPORT")

if [ "$MODE" = "all" ]; then
    warn "Modo --all: $(wc -l < "$REPORT" | tr -d ' ') apps, $(human "$TOTAL_KB") serao movidos para a Lixeira."
    confirm "Confirmar? (s/N): " || { warn "Cancelado."; exit 0; }
fi

while IFS=$'\t' read -r gkb key; do
    process_group "$gkb" "$key"
done < "$REPORT"

echo "=========================================="
log "Total identificado: $(human "$TOTAL_KB") em $(wc -l < "$REPORT" | tr -d ' ') apps"
if [ "$MODE" = "dry" ]; then
    echo ""
    info "Isto foi apenas um relatorio (dry-run). Para remover:"
    info "  ./orphans.sh --interactive   (decide item a item)"
    info "  ./orphans.sh --all           (remove tudo de uma vez)"
else
    [ -d "$TRASH_DIR" ] && info "Arquivos movidos para: $TRASH_DIR"
    info "Confira a Lixeira antes de esvaziar - da pra restaurar qualquer item."
fi
echo "=========================================="
