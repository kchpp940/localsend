#!/usr/bin/env bash
# TransferError 重构后生成 mappers 的校验脚本
# 用途：确保所有修改的模型文件都能正确生成 mappers

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
APP_DIR="$PROJECT_ROOT/app"

cd "$APP_DIR"

echo "========================================"
echo "  TransferError Mapper 生成校验脚本"
echo "========================================"
echo ""

# 检查 flutter 是否可用
if ! command -v flutter &> /dev/null; then
    echo "❌ 错误: 未找到 flutter 命令"
    echo "   请先安装 Flutter SDK"
    exit 1
fi

echo "✅ Flutter 已安装: $(flutter --version | head -n 1)"
echo ""

# 检查需要生成 mapper 的文件
echo "检查需要生成 mapper 的模型文件:"
REQUIRED_FILES=(
  "lib/model/transfer_error.dart"
  "lib/model/state/send/sending_file.dart"
  "lib/model/state/server/receiving_file.dart"
  "lib/model/state/send/send_session_state.dart"
)

for file in "${REQUIRED_FILES[@]}"; do
  if [ -f "$file" ]; then
    echo "  ✅ $file 存在"
  else
    echo "  ❌ $file 不存在"
    exit 1
  fi
done
echo ""

# 检查是否有 part 声明
echo "检查 part 声明:"
for file in "${REQUIRED_FILES[@]}"; do
  mapper_file="${file%.dart}.mapper.dart"
  if grep -q "part '$(basename "$mapper_file")'" "$file"; then
    echo "  ✅ $file 有正确的 part 声明"
  else
    echo "  ❌ $file 缺少 part 声明: part '$(basename "$mapper_file")'"
    exit 1
  fi
done
echo ""

# 运行 build_runner
echo "========================================"
echo "  运行 build_runner build"
echo "========================================"
echo ""

# 先清理
echo "步骤 1/3: 清理旧的构建缓存..."
flutter pub run build_runner clean
echo ""

# 构建
echo "步骤 2/3: 生成 mappers..."
if flutter pub run build_runner build --delete-conflicting-outputs; then
    echo ""
    echo "✅ build_runner 执行成功"
else
    echo ""
    echo "❌ build_runner 执行失败"
    exit 1
fi
echo ""

# 验证生成的文件
echo "步骤 3/3: 验证生成的 mapper 文件..."
GENERATED_FILES=(
  "lib/model/transfer_error.mapper.dart"
  "lib/model/state/send/sending_file.mapper.dart"
  "lib/model/state/server/receiving_file.mapper.dart"
  "lib/model/state/send/send_session_state.mapper.dart"
)

ALL_OK=true
for file in "${GENERATED_FILES[@]}"; do
  if [ -f "$file" ]; then
    echo "  ✅ $file 已生成"
    # 检查是否有 error 字段而不是 errorMessage
    if grep -q "_\$error\|TransferError" "$file" && ! grep -q "errorMessage" "$file"; then
      echo "     ✔ 使用 TransferError? error 字段"
    else
      echo "     ⚠  字段检查不通过（可能是旧的 errorMessage 字段）"
      ALL_OK=false
    fi
  else
    echo "  ❌ $file 未生成"
    ALL_OK=false
  fi
done
echo ""

if [ "$ALL_OK" = true ]; then
  echo "========================================"
  echo "  ✅ 所有校验通过！"
  echo "========================================"
  echo ""
  echo "生成的文件:"
  for file in "${GENERATED_FILES[@]}"; do
    echo "  - $file"
  done
  exit 0
else
  echo "========================================"
  echo "  ❌ 部分校验失败"
  echo "========================================"
  exit 1
fi
