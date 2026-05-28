#!/usr/bin/env bash
# =============================================================================
# check_old_selection_actions.sh
#
# 检查是否有代码违规使用了已弃用的旧 Selection Action 名称。
# 应该使用新的 Pipeline 相关符号。
#
# 用法: ./scripts/check_old_selection_actions.sh [--fix]
# =============================================================================

set -euo pipefail

# 根目录（脚本所在目录的上一级）
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

# 旧符号列表（允许存在的文件）
ALLOWED_FILE="app/lib/provider/selection/selected_sending_files_provider.dart"

# 不允许出现的旧符号正则（除了迁移 stub 本身，所有其他文件）
OLD_SYMBOLS=(
  "selectedSendingFilesProvider"
  "AddMessageAction"
  "AddBinaryAction"
  "AddFilesAction"
  "AddDirectoryAction"
  "AddAndroidDirectoryAction"
  "AddSelectionInputAction"
  "RemoveSelectedFileAction"
  "UpdateMessageAction"
  "ClearSelectionAction"
  "LoadSelectionFromArgsAction"
  "SelectionInputPipeline\.process"
  "SelectionInputPipeline\."
)

echo "============================================="
echo "Checking for deprecated Selection Action usage..."
echo "============================================="

# 构建 grep 模式
PATTERN=""
for SYMBOL in "${OLD_SYMBOLS[@]}"; do
  if [ -n "$PATTERN" ]; then
    PATTERN+="|"
  fi
  PATTERN+="${SYMBOL}"
done

# 搜索（排除迁移 stub 本身）
FOUND=$(grep -rInw \
  --include="*.dart" \
  --exclude-dir=".dart_tool" \
  --exclude-dir="build" \
  --exclude-dir="target" \
  --exclude-dir="node_modules" \
  --exclude="${ALLOWED_FILE}" \
  -E "${PATTERN}" \
  app/ || true)

if [ -n "${FOUND}" ]; then
  echo ""
  echo "❌ 发现违规使用旧 Selection Action："
  echo "============================================="
  echo "${FOUND}"
  echo "============================================="
  echo ""
  echo "请使用新的 Pipeline 相关符号："
  echo "  selectedSendingFilesProvider -> selectionPipelineProvider"
  echo "  AddMessageAction            -> PipelineAddAction + RawTextInput"
  echo "  AddBinaryAction             -> PipelineAddAction + RawBinaryInput"
  echo "  AddFilesAction<T>            -> PipelineAddAction + Raw*Input"
  echo "  AddDirectoryAction          -> PipelineAddAction + RawDirectoryInput"
  echo "  AddAndroidDirectoryAction  -> PipelineAddAction + RawAndroidDirectoryInput"
  echo "  AddSelectionInputAction    -> PipelineAddAction"
  echo "  RemoveSelectedFileAction  -> PipelineRemoveAction"
  echo "  UpdateMessageAction       -> PipelineUpdateMessageAction"
  echo "  ClearSelectionAction      -> PipelineClearAction"
  echo "  LoadSelectionFromArgsAction -> PipelineLoadFromArgsAction"
  echo "  SelectionInputPipeline.process -> processSelectionInputs (top-level fn)"
  echo ""
  exit 1
else
  echo "✅ 所有代码都在使用新的 Pipeline 相关符号。"
  exit 0
fi
