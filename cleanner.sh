#!/bin/bash

# =============================================================================
# Script de Limpeza para macOS
# Remove caches, arquivos temporarios, rastros de apps e libera espaco em disco
# =============================================================================

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log() { echo -e "${GREEN}[LIMPEZA]${NC} $1"; }
warn() { echo -e "${YELLOW}[AVISO]${NC} $1"; }
error() { echo -e "${RED}[ERRO]${NC} $1"; }

# Mostrar espaco antes
echo "=========================================="
echo " LIMPEZA DE DISCO - macOS"
echo "=========================================="
echo ""
BEFORE=$(df -h / | awk 'NR==2 {print $4}')
log "Espaco disponivel ANTES: $BEFORE"
echo ""

# Pedir senha sudo uma vez
sudo -v

# Manter sudo ativo durante o script
while true; do sudo -n true; sleep 60; kill -0 "$$" || exit; done 2>/dev/null &

# --- CACHES DO SISTEMA ---
log "Limpando caches do sistema..."
sudo rm -rf /Library/Caches/* 2>/dev/null || true
sudo rm -rf /System/Library/Caches/* 2>/dev/null || true
sudo rm -rf ~/Library/Caches/* 2>/dev/null || true

# --- LOGS DO SISTEMA ---
log "Limpando logs do sistema..."
sudo rm -rf /private/var/log/asl/*.asl 2>/dev/null || true
sudo rm -rf /private/var/log/*.log 2>/dev/null || true
sudo rm -rf ~/Library/Logs/* 2>/dev/null || true
sudo rm -rf /Library/Logs/* 2>/dev/null || true

# --- ARQUIVOS TEMPORARIOS ---
log "Limpando arquivos temporarios..."
sudo rm -rf /private/tmp/* 2>/dev/null || true
sudo rm -rf /private/var/tmp/* 2>/dev/null || true
sudo rm -rf ~/Library/Application\ Support/CrashReporter/* 2>/dev/null || true
sudo rm -rf /Library/Application\ Support/CrashReporter/* 2>/dev/null || true

# --- CACHES DE NAVEGADORES (sem apagar dados de usuario) ---
log "Limpando cache do Safari..."
rm -rf ~/Library/Caches/com.apple.Safari/* 2>/dev/null || true
rm -rf ~/Library/Caches/com.apple.Safari.SearchHelper/* 2>/dev/null || true

log "Limpando cache do Chrome..."
rm -rf ~/Library/Caches/Google/Chrome/* 2>/dev/null || true
rm -rf ~/Library/Application\ Support/Google/Chrome/Default/Service\ Worker/CacheStorage/* 2>/dev/null || true
rm -rf ~/Library/Application\ Support/Google/Chrome/Default/GPUCache/* 2>/dev/null || true
rm -rf ~/Library/Application\ Support/Google/Chrome/Default/Code\ Cache/* 2>/dev/null || true
rm -rf ~/Library/Application\ Support/Google/Chrome/ShaderCache/* 2>/dev/null || true

log "Limpando cache do Firefox..."
rm -rf ~/Library/Caches/Firefox/* 2>/dev/null || true

log "Limpando cache do Brave..."
rm -rf ~/Library/Caches/BraveSoftware/* 2>/dev/null || true
rm -rf ~/Library/Application\ Support/BraveSoftware/Brave-Browser/Default/Service\ Worker/CacheStorage/* 2>/dev/null || true
rm -rf ~/Library/Application\ Support/BraveSoftware/Brave-Browser/Default/GPUCache/* 2>/dev/null || true
rm -rf ~/Library/Application\ Support/BraveSoftware/Brave-Browser/Default/Code\ Cache/* 2>/dev/null || true

log "Limpando cache do Arc..."
rm -rf ~/Library/Caches/company.thebrowser.Browser/* 2>/dev/null || true

# --- CACHES DE APPS DE DESENVOLVIMENTO ---
log "Limpando caches de desenvolvimento..."

# Xcode
rm -rf ~/Library/Developer/Xcode/DerivedData/* 2>/dev/null || true
rm -rf ~/Library/Developer/Xcode/Archives/* 2>/dev/null || true
rm -rf ~/Library/Developer/Xcode/iOS\ DeviceSupport/* 2>/dev/null || true
rm -rf ~/Library/Caches/com.apple.dt.Xcode/* 2>/dev/null || true

# CocoaPods cache
rm -rf ~/Library/Caches/CocoaPods/* 2>/dev/null || true

# Gradle
rm -rf ~/.gradle/caches/* 2>/dev/null || true

# Maven
rm -rf ~/.m2/repository/* 2>/dev/null || true

# --- NPM / NODE ---
log "Limpando cache do npm..."
npm cache clean --force 2>/dev/null || true

log "Limpando cache do yarn..."
yarn cache clean 2>/dev/null || true

log "Limpando cache do pnpm..."
pnpm store prune 2>/dev/null || true

# Procurar e remover node_modules em projetos nao acessados ha mais de 30 dias
log "Procurando node_modules nao utilizados (>30 dias sem acesso)..."
echo ""
FOUND_NM=$(find ~/Projects ~/Documents ~/Desktop -maxdepth 4 -name "node_modules" -type d -atime +30 2>/dev/null || true)
if [ -n "$FOUND_NM" ]; then
    NM_SIZE=$(echo "$FOUND_NM" | xargs du -sh 2>/dev/null | sort -rh)
    echo "$NM_SIZE"
    echo ""
    read -p "Deseja remover TODOS os node_modules listados acima? (s/N): " CONFIRM_NM
    if [[ "$CONFIRM_NM" =~ ^[sS]$ ]]; then
        echo "$FOUND_NM" | xargs rm -rf
        log "node_modules removidos!"
    else
        warn "node_modules mantidos."
    fi
else
    log "Nenhum node_modules antigo encontrado."
fi

# --- HOMEBREW ---
log "Limpando cache do Homebrew..."
brew cleanup --prune=all 2>/dev/null || true
brew autoremove 2>/dev/null || true
rm -rf "$(brew --cache)" 2>/dev/null || true

# --- DOCKER (se instalado) ---
if command -v docker &>/dev/null; then
    log "Limpando Docker (imagens/containers/volumes nao utilizados)..."
    read -p "Deseja limpar Docker? Isso remove imagens e containers parados (s/N): " CONFIRM_DOCKER
    if [[ "$CONFIRM_DOCKER" =~ ^[sS]$ ]]; then
        docker system prune -af 2>/dev/null || true
        docker volume prune -f 2>/dev/null || true
    fi
fi

# --- SPOTLIGHT ---
log "Reconstruindo indice do Spotlight (libera espaco temporario)..."
sudo mdutil -E / 2>/dev/null || true

# --- TIME MACHINE SNAPSHOTS LOCAIS ---
log "Removendo snapshots locais do Time Machine..."
SNAPSHOTS=$(tmutil listlocalsnapshots / 2>/dev/null | grep "com.apple" || true)
if [ -n "$SNAPSHOTS" ]; then
    echo "$SNAPSHOTS" | while read -r snap; do
        SNAP_DATE=$(echo "$snap" | sed 's/com.apple.TimeMachine.//')
        sudo tmutil deletelocalsnapshots "$SNAP_DATE" 2>/dev/null || true
    done
    log "Snapshots removidos!"
else
    log "Nenhum snapshot local encontrado."
fi

# --- MAIL DOWNLOADS ---
log "Limpando downloads do Mail..."
rm -rf ~/Library/Containers/com.apple.mail/Data/Library/Mail\ Downloads/* 2>/dev/null || true

# --- LIXEIRA ---
log "Esvaziando Lixeira..."
rm -rf ~/.Trash/* 2>/dev/null || true
sudo rm -rf /Volumes/*/.Trashes/* 2>/dev/null || true

# --- iOS BACKUPS ANTIGOS ---
log "Verificando backups antigos do iOS..."
if [ -d ~/Library/Application\ Support/MobileSync/Backup ]; then
    BACKUP_SIZE=$(du -sh ~/Library/Application\ Support/MobileSync/Backup 2>/dev/null | cut -f1)
    if [ -n "$BACKUP_SIZE" ]; then
        warn "Backups iOS encontrados: $BACKUP_SIZE"
        read -p "Deseja remover backups antigos do iOS? (s/N): " CONFIRM_IOS
        if [[ "$CONFIRM_IOS" =~ ^[sS]$ ]]; then
            rm -rf ~/Library/Application\ Support/MobileSync/Backup/* 2>/dev/null || true
            log "Backups removidos!"
        fi
    fi
fi

# --- RASTROS DE APPS DESINSTALADOS ---
log "Procurando rastros de apps desinstalados..."
# Listar apps com suporte mas sem .app correspondente
APPS_DIR="/Applications"
SUPPORT_DIR="$HOME/Library/Application Support"

if [ -d "$SUPPORT_DIR" ]; then
    for dir in "$SUPPORT_DIR"/*/; do
        dirname=$(basename "$dir")
        # Pular diretorios do sistema
        case "$dirname" in
            Apple|com.apple.*|AddressBook|CallHistoryDB|CloudDocs|CrashReporter|Knowledge|MobileSync|Google|Microsoft*) continue ;;
        esac
        # Verificar se existe app correspondente
        if ! ls "$APPS_DIR"/*"$dirname"* &>/dev/null && ! ls "$APPS_DIR"/"$dirname".app &>/dev/null; then
            SIZE=$(du -sh "$dir" 2>/dev/null | cut -f1)
            if [[ "$SIZE" == *G* ]] || [[ "$SIZE" == *[5-9][0-9][0-9]M* ]]; then
                warn "Possivel rastro: $dirname ($SIZE)"
            fi
        fi
    done
fi

# --- SWAP E SLEEP IMAGE ---
log "Limpando sleep image e swap files..."
sudo rm -f /private/var/vm/sleepimage 2>/dev/null || true
sudo rm -rf /private/var/vm/swapfile* 2>/dev/null || true

# --- PURGE MEMORIA ---
log "Purgando memoria inativa..."
sudo purge 2>/dev/null || true

# --- RESULTADO FINAL ---
echo ""
echo "=========================================="
AFTER=$(df -h / | awk 'NR==2 {print $4}')
log "Espaco disponivel DEPOIS: $AFTER"
log "Espaco ANTES: $BEFORE"
echo "=========================================="
echo ""
log "Limpeza concluida!"
warn "Reinicie o Mac para melhor resultado (libera caches do kernel)."
