#!/bin/bash

# =============================================================================
# Script de Limpeza para macOS
# Remove caches, arquivos temporarios, rastros de apps e libera espaco em disco
# =============================================================================

# Sem 'set -e': o script e feito de dezenas de limpezas independentes e uma
# falha isolada (arquivo em uso, SIP) nao deve abortar o resto.
set -uo pipefail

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
# Aviso antecipado: sem FDA boa parte da limpeza falha em silencio.
if ! ls ~/.Trash >/dev/null 2>&1 || ! ls ~/Downloads >/dev/null 2>&1; then
    error "SEM ACESSO TOTAL AO DISCO - a limpeza sera PARCIAL."
    warn "~/.Trash e ~/Downloads ficam invisiveis e as remocoes falham calado."
    warn "Conceda em: Ajustes > Privacidade e Seguranca > Acesso Total ao Disco"
    warn "Adicione seu terminal, reinicie-o e rode de novo."
    echo ""
fi

# Espaco livre do volume de dados (nao do volume de sistema, que e read-only)
BEFORE=$(df -h /System/Volumes/Data | awk 'NR==2 {print $4}')
log "Espaco disponivel ANTES: $BEFORE"
echo ""

# Pedir senha sudo uma vez
sudo -v

# Manter sudo ativo durante o script (encerra junto com ele)
while true; do sudo -n true; sleep 60; kill -0 "$$" 2>/dev/null || exit; done 2>/dev/null &
SUDO_KEEPALIVE_PID=$!
trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null' EXIT

# --- CACHES DO SISTEMA ---
log "Limpando caches do sistema..."
sudo rm -rf /Library/Caches/* 2>/dev/null || true
# /System/Library/Caches fica no volume de sistema selado (SIP): o rm sempre
# falha e nao libera nada. Removido.
rm -rf ~/Library/Caches/* 2>/dev/null || true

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

# Simuladores iOS obsoletos - runtimes de versoes do Xcode que nem existem
# mais na maquina. Costuma ser o maior item de "System Data" em Mac de dev.
if [ -d /Library/Developer/CoreSimulator ]; then
    SIM_SIZE=$(du -sh /Library/Developer/CoreSimulator/Caches 2>/dev/null | cut -f1)
    log "Limpando caches do CoreSimulator ($SIM_SIZE)..."
    # O grosso fica em /Library (nao no home) e sao imagens de runtime baixadas:
    # o Xcode rebaixa se precisar. Costuma ser o maior item de "System Data".
    sudo rm -rf /Library/Developer/CoreSimulator/Caches/* 2>/dev/null || true
    rm -rf ~/Library/Developer/CoreSimulator/Caches/* 2>/dev/null || true
    # Simuladores de runtimes que nao existem mais
    command -v xcrun &>/dev/null && xcrun simctl delete unavailable 2>/dev/null || true
fi

# Runtimes de Simulador iOS baixados via MobileAsset. Ficam em
# /System/Volumes/Data/System/Library/AssetsV2 - um caminho invisivel pelo
# /System normal, porque o firmlink desvia para o volume selado. Cada runtime
# passa de 7GB. Sem Xcode instalado nao ha como sequer usa-los.
SIM_ASSETS="/System/Volumes/Data/System/Library/AssetsV2/com_apple_MobileAsset_iOSSimulatorRuntime"
if [ -d "$SIM_ASSETS" ]; then
    SA_SIZE=$(sudo du -sh "$SIM_ASSETS" 2>/dev/null | cut -f1)
    if command -v xcrun &>/dev/null && xcrun simctl help &>/dev/null; then
        # Xcode presente: usar o caminho suportado, que atualiza o banco do
        # mobileassetd em vez de deixar registro orfao.
        log "Removendo runtimes de simulador nao utilizados ($SA_SIZE)..."
        xcrun simctl runtime delete unusable 2>/dev/null || true
    else
        warn "Runtimes de Simulador iOS: $SA_SIZE, mas o Xcode NAO esta instalado."
        warn "Sem Xcode eles sao inutilizaveis (o 'simctl' nem existe)."
        read -r -p "Remover? Reinstalar o Xcode baixa de novo (s/N): " C </dev/tty
        [[ "$C" =~ ^[sS]$ ]] && { sudo rm -rf "$SIM_ASSETS"/*.asset && log "Removido: $SA_SIZE"; }
    fi
fi

# Android: system images de AVDs deletados + caches do SDK
if [ -d ~/.android ]; then
    rm -rf ~/.android/cache/* 2>/dev/null || true
    rm -rf ~/.android/build-cache/* 2>/dev/null || true
fi

# Editores Electron (VS Code, Antigravity IDE, Cursor): WebStorage e CachedData
# incham por conta de service workers e crescem indefinidamente.
log "Limpando caches de editores Electron..."
for editor in "Code" "Antigravity IDE" "Cursor" "Windsurf"; do
    base="$HOME/Library/Application Support/$editor"
    [ -d "$base" ] || continue
    rm -rf "$base/Cache"/* 2>/dev/null || true
    rm -rf "$base/CachedData"/* 2>/dev/null || true
    rm -rf "$base/Code Cache"/* 2>/dev/null || true
    rm -rf "$base/GPUCache"/* 2>/dev/null || true
    rm -rf "$base/logs"/* 2>/dev/null || true
    # WebStorage guarda estado de extensoes/paineis - regenera, mas incha muito
    rm -rf "$base/WebStorage"/* 2>/dev/null || true
done

# --- NPM / NODE ---
log "Limpando cache do npm..."
npm cache clean --force 2>/dev/null || true

log "Limpando cache do yarn..."
yarn cache clean 2>/dev/null || true

log "Limpando cache do pnpm..."
pnpm store prune 2>/dev/null || true

# --- CACHES DE BUILD EM PROJETOS ---
# O maior ponto cego de qualquer limpador de disco. Ficam em pasta OCULTA
# dentro do projeto, entao:
#   - o Ajustes > Armazenamento conta como "Documents" (parece arquivo seu)
#   - a varredura de orfaos nao olha ~/Projects
#   - nenhuma delas e versionada (estao todas no .gitignore)
# Caso real: 37GB de .turbo num monorepo + 8.8GB de .next. Mais que TODOS os
# apps somados - enquanto o usuario desinstalava Premiere pra ganhar espaco.
#
# Tudo aqui e regenerado no proximo build. O custo de apagar e um build mais
# lento uma vez; o custo de nao apagar e dezenas de GB invisiveis.
log "Procurando caches de build em projetos..."

# Criterio de entrada nesta lista: alguma FERRAMENTA recria o item sozinha.
#
# Nao usamos "esta no .gitignore" como regra, por mais tentador que seja: o
# .gitignore tambem lista .env, *.key, credentials.json e secrets/ - arquivos
# que existem em UM lugar so no mundo justamente por nao serem versionados.
# "O git ignora" significa "nao tem backup", nao "da pra recriar".
BUILD_CACHES=(".turbo" ".next" ".nuxt" ".svelte-kit" ".angular" ".vite"
              ".parcel-cache" ".cache" "dist" "build" "target" "coverage"
              ".pytest_cache" "__pycache__" ".gradle" ".mypy_cache"
              ".ruff_cache" ".eslintcache" ".rollup.cache" ".tsbuildinfo"
              "out" ".output" ".astro" ".docusaurus" ".expo" "DerivedData"
              ".terraform" "Pods" ".dart_tool" ".swiftpm" "vendor/bundle")

BC_LIST=$(mktemp)
BC_TOTAL=0
for root in ~/Projects ~/Documents ~/Desktop ~/Developer ~/dev ~/code; do
    [ -d "$root" ] || continue
    for name in "${BUILD_CACHES[@]}"; do
        while IFS= read -r hit; do
            [ -n "$hit" ] || continue
            # nunca descer em node_modules: os caches de dentro somem junto com ele
            case "$hit" in */node_modules/*) continue ;; esac
            # Nome generico pode ser pasta sua (ex.: "out" com videos exportados):
            # so aceita se estiver num repositorio e ignorado pelo git.
            case "$name" in
                dist|build|out|target|coverage|.cache|.output|Pods)
                    git -C "$(dirname "$hit")" check-ignore -q "$hit" 2>/dev/null || continue ;;
            esac
            kb=$(du -sk "$hit" 2>/dev/null | cut -f1)
            [ -n "$kb" ] && [ "$kb" -gt 51200 ] || continue   # >50MB
            printf '%s\t%s\n' "$kb" "$hit" >> "$BC_LIST"
        done < <(find "$root" -maxdepth 7 \( -name node_modules -o -name .git \) -prune -o -type d -name "$name" -prune -print 2>/dev/null)
    done
done

if [ -s "$BC_LIST" ]; then
    sort -rn "$BC_LIST" -o "$BC_LIST"
    BC_TOTAL=$(awk -F'\t' '{s+=$1} END {print s+0}' "$BC_LIST")
    echo ""
    awk -F'\t' '{ if ($1>=1048576) printf "  %.1fGB\t%s\n", $1/1048576, $2;
                  else printf "  %dMB\t%s\n", $1/1024, $2 }' "$BC_LIST"
    echo ""
    warn "Total em caches de build: $(awk -v k="$BC_TOTAL" 'BEGIN{printf "%.1f GB", k/1048576}')"
    warn "Tudo isso e regenerado no proximo build (nada versionado)."
    read -r -p "Remover todos? (s/N): " C </dev/tty
    if [[ "$C" =~ ^[sS]$ ]]; then
        # rm direto: mandar dezenas de GB pra Lixeira so adia o ganho de espaco
        cut -f2 "$BC_LIST" | while IFS= read -r p; do rm -rf "$p" 2>/dev/null; done
        log "Caches de build removidos!"
    else
        warn "Caches mantidos."
    fi
else
    log "Nenhum cache de build relevante encontrado."
fi
rm -f "$BC_LIST"

# --- EXTRA: PASTAS IGNORADAS PELO GIT (opcional, com trava) ---
# Pega o que a lista fixa acima nao previu: build de ferramenta obscura, saida
# customizada ("dist-prod", "_site"), artefato de projeto legado.
#
# A trava existe porque "o git ignora" NAO quer dizer "da pra recriar". O
# .gitignore e onde moram .env, chaves e credenciais - e como nunca foram
# commitados, apagar e perda definitiva. Por isso so entram aqui pastas cujo
# nome bate com padrao de artefato de build; qualquer coisa com cara de
# segredo ou dado e descartada, mesmo estando ignorada.
if command -v git &>/dev/null; then
    echo ""
    read -r -p "Procurar tambem pastas ignoradas pelo git? (s/N): " C </dev/tty
    if [[ "$C" =~ ^[sS]$ ]]; then
        log "Varrendo repositorios..."
        GI_LIST=$(mktemp)
        for root in ~/Projects ~/Developer ~/dev ~/code; do
            [ -d "$root" ] || continue
            while IFS= read -r gitdir; do
                repo=$(dirname "$gitdir")
                # -d: so diretorios ignorados, sem listar arquivo por arquivo
                while IFS= read -r rel; do
                    [ -n "$rel" ] || continue
                    p="$repo/${rel%/}"
                    [ -d "$p" ] || continue
                    b=$(basename "$p")
                    # NUNCA: segredo, dado, ou dependencia baixada
                    case "$b" in
                        .env*|*secret*|*credential*|*.key|*key*|*cert*|*.pem|\
                        certs|private|backup*|*backup|data|db|database|\
                        uploads|storage|media|.ssh|.gnupg|.aws|.config)
                            continue ;;
                    esac
                    # SO se parecer artefato de build regeneravel
                    case "$b" in
                        dist*|build*|out|.out*|target|coverage|.cache|*cache*|\
                        .next|.nuxt|.turbo|.vite|.parcel*|.svelte-kit|.angular|\
                        __pycache__|*.egg-info|.tox|_site|public/build|tmp|temp) ;;
                        *) continue ;;
                    esac
                    kb=$(du -sk "$p" 2>/dev/null | cut -f1)
                    [ -n "$kb" ] && [ "$kb" -gt 102400 ] || continue   # >100MB
                    printf '%s\t%s\n' "$kb" "$p" >> "$GI_LIST"
                done < <(git -C "$repo" ls-files --ignored --exclude-standard --others --directory 2>/dev/null)
            done < <(find "$root" -maxdepth 3 -name .git -type d -prune 2>/dev/null)
        done

        if [ -s "$GI_LIST" ]; then
            sort -rn "$GI_LIST" -o "$GI_LIST"
            echo ""
            awk -F'\t' '{ if ($1>=1048576) printf "  %.1fGB\t%s\n", $1/1048576, $2;
                          else printf "  %dMB\t%s\n", $1/1024, $2 }' "$GI_LIST"
            echo ""
            warn "Total: $(awk -F'\t' -v x=1 '{s+=$1} END {printf "%.1f GB", s/1048576}' "$GI_LIST")"
            warn "Revise a lista: sao pastas ignoradas pelo git com nome de artefato."
            read -r -p "Remover? (s/N): " C2 </dev/tty
            [[ "$C2" =~ ^[sS]$ ]] && {
                cut -f2 "$GI_LIST" | while IFS= read -r p; do rm -rf "$p" 2>/dev/null; done
                log "Removidos!"
            }
        else
            log "Nada relevante alem do que ja foi limpo."
        fi
        rm -f "$GI_LIST"
    fi
fi

# node_modules de projetos parados ha mais de 30 dias.
# A idade vem dos arquivos do PROJETO (atime de pasta nao e confiavel no APFS).
# Lista lida linha a linha: 'xargs rm -rf' quebrava caminho com espaco e podia
# apagar outra pasta.
log "Procurando node_modules de projetos parados (>30 dias sem alteracao)..."
NM_LIST=$(mktemp)
for root in ~/Projects ~/Documents ~/Desktop ~/Developer ~/dev ~/code; do
    [ -d "$root" ] || continue
    while IFS= read -r nm; do
        proj=$(dirname "$nm")
        [ -f "$proj/package.json" ] || continue
        # em monorepo, a atividade vale para o repositorio inteiro
        top=$(git -C "$proj" rev-parse --show-toplevel 2>/dev/null) || top="$proj"
        case "$top" in "$root"/*) ;; *) top="$proj" ;; esac
        recent=$(find "$top" \( -name node_modules -o -name .git -o -name .next -o -name .turbo \) -prune \
                 -o -type f ! -name .DS_Store -mtime -30 -print 2>/dev/null | head -n 1)
        [ -n "$recent" ] && continue
        kb=$(du -sk "$nm" 2>/dev/null | cut -f1)
        [ -n "$kb" ] && printf '%s\t%s\n' "$kb" "$nm" >> "$NM_LIST"
    done < <(find "$root" -maxdepth 7 -name node_modules -type d -prune 2>/dev/null)
done
if [ -s "$NM_LIST" ]; then
    sort -rn "$NM_LIST" -o "$NM_LIST"
    awk -F'\t' '{ printf "  %dMB\t%s\n", $1/1024, $2; s+=$1 } END { printf "  Total: %.1f GB\n", s/1048576 }' "$NM_LIST"
    read -r -p "Remover TODOS os node_modules listados? (s/N): " C </dev/tty
    if [[ "$C" =~ ^[sS]$ ]]; then
        cut -f2- "$NM_LIST" | while IFS= read -r p; do [ -n "$p" ] && rm -rf "$p"; done
        log "node_modules removidos!"
    else
        warn "node_modules mantidos."
    fi
else
    log "Nenhum node_modules antigo encontrado."
fi
rm -f "$NM_LIST"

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
# 'mdutil -E' NAO libera espaco: apaga o indice e reindexa tudo em seguida,
# consumindo CPU e ocupando o mesmo espaco (as vezes mais) no fim. Removido.

# --- RESTOS DE INSTALACAO DO macOS ---
# Um upgrade interrompido deixa o payload do instalador no volume de dados e
# ninguem nunca limpa - conta como "System Data" e fica la por meses.
for leftover in "/System/Volumes/Data/macOS Install Data" \
                "/System/Volumes/Data/Previous Content" \
                "/System/Volumes/Data/.PreviousSystemInformation" \
                "/macOS Install Data"; do
    [ -e "$leftover" ] || continue
    LEFT_SIZE=$(sudo du -sh "$leftover" 2>/dev/null | cut -f1)
    warn "Resto de instalacao do macOS: $leftover ($LEFT_SIZE)"
    read -r -p "Remover? So faca isso se o Mac esta bootando normal (s/N): " C </dev/tty
    [[ "$C" =~ ^[sS]$ ]] && sudo rm -rf "$leftover" 2>/dev/null && log "Removido."
done

# --- MAIL DOWNLOADS ---
log "Limpando downloads do Mail..."
rm -rf ~/Library/Containers/com.apple.mail/Data/Library/Mail\ Downloads/* 2>/dev/null || true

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

# --- PESOS-PESADOS RECONSTRUIVEIS ---
# Subpastas grandes DENTRO de apps instalados. A varredura de orfaos nunca as
# alcanca (o app existe, entao a pasta inteira e "legitima"), mas o conteudo e
# cache reconstruivel que cresce sem teto. Caso real: 4GB de modelo de IA do
# Chrome + 5.1GB de VM do Claude escondidos assim.
#
# Regra para entrar nesta lista: o app RECRIA o item sozinho quando precisar.
# Nada aqui pode ser dado de usuario.
log "Verificando caches pesados de apps instalados..."

HEAVY=(
    "$HOME/Library/Application Support/Google/Chrome/OptGuideOnDeviceModel|Modelo de IA local do Chrome (rebaixado sob demanda)"
    "$HOME/Library/Application Support/Google/Chrome/OptGuideOnDeviceClassifierModel|Classificador de IA do Chrome"
    "$HOME/Library/Application Support/Google/Chrome/optimization_guide_model_store|Modelos auxiliares do Chrome"
    "$HOME/Library/Application Support/Claude/vm_bundles|Imagem de VM do Claude (recriada sob demanda)"
    "$HOME/Library/Application Support/Adobe/Common/Media Cache Files|Cache de midia do Premiere/After Effects"
    "$HOME/Library/Application Support/Adobe/Common/Peak Files|Formas de onda de audio (regeneradas)"
    "$HOME/Library/Application Support/Adobe/Common/Analyzer Cache Files|Cache do analisador Adobe"
)

for item in "${HEAVY[@]}"; do
    hp="${item%%|*}"; hdesc="${item##*|}"
    [ -e "$hp" ] || continue
    hsize=$(du -sh "$hp" 2>/dev/null | cut -f1)
    hkb=$(du -sk "$hp" 2>/dev/null | cut -f1)
    # ignora se for irrelevante (<200MB)
    [ -n "$hkb" ] && [ "$hkb" -lt 204800 ] && continue
    warn "$hdesc: $hsize"
    read -r -p "  Remover? Recriado automaticamente pelo app (s/N): " C </dev/tty
    if [[ "$C" =~ ^[sS]$ ]]; then
        if command -v trash &>/dev/null; then
            trash "$hp" 2>/dev/null && log "  Movido para a Lixeira: $hsize"
        else
            rm -rf "$hp" 2>/dev/null && log "  Removido: $hsize"
        fi
    fi
done

# --- RESIDUOS DE APPS DESINSTALADOS ---
# Delegado para orphans.sh: varre 12 diretorios de rastro, cruza com bundle IDs
# dos apps instalados e move o que sobrou para a Lixeira (reversivel).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -x "$SCRIPT_DIR/orphans.sh" ]; then
    echo ""
    log "Procurando residuos de apps desinstalados..."
    "$SCRIPT_DIR/orphans.sh" --interactive </dev/tty || true
else
    warn "orphans.sh nao encontrado - pulando limpeza de residuos."
fi

# --- DADOS PESADOS DE APPS JA DESINSTALADOS ---
# Caso classico: o app sai, mas o Group Container/dados ficam - as vezes com
# GIGABYTES de midia do usuario. O orphans.sh sozinho pode nao pegar (o nome da
# pasta nao bate com o nome do app, ou o LaunchServices ainda tem registro
# fantasma), entao aqui a checagem e explicita: o .app existe ou nao?
#
# IMPORTANTE: parte disso e DADO DE USUARIO (fotos/videos recebidos), nao cache.
# Por isso cada item avisa o que se perde antes de perguntar.
log "Verificando dados de apps ja desinstalados..."

# formato: <caminho dos dados>|<app que o criou>|<o que se perde>
LEFTOVER=(
    "$HOME/Library/Group Containers/group.net.whatsapp.WhatsApp.shared|/Applications/WhatsApp.app|MIDIA DAS CONVERSAS (fotos/videos). So reinstalar NAO restaura."
    "$HOME/Library/Containers/net.whatsapp.WhatsApp|/Applications/WhatsApp.app|Dados do app WhatsApp."
    "$HOME/Library/Application Support/Steam|/Applications/Steam.app|Jogos baixados (re-baixaveis pela conta Steam)."
    "$HOME/Library/Application Support/CapCut|/Applications/CapCut.app|Projetos e cache do CapCut."
    "$HOME/Library/Android|/Applications/Android Studio.app|SDK do Android (re-baixavel)."
)

for item in "${LEFTOVER[@]}"; do
    lpath="${item%%|*}"; rest="${item#*|}"
    lapp="${rest%%|*}"; lwarn="${rest##*|}"
    [ -e "$lpath" ] || continue
    # se o app AINDA esta instalado, nao e residuo - nao mexe
    [ -e "$lapp" ] && continue
    lsize=$(du -sh "$lpath" 2>/dev/null | cut -f1)
    echo ""
    warn "App desinstalado, dados permanecem: $(basename "$lapp" .app) ($lsize)"
    warn "  Conteudo: $lwarn"
    read -r -p "  Mover para a Lixeira? (s/N): " C </dev/tty
    if [[ "$C" =~ ^[sS]$ ]]; then
        if command -v trash &>/dev/null; then
            trash "$lpath" 2>/dev/null && log "  Movido para a Lixeira: $lsize" \
                || warn "  Falhou (pode exigir Acesso Total ao Disco)."
        else
            mv "$lpath" "$HOME/.Trash/" 2>/dev/null && log "  Movido: $lsize" \
                || warn "  Falhou (pode exigir Acesso Total ao Disco)."
        fi
    fi
done

# --- SWAP E SLEEP IMAGE ---
# Apagar swapfile com o sistema rodando remove memoria em uso ativo: o kernel
# recria na hora e pode travar processos. O macOS ja gerencia isso sozinho.
# Se precisar mesmo, o caminho e reiniciar - nao apagar a quente. Removido.

# --- LIXEIRA (por ultimo) ---
# Tem que vir DEPOIS dos residuos: eles vao para a Lixeira, e o espaco so volta
# quando ela e esvaziada. Lixeira de disco externo nao e tocada.
if ls ~/.Trash >/dev/null 2>&1; then
    TRASH_SIZE=$(du -sh ~/.Trash 2>/dev/null | cut -f1)
    warn "Lixeira: $TRASH_SIZE (inclui os residuos movidos agora). Esse espaco so volta ao esvaziar."
    warn "Confira o conteudo no Finder antes de responder."
    read -r -p "Esvaziar DEFINITIVAMENTE? (s/N): " C </dev/tty
    if [[ "$C" =~ ^[sS]$ ]]; then
        # sudo: residuos vindos de /Library pertencem ao root
        sudo find "${HOME:?}/.Trash" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null
        log "Lixeira apos esvaziar: $(du -sh ~/.Trash 2>/dev/null | cut -f1)"
    else
        warn "Lixeira mantida."
    fi
else
    error "Sem acesso a ~/.Trash: a Lixeira NAO foi esvaziada. Esvazie pelo Finder."
fi

# --- SNAPSHOTS LOCAIS DO TIME MACHINE (por ultimo) ---
# Snapshot segura os blocos do que foi apagado. O tmutil espera so a data
# (AAAA-MM-DD-HHMMSS), sem o sufixo ".local".
snap_dates() { tmutil listlocalsnapshots / 2>/dev/null | grep 'com.apple.TimeMachine' | grep -oE '[0-9]{4}-[0-9]{2}-[0-9]{2}-[0-9]{6}'; }
SNAPS=$(snap_dates || true)
if [ -n "$SNAPS" ]; then
    warn "Snapshots locais do Time Machine: $(echo "$SNAPS" | wc -l | tr -d ' ')"
    read -r -p "Remover? Voce perde esses pontos de restauracao locais (s/N): " C </dev/tty
    if [[ "$C" =~ ^[sS]$ ]]; then
        while IFS= read -r d; do sudo tmutil deletelocalsnapshots "$d" >/dev/null 2>&1; done <<< "$SNAPS"
        log "Snapshots restantes: $(snap_dates | wc -l | tr -d ' ')"
    fi
else
    log "Nenhum snapshot local encontrado."
fi

# --- PURGE MEMORIA ---
log "Purgando memoria inativa..."
sudo purge 2>/dev/null || true

# --- RESULTADO FINAL ---
echo ""
echo "=========================================="
AFTER=$(df -h /System/Volumes/Data | awk 'NR==2 {print $4}')
log "Espaco disponivel DEPOIS: $AFTER"
log "Espaco ANTES: $BEFORE"
echo "=========================================="
echo ""
log "Limpeza concluida!"
warn "Reinicie o Mac para melhor resultado (libera caches do kernel)."
