#!/usr/bin/env python3
"""Build Matrix Query Tool

Single source of truth for all build configuration queries.
Reads build_matrix.yaml via PyYAML and returns structured data
for preflight.sh and CI workflows.

Usage:
  python3 matrix_query.py <command> [options]

Commands:
  get-targets <platform>          List all targets for a platform
  get-required-files <platform> <target>
  get-required-dirs <platform> <target>
  get-required-envs <platform> <target> [--ci]
  get-required-content <platform> <target>
  get-version-sync <platform>
  get-tray-icons
  get-build-script <platform> <target>
  get-ci-matrix [--workflow <name>]
  validate-path <path>            Check if a file exists relative to root
  get-pubspec-version             Get version from pubspec.yaml
  parse-version <file> <pattern>  Extract version from file using regex
  file-contains <file> <text>     Check if file contains text (exit 0=yes, 1=no)
  dump-schema <platform> <schema_name>
  check-preflight-in-scripts       Verify all build scripts exist and call preflight
"""

import sys
import os
import re
import json
from pathlib import Path

try:
    import yaml
except ImportError:
    import subprocess
    _pip = sys.executable.replace("python3", "pip3").replace("python", "pip")
    if not os.path.exists(_pip):
        _pip = sys.executable + " -m pip"
    print(f"PyYAML not found, installing via {_pip}...", file=sys.stderr)
    try:
        subprocess.check_call(
            f"{_pip} install pyyaml",
            shell=True,
            stdout=sys.stderr,
            stderr=sys.stderr,
        )
        import yaml
    except Exception as e:
        print(
            f"FATAL: Failed to install PyYAML automatically. "
            f"Please run: pip3 install pyyaml\nError: {e}",
            file=sys.stderr,
        )
        sys.exit(2)

SCRIPT_DIR = Path(__file__).resolve().parent
ROOT_DIR = SCRIPT_DIR.parent
MATRIX_PATH = SCRIPT_DIR / "build_matrix.yaml"

_cache = None


def load_matrix():
    global _cache
    if _cache is not None:
        return _cache
    with open(MATRIX_PATH, 'r') as f:
        _cache = yaml.safe_load(f)
    return _cache


def get_pubspec_version():
    pubspec = ROOT_DIR / "app" / "pubspec.yaml"
    if not pubspec.exists():
        return None
    content = pubspec.read_text()
    match = re.search(r'^version:\s*(\d+\.\d+\.\d+)', content, re.MULTILINE)
    return match.group(1) if match else None


def _get_platform(platform):
    m = load_matrix()
    return m.get('platforms', {}).get(platform, {})


def _get_target(platform, target):
    plat = _get_platform(platform)
    return plat.get('targets', {}).get(target, {})


def _get_schema(platform, schema_name):
    plat = _get_platform(platform)
    return plat.get('schemas', {}).get(schema_name, {})


def cmd_get_targets(platform):
    plat = _get_platform(platform)
    for name, cfg in plat.get('targets', {}).items():
        desc = cfg.get('description', '')
        print(f"{name}|{desc}")


def cmd_get_required_files(platform, target):
    t = _get_target(platform, target)
    for item in t.get('required_files', []):
        path = item.get('path', '')
        desc = item.get('description', '')
        print(f"{path}|{desc}")


def cmd_get_required_dirs(platform, target):
    t = _get_target(platform, target)
    for item in t.get('required_dirs', []):
        path = item.get('path', '')
        desc = item.get('description', '')
        print(f"{path}|{desc}")


def cmd_get_required_envs(platform, target, ci=False):
    t = _get_target(platform, target)
    for item in t.get('required_envs', []):
        name = item.get('name', '')
        desc = item.get('description', '')
        ci_only = str(item.get('ci_only', 'false')).lower() == 'true'
        if ci or not ci_only:
            print(f"{name}|{desc}")


def _emit_schema_items(schema_name, schema_data):
    file_path = schema_data.get('file', '')
    if file_path:
        print(f"  FILE|{file_path}")

    if 'required_content' in schema_data:
        for item in schema_data['required_content']:
            if isinstance(item, dict) and 'any_of' in item:
                print(f"  ANY_OF|{'||'.join(item['any_of'])}")
            else:
                print(f"  KEY|{item}")

    if 'required_keys' in schema_data:
        for item in schema_data['required_keys']:
            if isinstance(item, dict) and 'any_of' in item:
                print(f"  ANY_OF|{'||'.join(item['any_of'])}")
            else:
                print(f"  KEY|{item}")

    if 'required_fields' in schema_data:
        for item in schema_data['required_fields']:
            if isinstance(item, dict):
                if 'any_of' in item:
                    print(f"  ANY_OF|{'||'.join(item['any_of'])}")
                else:
                    for k in item:
                        print(f"  FIELD|{k}")
            else:
                if ':' in item:
                    field_name = item.split(':', 1)[0].strip()
                    print(f"  FIELD|{field_name}")
                else:
                    print(f"  KEY|{item}")

    if 'required_dependencies' in schema_data:
        for item in schema_data['required_dependencies']:
            if isinstance(item, dict) and 'any_of' in item:
                print(f"  ANY_OF|{'||'.join(item['any_of'])}")
            else:
                print(f"  KEY|{item}")

    if 'required_categories' in schema_data:
        for item in schema_data['required_categories']:
            print(f"  KEY|{item}")


def _emit_entitlements_schema(schema_name, schema_data):
    items = schema_data
    if not isinstance(items, list):
        return
    for entry in items:
        file_path = entry.get('file', '')
        severity = entry.get('severity', 'error')
        required_keys = entry.get('required_keys', [])
        print(f"SCHEMA|{schema_name}|{len(required_keys)} keys")
        print(f"  FILE|{file_path}")
        print(f"  SEVERITY|{severity}")
        for key in required_keys:
            if isinstance(key, dict) and 'any_of' in key:
                print(f"  ANY_OF|{'||'.join(key['any_of'])}")
            else:
                print(f"  KEY|{key}")


def _emit_icon_sizes_schema(schema_name, schema_data):
    sizes = schema_data.get('sizes', [])
    path_pattern = schema_data.get('path_pattern', '')
    print(f"SCHEMA|{schema_name}|{len(sizes)} sizes")
    print(f"  PATTERN|{path_pattern}")
    for size in sizes:
        print(f"  SIZE|{size}")


def _emit_msix_images(target_data):
    msix_images = target_data.get('msix_images')
    if not msix_images:
        return
    types = msix_images.get('types', [])
    scales = msix_images.get('scales', [])
    path_pattern = msix_images.get('path_pattern', '')
    print(f"MSIX_IMAGES|{len(types)} types x {len(scales)} scales")
    print(f"  PATTERN|{path_pattern}")
    for t in types:
        print(f"  TYPE|{t}")
    for s in scales:
        print(f"  SCALE|{s}")


def cmd_get_required_content(platform, target):
    t = _get_target(platform, target)
    plat = _get_platform(platform)
    schemas = plat.get('schemas', {})

    for check in t.get('required_content_checks', []):
        if isinstance(check, dict):
            if 'schema' in check:
                schema_name = check['schema']
                schema_data = schemas.get(schema_name, {})
                if isinstance(schema_data, list):
                    _emit_entitlements_schema(schema_name, schema_data)
                elif 'sizes' in schema_data:
                    _emit_icon_sizes_schema(schema_name, schema_data)
                else:
                    line_count = len(str(schema_data))
                    print(f"SCHEMA|{schema_name}|{line_count}")
                    _emit_schema_items(schema_name, schema_data)
            elif 'file' in check:
                file_path = check.get('file', '')
                desc = check.get('description', '')
                req_content = check.get('required_content', [])
                schema_ref = check.get('schema', '')
                if schema_ref:
                    schema_data = schemas.get(schema_ref, {})
                    print(f"SCHEMA|{schema_ref}|ref")
                    print(f"  FILE|{file_path}")
                    _emit_schema_items(schema_ref, schema_data)
                elif req_content:
                    for content in req_content:
                        if isinstance(content, dict) and 'any_of' in content:
                            print(f"FILE|{file_path}|{desc}|ANY_OF||{'||'.join(content['any_of'])}")
                        else:
                            print(f"FILE|{file_path}|{desc}|{content}")
                else:
                    print(f"FILE|{file_path}|{desc}|")
        elif isinstance(check, str):
            schema_data = schemas.get(check, {})
            if isinstance(schema_data, list):
                _emit_entitlements_schema(check, schema_data)
            elif 'sizes' in schema_data:
                _emit_icon_sizes_schema(check, schema_data)
            else:
                line_count = len(str(schema_data))
                print(f"SCHEMA|{check}|{line_count}")
                _emit_schema_items(check, schema_data)

    _emit_msix_images(t)


def cmd_get_version_sync(platform):
    plat = _get_platform(platform)
    for item in plat.get('version_sync', []):
        target = item.get('target', '')
        file = item.get('file', '')
        pattern = item.get('extract_pattern', '')
        print(f"{target}|{file}|{pattern}")


def cmd_get_tray_icons():
    m = load_matrix()
    for name, data in m.get('tray_icons', {}).items():
        path = data.get('path', '')
        desc = data.get('description', '')
        print(f"{name}|{path}|{desc}")


def cmd_get_build_script(platform, target):
    t = _get_target(platform, target)
    script = t.get('build_script')
    if script:
        print(script)
    else:
        print('null')


def cmd_get_ci_matrix(workflow=None):
    m = load_matrix()
    ci = m.get('ci_matrix', {})
    if workflow:
        ci = {workflow: ci.get(workflow, {})}
    print(json.dumps(ci, indent=2))


def cmd_validate_path(path):
    full_path = ROOT_DIR / path
    if full_path.exists():
        print("EXISTS")
        sys.exit(0)
    else:
        print("MISSING")
        sys.exit(1)


def cmd_parse_version(file_path, pattern):
    full_path = ROOT_DIR / file_path
    if not full_path.exists():
        print("FILE_NOT_FOUND")
        sys.exit(1)
    content = full_path.read_text()
    match = re.search(pattern, content)
    if match:
        print(match.group(1))
        sys.exit(0)
    else:
        print("NOT_FOUND")
        sys.exit(1)


def cmd_file_contains(file_path, text):
    full_path = ROOT_DIR / file_path
    if not full_path.exists():
        sys.exit(1)
    content = full_path.read_text()
    if text in content:
        sys.exit(0)
    else:
        sys.exit(1)


def cmd_dump_schema(platform, schema_name):
    plat = _get_platform(platform)
    schema_data = plat.get('schemas', {}).get(schema_name, {})
    print(json.dumps(schema_data, indent=2))


def cmd_check_preflight_in_scripts():
    m = load_matrix()
    platforms = m.get('platforms', {})
    errors = []

    for plat_name, plat_data in platforms.items():
        targets = plat_data.get('targets', {})
        for tgt_name, tgt_data in targets.items():
            script = tgt_data.get('build_script', '')
            if not script:
                continue

            script_path = ROOT_DIR / script
            if not script_path.exists():
                errors.append(f"MISSING_SCRIPT|{plat_name}|{tgt_name}|{script}")
                continue

            content = script_path.read_text()
            prefight_call = f"preflight.sh\" {plat_name} {tgt_name}"
            prefight_call_alt = f"preflight.sh {plat_name} {tgt_name}"

            found = (
                f"{plat_name} {tgt_name}" in content
                and "preflight" in content.lower()
            )

            if not found:
                errors.append(f"NO_PREFLIGHT_CALL|{plat_name}|{tgt_name}|{script}")

    if errors:
        for err in errors:
            parts = err.split('|')
            err_type = parts[0]
            p, t, s = parts[1], parts[2], parts[3]
            if err_type == 'MISSING_SCRIPT':
                print(f"MISSING|{p}|{t}|{s}")
            else:
                print(f"NO_CALL|{p}|{t}|{s}")
        sys.exit(1)
    else:
        total = sum(len(plat_data.get('targets', {})) for plat_data in platforms.values())
        print(f"OK|{total} scripts verified")
        sys.exit(0)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)

    command = sys.argv[1]

    try:
        if command == 'get-targets' and len(sys.argv) >= 3:
            cmd_get_targets(sys.argv[2])
        elif command == 'get-required-files' and len(sys.argv) >= 4:
            cmd_get_required_files(sys.argv[2], sys.argv[3])
        elif command == 'get-required-dirs' and len(sys.argv) >= 4:
            cmd_get_required_dirs(sys.argv[2], sys.argv[3])
        elif command == 'get-required-envs' and len(sys.argv) >= 4:
            ci = '--ci' in sys.argv
            cmd_get_required_envs(sys.argv[2], sys.argv[3], ci)
        elif command == 'get-required-content' and len(sys.argv) >= 4:
            cmd_get_required_content(sys.argv[2], sys.argv[3])
        elif command == 'get-version-sync' and len(sys.argv) >= 3:
            cmd_get_version_sync(sys.argv[2])
        elif command == 'get-tray-icons':
            cmd_get_tray_icons()
        elif command == 'get-build-script' and len(sys.argv) >= 4:
            cmd_get_build_script(sys.argv[2], sys.argv[3])
        elif command == 'get-ci-matrix':
            workflow = sys.argv[sys.argv.index('--workflow') + 1] if '--workflow' in sys.argv else None
            cmd_get_ci_matrix(workflow)
        elif command == 'validate-path' and len(sys.argv) >= 3:
            cmd_validate_path(sys.argv[2])
        elif command == 'get-pubspec-version':
            v = get_pubspec_version()
            if v:
                print(v)
            else:
                sys.exit(1)
        elif command == 'parse-version' and len(sys.argv) >= 4:
            cmd_parse_version(sys.argv[2], sys.argv[3])
        elif command == 'file-contains' and len(sys.argv) >= 4:
            cmd_file_contains(sys.argv[2], sys.argv[3])
        elif command == 'dump-schema' and len(sys.argv) >= 4:
            cmd_dump_schema(sys.argv[2], sys.argv[3])
        elif command == 'check-preflight-in-scripts':
            cmd_check_preflight_in_scripts()
        elif command == '--help' or command == '-h':
            print(__doc__)
        else:
            print(f"Unknown command: {command}", file=sys.stderr)
            print(__doc__, file=sys.stderr)
            sys.exit(1)
    except Exception as e:
        print(f"ERROR: {e}", file=sys.stderr)
        import traceback
        traceback.print_exc()
        sys.exit(1)


if __name__ == '__main__':
    main()
