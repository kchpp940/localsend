#!/bin/bash
set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

cd "$PROJECT_ROOT"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

ONLY_CHECK=""
SKIP_CODEGEN=false

while [[ $# -gt 0 ]]; do
    case $1 in
        --only)
            ONLY_CHECK="$2"
            shift 2
            ;;
        --skip-codegen)
            SKIP_CODEGEN=true
            shift
            ;;
        *)
            shift
            ;;
    esac
done

should_check() {
    local check=$1
    if [[ -z "$ONLY_CHECK" ]]; then
        return 0
    fi
    if [[ "$ONLY_CHECK" == *"$check"* ]]; then
        return 0
    fi
    return 1
}

print_section() {
    echo ""
    echo "========================================================================"
    echo " $1"
    echo "========================================================================"
}

print_subsection() {
    echo ""
    echo "────────────────────────────────────────────────────────────────────────"
    echo " $1"
    echo "────────────────────────────────────────────────────────────────────────"
}

print_error() {
    echo -e "  ${RED}❌ $1${NC}"
}

print_warning() {
    echo -e "  ${YELLOW}⚠️  $1${NC}"
}

print_success() {
    echo -e "  ${GREEN}✅ $1${NC}"
}

print_fix_group() {
    echo ""
    echo -e "  ${BLUE}💡 修复命令:${NC}"
    echo -e "     $1"
}

ERRORS=0
WARNINGS=0

declare -A GROUP_ERRORS
declare -A GROUP_WARNINGS
declare -A GROUP_FIX

declare -a FAILED_GROUPS=()

add_group_error() {
    local group=$1
    ((ERRORS++))
    if [[ -z "${GROUP_ERRORS[$group]}" ]]; then
        GROUP_ERRORS[$group]=1
        FAILED_GROUPS+=("$group")
    else
        GROUP_ERRORS[$group]=$((GROUP_ERRORS[$group] + 1))
    fi
}

add_group_warning() {
    local group=$1
    ((WARNINGS++))
    if [[ -z "${GROUP_WARNINGS[$group]}" ]]; then
        GROUP_WARNINGS[$group]=1
    else
        GROUP_WARNINGS[$group]=$((GROUP_WARNINGS[$group] + 1))
    fi
}

set_group_fix() {
    local group=$1
    local fix=$2
    GROUP_FIX[$group]="$fix"
}

# ---------------------------------------------------------------------------
# 读取 lint_config.yaml 配置
# ---------------------------------------------------------------------------
LINT_CONFIG="$PROJECT_ROOT/scripts/lint_config.yaml"

# 读取 YAML 列表（支持嵌套路径，如 platform_api.whitelist_files）
read_yaml_nested_list() {
    local nested_key=$1
    python3 -c "
import sys, re

with open('$LINT_CONFIG', 'r') as f:
    lines = f.readlines()

keys = '$nested_key'.split('.')
depth = len(keys)
current_level = 0
in_target = False
found_target = False

for line in lines:
    stripped = line.strip()
    indent = len(line) - len(line.lstrip())
    
    if not in_target:
        if current_level < depth:
            expected_key = keys[current_level] + ':'
            if stripped == expected_key and indent == current_level * 2:
                current_level += 1
                if current_level == depth:
                    in_target = True
                continue
    else:
        if found_target:
            if indent <= (depth - 1) * 2 and stripped and not stripped.startswith(' '):
                break
            if stripped.startswith('- ') and indent == depth * 2:
                val = stripped[2:].strip()
                if val and not val.startswith('#'):
                    print(val)
            elif stripped.startswith('#') or stripped == '':
                continue
            elif ':' in stripped and indent == depth * 2:
                continue
            elif stripped and indent < depth * 2:
                break
        else:
            if stripped.startswith('- ') and indent == depth * 2:
                found_target = True
                val = stripped[2:].strip()
                if val and not val.startswith('#'):
                    print(val)
            elif stripped and ':' in stripped and indent == depth * 2:
                found_target = True
"
}

# 读取 YAML 字符串值（支持嵌套路径，如 i18n.base_locale）
read_yaml_nested_value() {
    local nested_key=$1
    python3 -c "
import sys

with open('$LINT_CONFIG', 'r') as f:
    lines = f.readlines()

keys = '$nested_key'.split('.')
depth = len(keys)
current_level = 0

for i, line in enumerate(lines):
    stripped = line.strip()
    indent = len(line) - len(line.lstrip())
    
    if current_level < depth:
        expected_key = keys[current_level] + ':'
        if stripped.startswith(keys[current_level] + ':') and indent == current_level * 2:
            # 如果是最后一级键且值在同一行
            if current_level == depth - 1 and ':' in stripped:
                val = stripped.split(':', 1)[1].strip()
                if val:
                    print(val)
                    sys.exit(0)
            current_level += 1
            if current_level == depth:
                # 检查下一行
                if i + 1 < len(lines):
                    next_line = lines[i + 1]
                    next_stripped = next_line.strip()
                    next_indent = len(next_line) - len(next_line.lstrip())
                    if next_indent == depth * 2 and ':' not in next_stripped:
                        val = next_stripped
                        if val and not val.startswith('- '):
                            print(val)
                            sys.exit(0)
"
}

BANNED_IMPORTS=()
BANNED_PATTERNS=()
PLATFORM_WHITELIST=()
DART_IO_PATTERNS=()
ASSETS_DECLARED_DIRS=()
ASSETS_ALLOWED_STRINGS=()
I18N_BASE_LOCALE="en"
I18N_INPUT_DIR="assets/i18n"

if [[ -f "$LINT_CONFIG" ]]; then
    while IFS= read -r line; do
        [[ -n "$line" ]] && BANNED_IMPORTS+=("$line")
    done < <(read_yaml_nested_list "deprecated.banned_imports")

    while IFS= read -r line; do
        [[ -n "$line" ]] && BANNED_PATTERNS+=("$line")
    done < <(read_yaml_nested_list "deprecated.banned_patterns")

    while IFS= read -r line; do
        [[ -n "$line" ]] && PLATFORM_WHITELIST+=("$line")
    done < <(read_yaml_nested_list "platform_api.whitelist_files")

    while IFS= read -r line; do
        [[ -n "$line" ]] && DART_IO_PATTERNS+=("$line")
    done < <(read_yaml_nested_list "platform_api.dart_io_patterns")

    while IFS= read -r line; do
        [[ -n "$line" ]] && ASSETS_DECLARED_DIRS+=("$line")
    done < <(read_yaml_nested_list "assets.declared_dirs")

    while IFS= read -r line; do
        [[ -n "$line" ]] && ASSETS_ALLOWED_STRINGS+=("$line")
    done < <(read_yaml_nested_list "assets.allowed_direct_strings")

    base_locale_val=$(read_yaml_nested_value "i18n.base_locale")
    [[ -n "$base_locale_val" ]] && I18N_BASE_LOCALE="$base_locale_val"

    input_dir_val=$(read_yaml_nested_value "i18n.input_directory")
    [[ -n "$input_dir_val" ]] && I18N_INPUT_DIR="$input_dir_val"
fi

# ---------------------------------------------------------------------------
# 1. Dart Analyzer
# ---------------------------------------------------------------------------
check_analyzer() {
    local module=$1
    local dir=$2
    local cmd=$3

    print_subsection "Dart Analyzer - $module"

    local output
    output=$($cmd analyze --no-fatal-infos 2>&1) || true

    local module_errors=0
    local module_warnings=0

    while IFS= read -r line; do
        if [[ $line == *" error • "* ]]; then
            print_error "$line"
            add_group_error "analyzer"
            ((module_errors++))
        elif [[ $line == *" warning • "* ]]; then
            print_warning "$line"
            add_group_warning "analyzer"
            ((module_warnings++))
        fi
    done <<< "$output"

    if [[ $module_errors -eq 0 && $module_warnings -eq 0 ]]; then
        print_success "No issues found"
    elif [[ $module_errors -gt 0 ]]; then
        set_group_fix "analyzer" "cd $dir && $cmd analyze"
    fi
}

# ---------------------------------------------------------------------------
# 2. Codegen — 调用 app/tool/dev.dart verify
# ---------------------------------------------------------------------------
check_codegen() {
    if [[ "$SKIP_CODEGEN" == true ]]; then
        return
    fi

    print_subsection "代码生成状态"

    local app_dir="$PROJECT_ROOT/app"

    # 调用 dev pipeline 的 verify 命令（从根目录运行，不需要单独安装依赖）
    local verify_output
    verify_output=$(cd "$app_dir" && dart run "$PROJECT_ROOT/app/tool/dev.dart" verify --json 2>&1) || true

    local has_error=$(echo "$verify_output" | python3 -c "
import sys, json
data = json.load(sys.stdin)
print('1' if data.get('hasError') else '0')
" 2>/dev/null || echo "0")

    local has_warning=$(echo "$verify_output" | python3 -c "
import sys, json
data = json.load(sys.stdin)
print('1' if data.get('hasWarning') else '0')
" 2>/dev/null || echo "0")

    local fix_command=$(echo "$verify_output" | python3 -c "
import sys, json
data = json.load(sys.stdin)
print(data.get('fixCommand', 'cd app && dart run build_runner build --delete-conflicting-outputs'))
" 2>/dev/null || echo "cd app && dart run build_runner build --delete-conflicting-outputs")

    local results=$(echo "$verify_output" | python3 -c "
import sys, json
data = json.load(sys.stdin)
for r in data.get('results', []):
    builder = r.get('builder', '')
    status = r.get('status', '')
    issues = '|'.join(r.get('issues', []))
    warnings = '|'.join(r.get('warnings', []))
    print(f'{builder}::{status}::{issues}::{warnings}')
" 2>/dev/null || echo "")

    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        IFS='::' read -r -a parts <<< "$line"
        local builder="${parts[0]}"
        local status="${parts[1]}"
        local issues="${parts[2]}"
        local warnings="${parts[3]}"

        if [[ "$status" == "ok" ]]; then
            print_success "$builder: OK"
        elif [[ "$status" == "warning" ]]; then
            print_warning "$builder: warning"
            if [[ -n "$warnings" ]]; then
                IFS='|' read -ra wlist <<< "$warnings"
                for w in "${wlist[@]}"; do
                    echo -e "    ${YELLOW}$w${NC}"
                done
            fi
            add_group_warning "codegen"
        elif [[ "$status" == "error" ]]; then
            print_error "$builder: error"
            if [[ -n "$issues" ]]; then
                IFS='|' read -ra ilist <<< "$issues"
                for i in "${ilist[@]}"; do
                    echo -e "    ${RED}$i${NC}"
                done
            fi
            add_group_error "codegen"
        fi
    done <<< "$results"

    if [[ $has_error == "1" ]]; then
        set_group_fix "codegen" "$fix_command"
    elif [[ $has_warning != "1" ]]; then
        print_success "所有代码生成产物完整且一致"
    fi
}

# ---------------------------------------------------------------------------
# 3. i18n — 按 build.yaml 配置逐语言对比 key
# ---------------------------------------------------------------------------
check_i18n() {
    print_subsection "i18n Key 完整性"

    local app_dir="$PROJECT_ROOT/app"
    local i18n_dir="$app_dir/$I18N_INPUT_DIR"

    # 优先从 build.yaml 读取配置
    local build_base_locale
    build_base_locale=$(python3 -c "
with open('$app_dir/build.yaml', 'r') as f:
    lines = f.readlines()
in_slang = False
for line in lines:
    stripped = line.strip()
    if 'slang_build_runner' in stripped:
        in_slang = True
        continue
    if in_slang:
        if stripped.startswith('base_locale:'):
            print(stripped.split(':',1)[1].strip())
            break
        elif stripped and not stripped.startswith(' ') and not stripped.startswith('-') and ':' not in stripped:
            break
" 2>/dev/null || echo "")
    [[ -n "$build_base_locale" ]] && I18N_BASE_LOCALE="$build_base_locale"

    if [[ ! -f "$i18n_dir/$I18N_BASE_LOCALE.json" ]]; then
        print_error "基准语言文件 $I18N_BASE_LOCALE.json 不存在"
        add_group_error "i18n"
        set_group_fix "i18n" "cd app && dart run slang"
        print_fix_group "cd app && dart run slang"
        return
    fi

    local has_error=false

    for locale_file in "$i18n_dir"/*.json; do
        local filename=$(basename "$locale_file")
        if [[ $filename == _* ]]; then continue; fi
        if [[ $filename == "$I18N_BASE_LOCALE.json" ]]; then continue; fi

        local comparison
        comparison=$(python3 -c "
import json, sys

def flatten(obj, prefix=''):
    result = {}
    if isinstance(obj, dict):
        for k, v in obj.items():
            key = k if not prefix else f'{prefix}.{k}'
            if isinstance(v, dict):
                result.update(flatten(v, key))
            else:
                result[key] = True
    return result

with open('$i18n_dir/$I18N_BASE_LOCALE.json', 'r') as f:
    base = flatten(json.load(f))
with open('$locale_file', 'r') as f:
    locale = flatten(json.load(f))

missing = sorted(set(base.keys()) - set(locale.keys()))
extra = sorted(set(locale.keys()) - set(base.keys()))

if missing:
    print('MISSING:' + '|'.join(missing))
if extra:
    print('EXTRA:' + '|'.join(extra))
" 2>/dev/null || true)

        if [[ -n "$comparison" ]]; then
            local missing_part=$(echo "$comparison" | grep "^MISSING:" | sed 's/^MISSING://')
            local extra_part=$(echo "$comparison" | grep "^EXTRA:" | sed 's/^EXTRA://')

            if [[ -n "$missing_part" ]]; then
                IFS='|' read -ra missing_keys <<< "$missing_part"
                has_error=true
                print_error "$filename: 缺失 ${#missing_keys[@]} 个 key"
                for key in "${missing_keys[@]:0:10}"; do
                    echo -e "    ${RED}- $key${NC}"
                done
                if [[ ${#missing_keys[@]} -gt 10 ]]; then
                    echo -e "    ${RED}... 还有 $((${#missing_keys[@]} - 10)) 个${NC}"
                fi
                for ((i=0; i<${#missing_keys[@]}; i++)); do
                    add_group_error "i18n"
                done
            fi

            if [[ -n "$extra_part" ]]; then
                IFS='|' read -ra extra_keys <<< "$extra_part"
                print_warning "$filename: 多余 ${#extra_keys[@]} 个 key"
                for key in "${extra_keys[@]:0:10}"; do
                    echo -e "    ${YELLOW}+ $key${NC}"
                done
                if [[ ${#extra_keys[@]} -gt 10 ]]; then
                    echo -e "    ${YELLOW}... 还有 $((${#extra_keys[@]} - 10)) 个${NC}"
                fi
                for ((i=0; i<${#extra_keys[@]}; i++)); do
                    add_group_warning "i18n"
                done
            fi
        fi
    done

    # 检查 slang 生成的未翻译报告
    local missing_report="$i18n_dir/_missing_translations_${I18N_BASE_LOCALE}.json"
    if [[ -f "$missing_report" ]]; then
        local missing_count=$(python3 -c "
import json
with open('$missing_report', 'r') as f:
    data = json.load(f)
    count = 0
    for v in data.values():
        if isinstance(v, list):
            count += len(v)
    print(count)
" 2>/dev/null || echo 0)

        if [[ $missing_count -gt 0 ]]; then
            print_warning "存在未翻译的 key: $missing_count 个"
            for ((i=0; i<missing_count; i++)); do
                add_group_warning "i18n"
            done
        fi
    fi

    if [[ $has_error == true ]]; then
        set_group_fix "i18n" "cd app && dart run slang"
        print_fix_group "cd app && dart run slang"
    elif [[ $(echo "${GROUP_ERRORS[i18n]:-}" | grep -c .) -eq 0 ]]; then
        print_success "所有 i18n key 完整 (base_locale=$I18N_BASE_LOCALE)"
    fi
}

# ---------------------------------------------------------------------------
# 4. Assets — 反查 Dart 引用到真实文件
# ---------------------------------------------------------------------------
check_assets() {
    print_subsection "资源引用有效性"

    local app_dir="$PROJECT_ROOT/app"
    local gen_dir="$app_dir/lib/gen"
    local assets_gen="$gen_dir/assets.gen.dart"
    local asset_error=false

    if [[ ! -f "$assets_gen" ]]; then
        print_error "assets.gen.dart 不存在"
        add_group_error "assets"
        set_group_fix "assets" "cd app && dart run build_runner build --delete-conflicting-outputs"
        print_fix_group "cd app && dart run build_runner build --delete-conflicting-outputs"
        return
    fi

    # 4a. 从 assets.gen.dart 提取所有声明的路径
    local declared_paths
    declared_paths=$(python3 -c "
import re, sys

with open('$assets_gen', 'r') as f:
    content = f.read()

patterns = [
    r\"AssetGenImage\(['\\\"]([^'\\\"]+)['\\\"]\)\",
    r\"String get \w+ => ['\\\"]([^'\\\"]+)['\\\"]\",
    r\"static const String \w+ = ['\\\"]([^'\\\"]+)['\\\"]\",
]

found = set()
for pat in patterns:
    for m in re.finditer(pat, content):
        path = m.group(1)
        if path.startswith('assets/'):
            found.add(path)
for p in sorted(found):
    print(p)
" 2>/dev/null || true)

    # 4b. 验证 gen 中声明的每个路径对应真实文件
    while IFS= read -r asset_path; do
        [[ -n "$asset_path" ]] || continue
        local real_file="$app_dir/$asset_path"
        if [[ ! -f "$real_file" ]]; then
            print_error "assets.gen.dart 声明了 $asset_path 但文件不存在"
            add_group_error "assets"
            asset_error=true
        fi
    done <<< "$declared_paths"

    # 4c. 验证 pubspec.yaml 中的 assets 声明覆盖了所有路径
    while IFS= read -r asset_path; do
        [[ -n "$asset_path" ]] || continue
        local covered=false
        for pubspec_dir in "${ASSETS_DECLARED_DIRS[@]}"; do
            if [[ "$asset_path" == "$pubspec_dir"* ]]; then
                covered=true
                break
            fi
        done
        if [[ $covered == false ]]; then
            print_error "$asset_path 未被 pubspec.yaml 的 assets 声明覆盖"
            add_group_error "assets"
            asset_error=true
        fi
    done <<< "$declared_paths"

    # 4d. 反查 Dart 源码中对 Assets.xxx 的引用，确认 gen 中有对应声明
    local used_asset_refs
    used_asset_refs=$(grep -rn "Assets\.\(img\|web\)\." "$app_dir/lib" --include="*.dart" --exclude-dir=gen 2>/dev/null | grep -v "assets.gen.dart" || true)

    if [[ -n "$used_asset_refs" ]]; then
        while IFS= read -r ref_line; do
            local ref_file=$(echo "$ref_line" | cut -d: -f1)
            local ref_lineno=$(echo "$ref_line" | cut -d: -f2)
            local ref_content=$(echo "$ref_line" | cut -d: -f3-)
            local asset_accessor=$(echo "$ref_content" | grep -oE 'Assets\.[a-zA-Z0-9_.]+' | head -1)
            if [[ -n "$asset_accessor" ]]; then
                if ! grep -q "$asset_accessor" "$assets_gen" 2>/dev/null; then
                    local rel="${ref_file#$app_dir/}"
                    print_error "$rel:$ref_lineno: $asset_accessor 在 assets.gen.dart 中不存在"
                    add_group_error "assets"
                    asset_error=true
                fi
            fi
        done <<< "$used_asset_refs"
    fi

    # 4e. 反查 Dart 源码中直接用 'assets/...' 字符串的引用
    local direct_asset_refs
    direct_asset_refs=$(grep -rn "'assets/" "$app_dir/lib" --include="*.dart" --exclude-dir=gen 2>/dev/null | grep -v "assets.gen.dart" | grep -v "// " || true)

    if [[ -n "$direct_asset_refs" ]]; then
        while IFS= read -r ref_line; do
            local ref_file=$(echo "$ref_line" | cut -d: -f1)
            local ref_lineno=$(echo "$ref_line" | cut -d: -f2)
            local ref_content=$(echo "$ref_line" | cut -d: -f3-)
            local asset_str=$(echo "$ref_content" | grep -oE "'assets/[^']+'" | head -1 | tr -d "'")
            if [[ -n "$asset_str" ]]; then
                # 检查是否在白名单中
                local in_whitelist=false
                for allowed in "${ASSETS_ALLOWED_STRINGS[@]}"; do
                    if [[ "$asset_str" == "$allowed" ]]; then
                        in_whitelist=true
                        break
                    fi
                done

                if [[ $in_whitelist == false ]]; then
                    if [[ ! -f "$app_dir/$asset_str" ]]; then
                        local rel="${ref_file#$app_dir/}"
                        print_error "$rel:$ref_lineno: 直接引用 '$asset_str' 文件不存在"
                        add_group_error "assets"
                        asset_error=true
                    else
                        local rel="${ref_file#$app_dir/}"
                        print_warning "$rel:$ref_lineno: 使用字符串 '$asset_str' 而非 Assets.xxx"
                        add_group_warning "assets"
                    fi
                fi
            fi
        done <<< "$direct_asset_refs"
    fi

    if [[ $asset_error == true ]]; then
        set_group_fix "assets" "cd app && dart run build_runner build --delete-conflicting-outputs"
        print_fix_group "cd app && dart run build_runner build --delete-conflicting-outputs"
    else
        print_success "所有资源引用有效"
    fi
}

# ---------------------------------------------------------------------------
# 5. Deprecated Provider/Import — 按配置白名单精确拦截
# ---------------------------------------------------------------------------
check_deprecated() {
    local module=$1
    local dir=$2

    print_subsection "废弃 Import/API - $module"

    local pkg_dir="$PROJECT_ROOT/$dir"
    local has_error=false

    local error_count=0

    # 扫描 import 语句（从配置读取）
    for banned_import in "${BANNED_IMPORTS[@]}"; do
        local matches
        matches=$(grep -rn "$banned_import" "$pkg_dir/lib" --include="*.dart" 2>/dev/null || true)
        if [[ -n "$matches" ]]; then
            has_error=true
            while IFS= read -r match; do
                print_error "$match"
                ((error_count++))
            done <<< "$matches"
        fi
    done

    # 扫描废弃模式（从配置读取）
    for banned_pattern in "${BANNED_PATTERNS[@]}"; do
        local matches
        matches=$(grep -rn "$banned_pattern" "$pkg_dir/lib" --include="*.dart" --exclude-dir=gen 2>/dev/null || true)
        if [[ -n "$matches" ]]; then
            has_error=true
            while IFS= read -r match; do
                print_error "$match: 使用了废弃模式 $banned_pattern"
                ((error_count++))
            done <<< "$matches"
        fi
    done

    if [[ $error_count -gt 0 ]]; then
        for ((i=0; i<error_count; i++)); do
            add_group_error "deprecated"
        done
    fi

    if [[ $has_error == true ]]; then
        set_group_fix "deprecated" "将 provider/riverpod 代码迁移到 refena API (ref.read / ref.watch / ref.notifier)"
        print_fix_group "将 provider/riverpod 代码迁移到 refena API (ref.read / ref.watch / ref.notifier)"
    else
        print_success "未检测到废弃 Import/API 使用"
    fi
}

# ---------------------------------------------------------------------------
# 6. Platform API — 按配置白名单精确拦截
# ---------------------------------------------------------------------------
check_platform_api() {
    print_subsection "平台专属 API 误用"

    local app_dir="$PROJECT_ROOT/app"
    local has_warning=false
    local warning_count=0

    # 查找所有直接使用 Platform.isXxx 的文件（排除白名单）
    while IFS= read -r -d '' file; do
        local relative="${file#$app_dir/}"

        # 跳过白名单文件（从配置读取）
        local is_whitelisted=false
        for wl in "${PLATFORM_WHITELIST[@]}"; do
            if [[ "$relative" == "$wl" ]]; then
                is_whitelisted=true
                break
            fi
        done
        if [[ $is_whitelisted == true ]]; then
            continue
        fi

        local matches
        matches=$(grep -n "Platform\.is\(Android\|IOS\|MacOS\|Windows\|Linux\|Fuchsia\)" "$file" 2>/dev/null || true)

        if [[ -n "$matches" ]]; then
            # 检查是否使用 dart:io
            local uses_dart_io=false
            for io_pat in "${DART_IO_PATTERNS[@]}"; do
                if grep -q "$io_pat" "$file" 2>/dev/null; then
                    uses_dart_io=true
                    break
                fi
            done

            while IFS= read -r match; do
                local line_num=$(echo "$match" | cut -d: -f1)
                local line_content=$(echo "$match" | cut -d: -f2-)

                if [[ $uses_dart_io == true ]]; then
                    print_warning "$relative:$line_num: $line_content"
                    echo -e "    ${BLUE}ℹ️  此文件使用了 dart:io，Platform.isXxx 用于保护 IO 调用（可接受）${NC}"
                else
                    print_warning "$relative:$line_num: $line_content"
                    echo -e "    ${BLUE}建议: 迁移到 platform_check.dart 中的 checkPlatform() 等方法${NC}"
                fi
                ((warning_count++))
                has_warning=true
            done <<< "$matches"
        fi
    done < <(find "$app_dir/lib" -name "*.dart" ! -path "*/gen/*" ! -path "*/rust/*" -print0 2>/dev/null)

    if [[ $warning_count -gt 0 ]]; then
        for ((i=0; i<warning_count; i++)); do
            add_group_warning "platform"
        done
        set_group_fix "platform" "检查并使用 platform_check.dart 中的 checkPlatform() / checkPlatformIsDesktop() 等方法"
        print_fix_group "检查并使用 platform_check.dart 中的 checkPlatform() / checkPlatformIsDesktop() 等方法"
    elif [[ $has_warning == false ]]; then
        print_success "未检测到平台 API 误用"
    fi
}

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
print_summary() {
    print_section "检查结果汇总"

    echo ""
    if [[ $ERRORS -eq 0 && $WARNINGS -eq 0 ]]; then
        echo -e "${GREEN}🎉 所有检查通过！${NC}"
    else
        echo -e "${RED}❌ 发现 $ERRORS 个错误${NC}, ${YELLOW}$WARNINGS 个警告${NC}"
        echo ""
        if [[ ${#FAILED_GROUPS[@]} -gt 0 ]]; then
            echo "失败分组（按分组执行修复命令）:"
            for group in "${FAILED_GROUPS[@]}"; do
                local err_count="${GROUP_ERRORS[$group]:-0}"
                local warn_count="${GROUP_WARNINGS[$group]:-0}"
                echo -e "  ${RED}- $group ($err_count 错误, $warn_count 警告)${NC}"
                if [[ -n "${GROUP_FIX[$group]}" ]]; then
                    echo -e "    ${BLUE}修复: ${GROUP_FIX[$group]}${NC}"
                fi
            done
        fi
        if [[ ${#GROUP_WARNINGS[@]} -gt 0 ]]; then
            echo ""
            echo "警告分组:"
            for group in "${!GROUP_WARNINGS[@]}"; do
                if [[ -z "${GROUP_ERRORS[$group]}" ]]; then
                    local warn_count="${GROUP_WARNINGS[$group]}"
                    echo -e "  ${YELLOW}- $group ($warn_count 警告)${NC}"
                    if [[ -n "${GROUP_FIX[$group]}" ]]; then
                        echo -e "    ${BLUE}修复: ${GROUP_FIX[$group]}${NC}"
                    fi
                fi
            done
        fi
    fi

    echo ""
    echo "使用方式:"
    echo "  ./scripts/lint_check.sh                      # 运行所有检查"
    echo "  ./scripts/lint_check.sh --only analyzer,i18n # 只运行指定检查"
    echo "  ./scripts/lint_check.sh --skip-codegen       # 跳过代码生成检查"
    echo ""
    echo "代码生成 dev pipeline:"
    echo "  dart app/tool/dev.dart verify           # 验证代码生成状态"
    echo "  dart app/tool/dev.dart status           # 显示代码生成状态"
    echo "  dart app/tool/dev.dart generate         # 运行代码生成"
    echo "  dart app/tool/dev.dart clean            # 清理生成产物"
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
print_section "LocalSend 统一静态检查"
echo "项目根目录: $PROJECT_ROOT"
echo "配置文件: $LINT_CONFIG"

should_check "analyzer" && check_analyzer "app" "app" "flutter"
should_check "analyzer" && check_analyzer "common" "common" "dart"
should_check "codegen" && check_codegen
should_check "i18n" && check_i18n
should_check "assets" && check_assets
should_check "deprecated" && check_deprecated "app" "app"
should_check "deprecated" && check_deprecated "common" "common"
should_check "platform" && check_platform_api

print_summary

if [[ $ERRORS -gt 0 ]]; then
    exit 1
fi

exit 0
