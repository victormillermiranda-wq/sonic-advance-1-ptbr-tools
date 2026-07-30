Set-StrictMode -Version 2.0

function Convert-ToBase64Utf8 {
    param([string]$Text)
    return [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Text))
}

function Invoke-Sa1Build {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory=$true)][string]$ProjectRoot,
        [Parameter(Mandatory=$true)][string]$ResultDirectory,
        [Parameter(Mandatory=$true)][string]$LogDirectory,
        [Parameter(Mandatory=$true)][string]$Stamp
    )

    New-Item -ItemType Directory -Force -Path $ResultDirectory, $LogDirectory | Out-Null

    $sourceB64 = Convert-ToBase64Utf8 $ProjectRoot
    $resultB64 = Convert-ToBase64Utf8 $ResultDirectory
    $stampB64 = Convert-ToBase64Utf8 $Stamp

    $scriptTemplate = @'
#!/usr/bin/env bash
set -u -o pipefail

decode() { printf '%s' "$1" | base64 -d; }

SOURCE_WIN="$(decode '__SOURCE_B64__')"
RESULT_WIN="$(decode '__RESULT_B64__')"
STAMP="$(decode '__STAMP_B64__')"

SOURCE="$(wslpath -a -u "$SOURCE_WIN")"
RESULTS="$(wslpath -a -u "$RESULT_WIN")"

STATE_ROOT="${HOME}/.local/share/planeta-sonic-tools/sonic-advance-1"
CACHE_ROOT="${HOME}/.cache/planeta-sonic-tools"
WORK_ROOT="${STATE_ROOT}/workspaces"
WORK="${WORK_ROOT}/run_${STAMP}"
AGBCC_CACHE="${CACHE_ROOT}/agbcc"

mkdir -p "$RESULTS" "$WORK_ROOT" "$CACHE_ROOT"

status_file="$RESULTS/STATUS_BUILD_WSL.txt"
main_log="$RESULTS/LOG_BUILD_WSL_COMPLETO.txt"
: > "$main_log"

log() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" | tee -a "$main_log"
}

fail() {
  code="$1"
  shift
  log "ERRO[$code]: $*"
  {
    printf 'STATUS=ERRO\n'
    printf 'ERROR_CODE=%s\n' "$code"
    printf 'ERROR_MESSAGE=%s\n' "$*"
    printf 'WORKSPACE=%s\n' "$WORK"
  } > "$status_file"
  exit "$code"
}

install_deps() {
  missing=0
  for cmd in git make gcc g++ tar base64 sha1sum arm-none-eabi-as arm-none-eabi-ar arm-none-eabi-ld arm-none-eabi-objcopy; do
    command -v "$cmd" >/dev/null 2>&1 || missing=1
  done
  if [ "$missing" -eq 0 ]; then
    log "Dependencias basicas ja presentes."
    return 0
  fi

  log "Dependencias ausentes. Tentando reparo automatico."
  packages="build-essential binutils-arm-none-eabi gcc-arm-none-eabi libpng-dev libarchive-tools git ca-certificates"

  if [ "$(id -u)" -eq 0 ]; then
    apt-get update >>"$main_log" 2>&1 || return 1
    DEBIAN_FRONTEND=noninteractive apt-get install -y $packages >>"$main_log" 2>&1 || return 1
  elif command -v sudo >/dev/null 2>&1; then
    sudo apt-get update >>"$main_log" 2>&1 || return 1
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y $packages >>"$main_log" 2>&1 || return 1
  else
    return 1
  fi
}

agbcc_complete() {
  root="$1"
  [ -x "$root/agbcc" ] &&
  [ -x "$root/old_agbcc" ] &&
  [ -f "$root/libgcc.a" ] &&
  [ -f "$root/libc.a" ] &&
  [ -d "$root/libc/include" ] &&
  [ -d "$root/ginclude" ]
}

install_agbcc_manual() {
  src="$1"
  dest="$WORK/tools/agbcc"
  mkdir -p "$dest/bin" "$dest/include" "$dest/lib"
  cp -f "$src/agbcc" "$dest/bin/agbcc"
  cp -f "$src/old_agbcc" "$dest/bin/old_agbcc"
  if [ -f "$src/agbcc_arm" ]; then cp -f "$src/agbcc_arm" "$dest/bin/agbcc_arm"; fi
  cp -R "$src/libc/include/." "$dest/include/"
  cp -R "$src/ginclude/." "$dest/include/"
  cp -f "$src/libgcc.a" "$dest/lib/libgcc.a"
  cp -f "$src/libc.a" "$dest/lib/libc.a"
  chmod +x "$dest/bin/agbcc" "$dest/bin/old_agbcc"
}

workspace_agbcc_complete() {
  [ -x "$WORK/tools/agbcc/bin/agbcc" ] &&
  [ -x "$WORK/tools/agbcc/bin/old_agbcc" ] &&
  [ -f "$WORK/tools/agbcc/lib/libgcc.a" ] &&
  [ -f "$WORK/tools/agbcc/lib/libc.a" ]
}

prepare_agbcc() {
  if workspace_agbcc_complete; then
    log "agbcc ja presente na copia isolada."
    printf 'AGBCC_STRATEGY=workspace_existing\n' >> "$status_file"
    return 0
  fi

  for candidate in \
    "$AGBCC_CACHE" \
    "${HOME}/.cache/planeta_sonic_sat_r_agbcc" \
    "/root/.cache/planeta_sonic_sat_r_agbcc"; do
    if agbcc_complete "$candidate"; then
      log "Reutilizando cache agbcc: $candidate"
      install_agbcc_manual "$candidate" || continue
      if workspace_agbcc_complete; then
        printf 'AGBCC_STRATEGY=cache:%s\n' "$candidate" >> "$status_file"
        return 0
      fi
    fi
  done

  log "Cache completo nao encontrado. Preparando agbcc oficial."
  if [ ! -d "$AGBCC_CACHE/.git" ]; then
    rm -rf "$AGBCC_CACHE"
    git clone --depth 1 https://github.com/SAT-R/agbcc.git "$AGBCC_CACHE" >>"$main_log" 2>&1 || return 1
  else
    git -C "$AGBCC_CACHE" fetch --depth 1 origin master >>"$main_log" 2>&1 || true
    git -C "$AGBCC_CACHE" reset --hard origin/master >>"$main_log" 2>&1 || true
  fi

  if ! agbcc_complete "$AGBCC_CACHE"; then
    (cd "$AGBCC_CACHE" && ./build.sh) >>"$main_log" 2>&1 || return 1
  fi

  agbcc_complete "$AGBCC_CACHE" || return 1
  install_agbcc_manual "$AGBCC_CACHE" || return 1
  workspace_agbcc_complete || return 1
  printf 'AGBCC_STRATEGY=rebuilt_official\n' >> "$status_file"
}

copy_source() {
  rm -rf "$WORK"
  mkdir -p "$WORK"
  log "Copiando a base para workspace Linux isolado: $WORK"
  (
    cd "$SOURCE" &&
    tar \
      --exclude='./TRABALHO' \
      --exclude='./.git' \
      --exclude='./build' \
      --exclude='./out' \
      --exclude='./dist' \
      -cf - .
  ) | (cd "$WORK" && tar -xf -) >>"$main_log" 2>&1
}

run_strategy() {
  name="$1"
  shift
  log "Estrategia de build: $name"
  rm -f "$WORK/sa1.gba" "$WORK/sa1.elf" "$WORK/sa1.map"
  rm -rf "$WORK/build/gba/sa1"
  (
    cd "$WORK"
    "$@"
  ) >>"$main_log" 2>&1
  rc=$?
  if [ -f "$WORK/sa1.gba" ]; then
    size="$(stat -c '%s' "$WORK/sa1.gba" 2>/dev/null || wc -c < "$WORK/sa1.gba")"
    if [ "$size" -ge 1048576 ] && [ "$size" -le 33554432 ]; then
      printf 'BUILD_STRATEGY=%s\n' "$name" >> "$status_file"
      printf 'BUILD_COMMAND_RC=%s\n' "$rc" >> "$status_file"
      return 0
    fi
  fi
  return 1
}

main() {
  : > "$status_file"
  printf 'STATUS=INICIANDO\n' >> "$status_file"
  printf 'SOURCE=%s\n' "$SOURCE" >> "$status_file"
  printf 'WORKSPACE=%s\n' "$WORK" >> "$status_file"

  install_deps || fail 20 "Nao foi possivel instalar ou validar as dependencias Linux."
  copy_source || fail 30 "Falha ao copiar a decompilacao para o workspace Linux."
  prepare_agbcc || fail 40 "Falha ao preparar o agbcc mesmo apos cache, reparo e recompilacao."

  jobs="$(nproc 2>/dev/null || printf '2')"
  [ "$jobs" -gt 8 ] && jobs=8
  [ "$jobs" -lt 1 ] && jobs=1
  printf 'JOBS=%s\n' "$jobs" >> "$status_file"

  if run_strategy "rom_game_name" make -j"$jobs" rom GAME_NAME=sa1 COMPARE=0; then :
  elif run_strategy "target_sa1" make -j"$jobs" sa1; then :
  elif run_strategy "default_game_name" make -j"$jobs" GAME_NAME=sa1 COMPARE=0; then :
  else
    fail 50 "Todas as estrategias seguras de compilacao falharam."
  fi

  output="$RESULTS/SONIC_ADVANCE_1_BASE_RECOMPILADA_${STAMP}.gba"
  cp -f "$WORK/sa1.gba" "$output" || fail 60 "ROM criada, mas nao foi possivel copia-la para o Windows."

  sha1="$(sha1sum "$WORK/sa1.gba" | awk '{print toupper($1)}')"
  sha256="$(sha256sum "$WORK/sa1.gba" | awk '{print toupper($1)}')"
  size="$(stat -c '%s' "$WORK/sa1.gba" 2>/dev/null || wc -c < "$WORK/sa1.gba")"

  {
    printf 'STATUS=SUCESSO\n'
    printf 'RESULT_WIN=%s\n' "$output"
    printf 'SHA1=%s\n' "$sha1"
    printf 'SHA256=%s\n' "$sha256"
    printf 'SIZE=%s\n' "$size"
  } >> "$status_file"

  log "ROM de SA1 criada com sucesso."
  exit 0
}

main
'@

    $script = $scriptTemplate.
        Replace('__SOURCE_B64__', $sourceB64).
        Replace('__RESULT_B64__', $resultB64).
        Replace('__STAMP_B64__', $stampB64)

    $result = Invoke-WslScript -Script $script -TimeoutSeconds 7200

    Set-Content -LiteralPath (Join-Path $LogDirectory 'WSL_STDOUT.txt') -Encoding UTF8 -Value $result.StdOut
    Set-Content -LiteralPath (Join-Path $LogDirectory 'WSL_STDERR.txt') -Encoding UTF8 -Value $result.StdErr
    Set-Content -LiteralPath (Join-Path $LogDirectory 'COMANDO_WSL.txt') -Encoding UTF8 -Value @(
        $result.Command
        ('EXIT_CODE={0}' -f $result.ExitCode)
    )

    $statusPath = Join-Path $ResultDirectory 'STATUS_BUILD_WSL.txt'
    $status = @{}
    if (Test-Path -LiteralPath $statusPath) {
        foreach ($line in Get-Content -LiteralPath $statusPath) {
            if ($line -match '^([^=]+)=(.*)$') {
                $status[$matches[1]] = $matches[2]
            }
        }
    }

    $rom = Get-ChildItem -LiteralPath $ResultDirectory -Filter 'SONIC_ADVANCE_1_BASE_RECOMPILADA_*.gba' -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1

    return [PSCustomObject]@{
        ExitCode = $result.ExitCode
        StdOut = $result.StdOut
        StdErr = $result.StdErr
        Status = $status
        RomPath = if ($rom) { $rom.FullName } else { $null }
        StatusFile = $statusPath
    }
}
