#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
MATRIX_FILE="$SCRIPT_DIR/build_matrix.yaml"
QUERY="$SCRIPT_DIR/matrix_query.py"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

log_error()   { echo -e "${RED}✖ PREFLIGHT ERROR: $1${NC}" >&2; }
log_success() { echo -e "${GREEN}✓ $1${NC}"; }
log_warn()    { echo -e "${YELLOW}⚠  $1${NC}"; }
log_info()    { echo -e "  $1"; }
log_header()  { echo -e "${CYAN}--- $1 ---${NC}"; }

fail() {
    log_error "$1"
    log_error "Build blocked by preflight check."
    exit 1
}

# ============================================================
# Validate schema helper function
# ============================================================
validate_schema() {
    local schema_name="$1"
    local file_path="$2"
    shift 2
    local required_keys=("$@")

    local missing=0
    for key in "${required_keys[@]}"; do
        if [[ "$key" == ANY_OF\|\|* ]]; then
            # ANY_OF group: at least one must be present
            local any_of_content="${key#ANY_OF||}"
            local IFS='||'
            local options=($any_of_content)
            unset IFS
            local found=0
            for opt in "${options[@]}"; do
                if grep -qF "$opt" "$ROOT_DIR/$file_path"; then
                    found=1
                    break
                fi
            done
            if [ "$found" -eq 0 ]; then
                log_error "Schema '$schema_name' missing at least one of: ${options[*]} (in: $file_path)"
                missing=$((missing + 1))
            else
                log_success "Schema '$schema_name' has at least one of: ${options[*]}"
            fi
        else
            if ! grep -qF "$key" "$ROOT_DIR/$file_path"; then
                log_error "Schema '$schema_name' missing '$key' in: $file_path"
                missing=$((missing + 1))
            fi
        fi
    done

    if [ "$missing" -gt 0 ]; then
        fail "Schema validation failed: $schema_name ($missing missing items)"
    else
        log_success "Schema '$schema_name' complete: $file_path"
    fi
}

check_file() {
    local path="$1"
    local desc="$2"
    if [ -f "$ROOT_DIR/$path" ]; then
        log_success "$desc: $path"
    else
        fail "$desc missing: $path"
    fi
}

check_env() {
    local var="$1"
    local desc="$2"
    if [ -z "${!var:-}" ]; then
        fail "Environment variable $var is not set ($desc)"
    else
        log_success "$desc: $var is set"
    fi
}

check_dir() {
    local path="$1"
    local desc="$2"
    if [ -d "$ROOT_DIR/$path" ]; then
        log_success "$desc: $path"
    else
        fail "$desc missing: $path"
    fi
}

usage() {
    echo "Usage: $0 <platform> <target>"
    echo ""
    echo "Platforms: windows, macos, linux"
    echo ""
    echo "Windows targets:"
    python3 "$QUERY" get-targets windows 2>/dev/null | while IFS='|' read -r name desc; do
        [ -n "$name" ] && echo "  $name: $desc"
    done
    echo ""
    echo "macOS targets:"
    python3 "$QUERY" get-targets macos 2>/dev/null | while IFS='|' read -r name desc; do
        [ -n "$name" ] && echo "  $name: $desc"
    done
    echo ""
    echo "Linux targets:"
    python3 "$QUERY" get-targets linux 2>/dev/null | while IFS='|' read -r name desc; do
        [ -n "$name" ] && echo "  $name: $desc"
    done
    echo ""
    echo "Configuration is read from: $MATRIX_FILE"
    echo "All rules are defined there - do NOT duplicate in this script."
    exit 1
}

if [ $# -lt 2 ]; then
    usage
fi

PLATFORM="$1"
TARGET="$2"

# Validate platform/target exists
if ! python3 "$QUERY" get-targets "$PLATFORM" 2>/dev/null | cut -d'|' -f1 | grep -q "^${TARGET}$"; then
    echo "ERROR: Invalid platform '$PLATFORM' or target '$TARGET'"
    usage
fi

# Get target description
DESCRIPTION=$(python3 "$QUERY" get-targets "$PLATFORM" 2>/dev/null | grep "^${TARGET}|" | cut -d'|' -f2)

echo "============================================"
echo "  LocalSend Build Preflight Check"
echo "  Platform: $PLATFORM | Target: $TARGET"
echo "  Description: $DESCRIPTION"
echo "  Config: build_matrix.yaml"
echo "============================================"
echo ""

# ============================================================
# 1. Common Checks
# ============================================================
log_header "1. Common Checks"

PUBSPEC_VERSION=$(python3 "$QUERY" get-pubspec-version 2>/dev/null) || fail "Cannot read pubspec version"
if [ -z "$PUBSPEC_VERSION" ]; then
    fail "Cannot extract version from pubspec.yaml"
fi
log_success "pubspec version: $PUBSPEC_VERSION"

# ============================================================
# 2. Version Sync Checks (platform-specific)
# ============================================================
log_header "2. Version Synchronization"

VERSION_SYNC_COUNT=0
while IFS='|' read -r sync_target sync_file sync_pattern; do
    [ -z "$sync_target" ] && continue
    VERSION_SYNC_COUNT=$((VERSION_SYNC_COUNT + 1))

    # Remove surrounding quotes from pattern
    sync_pattern="${sync_pattern#\'}"
    sync_pattern="${sync_pattern%\'}"

    EXTRACTED_VERSION=$(python3 "$QUERY" parse-version "$sync_file" "$sync_pattern" 2>/dev/null || true)
    if [ "$EXTRACTED_VERSION" = "NOT_FOUND" ] || [ -z "$EXTRACTED_VERSION" ]; then
        fail "Cannot extract version from $sync_file using pattern: $sync_pattern"
    elif [ "$EXTRACTED_VERSION" = "FILE_NOT_FOUND" ]; then
        fail "Version sync file not found: $sync_file"
    elif [ "$EXTRACTED_VERSION" != "$PUBSPEC_VERSION" ]; then
        fail "Version mismatch in $sync_file: $EXTRACTED_VERSION != pubspec $PUBSPEC_VERSION"
    fi
    log_success "$sync_target version matches: $EXTRACTED_VERSION"
done < <(python3 "$QUERY" get-version-sync "$PLATFORM" 2>/dev/null)

if [ "$VERSION_SYNC_COUNT" -eq 0 ]; then
    log_info "No version sync checks for this platform"
fi

# ============================================================
# 3. Required Files
# ============================================================
log_header "3. Required Resources"

FILE_COUNT=0
while IFS='|' read -r path desc; do
    [ -z "$path" ] && continue
    FILE_COUNT=$((FILE_COUNT + 1))
    check_file "$path" "$desc"
done < <(python3 "$QUERY" get-required-files "$PLATFORM" "$TARGET" 2>/dev/null)

# ============================================================
# 4. Required Directories
# ============================================================
DIR_COUNT=0
while IFS='|' read -r path desc; do
    [ -z "$path" ] && continue
    DIR_COUNT=$((DIR_COUNT + 1))
    check_dir "$path" "$desc"
done < <(python3 "$QUERY" get-required-dirs "$PLATFORM" "$TARGET" 2>/dev/null)

if [ "$FILE_COUNT" -eq 0 ] && [ "$DIR_COUNT" -eq 0 ]; then
    log_info "No resource checks for this target"
fi

# ============================================================
# 5. Required Content in Files (schemas, permissions, etc.)
# ============================================================
log_header "4. Permissions & Configuration Schema"

# Process required_content_checks
CURRENT_SCHEMA=""
CURRENT_FILE=""
CURRENT_SCHEMA_NAME=""
SCHEMA_KEYS=()
SCHEMA_SEVERITY="error"
PROCESSING_SCHEMA=false
ICON_PATTERN=""
ICON_SIZES=()
MSIX_PATTERN=""
MSIX_TYPES=()
MSIX_SCALES=()

_validate_pending_schema() {
    if [ "$PROCESSING_SCHEMA" = true ] && [ "${#SCHEMA_KEYS[@]}" -gt 0 ] && [ -n "$CURRENT_FILE" ]; then
        validate_schema "$CURRENT_SCHEMA_NAME" "$CURRENT_FILE" "${SCHEMA_KEYS[@]}"
    fi
    PROCESSING_SCHEMA=false
    SCHEMA_KEYS=()
    CURRENT_FILE=""
    SCHEMA_SEVERITY="error"
}

_validate_icon_sizes() {
    if [ -z "$ICON_PATTERN" ] || [ "${#ICON_SIZES[@]}" -eq 0 ]; then
        return
    fi
    local missing=0
    for size in "${ICON_SIZES[@]}"; do
        local icon_path="${ICON_PATTERN//\{size\}/$size}"
        if [ ! -f "$ROOT_DIR/$icon_path" ]; then
            log_error "macOS icon missing: ${size}px ($icon_path)"
            missing=$((missing + 1))
        else
            log_success "macOS icon ${size}px: $icon_path"
        fi
    done
    if [ "$missing" -gt 0 ]; then
        fail "macOS icon size validation failed ($missing missing)"
    fi
    ICON_PATTERN=""
    ICON_SIZES=()
}

_validate_msix_images() {
    if [ -z "$MSIX_PATTERN" ] || [ "${#MSIX_TYPES[@]}" -eq 0 ]; then
        return
    fi
    local missing=0
    for t in "${MSIX_TYPES[@]}"; do
        for s in "${MSIX_SCALES[@]}"; do
            local img_path="${MSIX_PATTERN//\{type\}/$t}"
            img_path="${img_path//\{scale\}/$s}"
            if [ ! -f "$ROOT_DIR/$img_path" ]; then
                log_error "MSIX image missing: $t.$s ($img_path)"
                missing=$((missing + 1))
            fi
        done
    done
    if [ "$missing" -gt 0 ]; then
        fail "MSIX image validation failed ($missing missing)"
    else
        log_success "MSIX images complete (${#MSIX_TYPES[@]} types x ${#MSIX_SCALES[@]} scales)"
    fi
    MSIX_PATTERN=""
    MSIX_TYPES=()
    MSIX_SCALES=()
}

while IFS= read -r line; do
    [ -z "$line" ] && continue

    if [[ "$line" == SCHEMA\|* ]]; then
        _validate_pending_schema
        _validate_icon_sizes
        CURRENT_SCHEMA_NAME=$(echo "$line" | cut -d'|' -f2)
        SCHEMA_KEYS=()
        CURRENT_FILE=""
        SCHEMA_SEVERITY="error"
        PROCESSING_SCHEMA=true
    elif [[ "$line" == "  FILE|"* ]]; then
        CURRENT_FILE="${line#  FILE|}"
    elif [[ "$line" == "  KEY|"* ]]; then
        SCHEMA_KEYS+=("${line#  KEY|}")
    elif [[ "$line" == "  FIELD|"* ]]; then
        SCHEMA_KEYS+=("${line#  FIELD|}")
    elif [[ "$line" == "  ANY_OF|"* ]]; then
        ANY_OF_CONTENT="${line#  ANY_OF|}"
        SCHEMA_KEYS+=("ANY_OF||$ANY_OF_CONTENT")
    elif [[ "$line" == "  SEVERITY|"* ]]; then
        SCHEMA_SEVERITY="${line#  SEVERITY|}"
    elif [[ "$line" == "  PATTERN|"* ]]; then
        # Could be icon sizes or MSIX pattern - store for later
        if [[ "$CURRENT_SCHEMA_NAME" == *"icon"* ]]; then
            ICON_PATTERN="${line#  PATTERN|}"
        else
            MSIX_PATTERN="${line#  PATTERN|}"
        fi
    elif [[ "$line" == "  SIZE|"* ]]; then
        ICON_SIZES+=("${line#  SIZE|}")
    elif [[ "$line" == "  TYPE|"* ]]; then
        MSIX_TYPES+=("${line#  TYPE|}")
    elif [[ "$line" == "  SCALE|"* ]]; then
        MSIX_SCALES+=("${line#  SCALE|}")
    elif [[ "$line" == MSIX_IMAGES\|* ]]; then
        _validate_pending_schema
        _validate_icon_sizes
    elif [[ "$line" == FILE\|* ]]; then
        _validate_pending_schema
        _validate_icon_sizes
        FILE_PATH=$(echo "$line" | cut -d'|' -f2)
        FILE_DESC=$(echo "$line" | cut -d'|' -f3)
        REQUIRED_CONTENT=$(echo "$line" | cut -d'|' -f4)
        if [[ "$REQUIRED_CONTENT" == ANY_OF\|\|* ]]; then
            ANY_OF_CONTENT="${REQUIRED_CONTENT#ANY_OF||}"
            IFS='||'
            options=($ANY_OF_CONTENT)
            unset IFS
            found=0
            for opt in "${options[@]}"; do
                if python3 "$QUERY" file-contains "$FILE_PATH" "$opt" >/dev/null 2>&1; then
                    found=1
                    break
                fi
            done
            if [ "$found" -eq 0 ]; then
                fail "$FILE_DESC missing at least one of: ${options[*]} (in: $FILE_PATH)"
            fi
            log_success "$FILE_DESC: has at least one of: ${options[*]}"
        elif [ -n "$REQUIRED_CONTENT" ]; then
            if ! python3 "$QUERY" file-contains "$FILE_PATH" "$REQUIRED_CONTENT" >/dev/null 2>&1; then
                fail "$FILE_DESC missing required content '$REQUIRED_CONTENT' in: $FILE_PATH"
            fi
            log_success "$FILE_DESC: contains '$REQUIRED_CONTENT'"
        fi
    fi
done < <(python3 "$QUERY" get-required-content "$PLATFORM" "$TARGET" 2>/dev/null)

_validate_pending_schema
_validate_icon_sizes
_validate_msix_images

# ============================================================
# 6. Required Environment Variables (CI-only)
# ============================================================
log_header "5. Signing Environment"

if [ "${CI:-false}" = "true" ]; then
    ENV_COUNT=0
    while IFS='|' read -r var_name var_desc; do
        [ -z "$var_name" ] && continue
        ENV_COUNT=$((ENV_COUNT + 1))
        check_env "$var_name" "$var_desc"
    done < <(python3 "$QUERY" get-required-envs "$PLATFORM" "$TARGET" --ci 2>/dev/null)

    if [ "$ENV_COUNT" -eq 0 ]; then
        log_info "No signing environment variables required for this target"
    fi
else
    log_info "CI environment not detected - skipping signing env checks (will run in CI)"
fi

# ============================================================
# 7. Dart Deep Validation
# ============================================================
log_header "6. Dart Deep Validation"

if command -v dart &> /dev/null; then
    if ! dart run "$SCRIPT_DIR/validate_build_config.dart" --platform "$PLATFORM" --target "$TARGET" 2>&1; then
        fail "Dart validation failed"
    fi
    log_success "Dart deep validation passed"
else
    log_warn "Dart SDK not available, skipping Dart validation (will run in CI)"
fi

# ============================================================
# 8. Build Script Check
# ============================================================
log_header "7. Build Script"

BUILD_SCRIPT=$(python3 "$QUERY" get-build-script "$PLATFORM" "$TARGET" 2>/dev/null || true)
if [ "$BUILD_SCRIPT" = "null" ] || [ -z "$BUILD_SCRIPT" ]; then
    log_info "No dedicated build script (distributor-based build)"
else
    if [ ! -f "$ROOT_DIR/$BUILD_SCRIPT" ]; then
        fail "Build script missing: $BUILD_SCRIPT"
    fi
    if [ ! -x "$ROOT_DIR/$BUILD_SCRIPT" ]; then
        log_warn "Build script not executable: $BUILD_SCRIPT"
    else
        log_success "Build script ready: $BUILD_SCRIPT"
    fi

    if ! grep -qi "preflight" "$ROOT_DIR/$BUILD_SCRIPT" 2>/dev/null; then
        fail "Build script $BUILD_SCRIPT does NOT call preflight — all build scripts must invoke preflight.sh with the correct platform/target"
    fi
    if ! grep -q "$PLATFORM[[:space:]]$TARGET" "$ROOT_DIR/$BUILD_SCRIPT" 2>/dev/null; then
        fail "Build script $BUILD_SCRIPT does NOT call preflight with $PLATFORM $TARGET — mismatch between matrix declaration and actual call"
    fi
    log_success "Build script calls preflight with correct args: $PLATFORM $TARGET"
fi

# ============================================================
# 8. Full Script Preflight Coverage Check (CI only)
# ============================================================
if [ "${PREFLIGHT_FULL_CHECK:-}" = "1" ]; then
    log_header "8. Full Script Preflight Coverage"
    if ! python3 "$QUERY" check-preflight-in-scripts 2>/dev/null; then
        fail "Some build scripts are missing or do not call preflight — see errors above"
    fi
    log_success "All build scripts verified: exist + call correct preflight"
fi

# ============================================================
# Summary
# ============================================================
echo ""
echo "============================================"
echo -e "${GREEN}✓ ALL PREFLIGHT CHECKS PASSED${NC}"
echo "  Platform: $PLATFORM | Target: $TARGET"
echo "  Config source: build_matrix.yaml"
echo "============================================"
echo ""
