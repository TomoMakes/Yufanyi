#!/bin/bash
# 发版前硬性门禁检查脚本（Pre-Release Gate）
# 用法：
#   scripts/pre-release-check.sh [版本号，如 0.1.6-beta] [可选：额外检查的发帖文案/宣传图目录]
# 任何一项检查不通过（退出码非 0），均不允许打包推送或发布 GitHub Release。

set -euo pipefail

SRC="$(cd "$(dirname "$0")/.." && pwd)"
TARGET_VERSION="${1:-}"
EXTRA_DOCS_DIR="${2:-}"
FAIL_COUNT=0

pass() { printf "  \033[32m[PASS]\033[0m %s\n" "$1"; }
warn() { printf "  \033[33m[WARN]\033[0m %s\n" "$1"; }
fail() { printf "  \033[31m[FAIL]\033[0m %s\n" "$1"; FAIL_COUNT=$((FAIL_COUNT + 1)); }

echo "============================================================"
echo "  预翻译 for Mac · 发版前硬性门禁检查"
echo "  仓库路径: $SRC"
echo "============================================================"

# ------------------------------------------------------------
# 1. 版本号与 CHANGELOG 一致性检查
# ------------------------------------------------------------
echo ""
echo "[1/5] 版本号与 CHANGELOG 一致性..."
VERSIONS=$(python3 - "$SRC/ScreenTranslate.xcodeproj/project.pbxproj" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
# 仅提取主 App target（PRODUCT_BUNDLE_IDENTIFIER = com.yufanyi.mac）的 MARKETING_VERSION
blocks = re.findall(r'buildSettings\s*=\s*\{([^}]*)\};', text, re.S)
vers = set()
for b in blocks:
    if 'PRODUCT_BUNDLE_IDENTIFIER = com.yufanyi.mac;' in b:
        m = re.search(r'MARKETING_VERSION = ([^;]+);', b)
        if m:
            vers.add(m.group(1).strip())
for v in sorted(vers):
    print(v)
PY
)
VERSION_LINES=$(echo "$VERSIONS" | grep -c . || true)

if [ "$VERSION_LINES" -ne 1 ]; then
  fail "主 App target 的 MARKETING_VERSION 缺失或不一致: $VERSIONS"
else
  CURRENT_VER="$VERSIONS"
  pass "project.pbxproj 版本号统一为: $CURRENT_VER"

  if [ -n "$TARGET_VERSION" ]; then
    CLEAN_TARGET="${TARGET_VERSION#v}"
    BASE_TARGET="${CLEAN_TARGET%%-*}"
    if [ "$CURRENT_VER" != "$BASE_TARGET" ]; then
      fail "目标版本号 ($TARGET_VERSION -> $BASE_TARGET) 与 project.pbxproj ($CURRENT_VER) 不一致"
    else
      pass "目标版本号与 project.pbxproj 一致 ($BASE_TARGET)"
    fi
  fi

  if grep -qE "^### \[${CURRENT_VER}" "$SRC/CHANGELOG.md"; then
    pass "CHANGELOG.md 已包含 [$CURRENT_VER] 更新记录"
  else
    fail "CHANGELOG.md 缺少 ### [$CURRENT_VER...] 章节，请先补齐更新记录"
  fi
fi

# ------------------------------------------------------------
# 2. 高危 Swift 崩溃写法静态扫描
# ------------------------------------------------------------
echo ""
echo "[2/5] 高危 Swift 崩溃写法静态扫描..."

# 2a. 跨字符串索引切片检测（如 a[b.endIndex...] / a[b.startIndex...]）
CROSS_SLICE=$(python3 - "$SRC/ScreenTranslate" <<'PY'
import os, re, sys
root = sys.argv[1]
pattern = re.compile(r'\b([A-Za-z_][A-Za-z0-9_]*)\s*\[\s*([A-Za-z_][A-Za-z0-9_]*)\.(startIndex|endIndex)\b')
hits = []
for dirpath, _, filenames in os.walk(root):
    for fn in filenames:
        if not fn.endswith(".swift"):
            continue
        fp = os.path.join(dirpath, fn)
        with open(fp, encoding="utf-8", errors="ignore") as f:
            for idx, line in enumerate(f, 1):
                stripped = line.strip()
                if stripped.startswith("//"):
                    continue
                for m in pattern.finditer(line):
                    v1, v2 = m.group(1), m.group(2)
                    if v1 != v2:
                        hits.append(f"{os.path.relpath(fp, root)}:{idx}: {stripped}")
print("\n".join(hits))
PY
)
if [ -n "$CROSS_SLICE" ]; then
  fail "检测到疑似跨字符串索引切片（可能触发运行时崩溃）："
  echo "$CROSS_SLICE" | sed 's/^/        /'
else
  pass "未发现跨字符串 startIndex/endIndex 切片"
fi

# 2b. 检查生产代码中是否意外引入 fatalError / preconditionFailure（豁免 AppKit 标准 init?(coder:) 样板）
FATAL_HITS=$(grep -rnE '\b(fatalError|preconditionFailure)\s*\(' "$SRC/ScreenTranslate" --include='*.swift' \
  | grep -v 'init?(coder:' || true)
if [ -n "$FATAL_HITS" ]; then
  fail "生产代码中发现 fatalError / preconditionFailure："
  echo "$FATAL_HITS" | sed 's/^/        /'
else
  pass "生产代码中无高危 fatalError / preconditionFailure"
fi

# 2c. 检查 `1...*.count` 闭区间循环（容易在空集合时触发 1...0 越界崩溃）
CLOSED_RANGE_HITS=$(python3 - "$SRC/ScreenTranslate" <<'PY'
import os, re, sys
root = sys.argv[1]
pattern = re.compile(r'\b1\.\.\.[A-Za-z_][A-Za-z0-9_.]*\.count\b')
hits = []
for dirpath, _, filenames in os.walk(root):
    for fn in filenames:
        if not fn.endswith(".swift"):
            continue
        fp = os.path.join(dirpath, fn)
        with open(fp, encoding="utf-8", errors="ignore") as f:
            lines = f.readlines()
        for idx, line in enumerate(lines, 1):
            stripped = line.strip()
            if stripped.startswith("//"):
                continue
            if pattern.search(line):
                # 检查前 10 行内是否有 isEmpty / count > 0 / count >= 1 / min(...count...) >= N 保护
                context = "".join(lines[max(0, idx - 11):idx - 1])
                if not re.search(r'isEmpty|count\s*(>|>=)\s*[1-9]|count\s*==\s*0|min\([^)]*count[^)]*\)\s*(>|>=)\s*[1-9]', context):
                    hits.append(f"{os.path.relpath(fp, root)}:{idx}: {stripped}")
print("\n".join(hits))
PY
)
if [ -n "$CLOSED_RANGE_HITS" ]; then
  fail "检测到未就近判空的 1...*.count 闭区间（空集合会触发 1...0 崩溃）："
  echo "$CLOSED_RANGE_HITS" | sed 's/^/        /'
else
  pass "所有 1...*.count 闭区间均有就近判空保护"
fi

# ------------------------------------------------------------
# 3. 对外物料与源码敏感词合规扫描
# ------------------------------------------------------------
echo ""
echo "[3/5] 敏感词合规扫描..."
DOC_TARGETS=("$SRC/CHANGELOG.md" "$SRC/README.md" "$SRC/guide")
if [ -n "$EXTRA_DOCS_DIR" ] && [ -e "$EXTRA_DOCS_DIR" ]; then
  DOC_TARGETS+=("$EXTRA_DOCS_DIR")
fi

# 对外文档与宣传文案严查全套禁提词
DOC_SENSITIVE_PATTERN='模拟器|模擬器|Ryujinx|ryujinx|V-Sync|VSync|底部状态浮条|底部狀態浮條|FPS'
DOC_HITS=$(grep -rnE "$DOC_SENSITIVE_PATTERN" "${DOC_TARGETS[@]}" 2>/dev/null || true)

# 源码仅查中文禁提词与特定名称（不误伤过滤逻辑内部小写英文 token）
SRC_SENSITIVE_PATTERN='模拟器|模擬器|Ryujinx|ryujinx|底部状态浮条|底部狀態浮條'
SRC_HITS=$(grep -rnE "$SRC_SENSITIVE_PATTERN" "$SRC/ScreenTranslate" --include='*.swift' 2>/dev/null || true)

if [ -n "$DOC_HITS" ] || [ -n "$SRC_HITS" ]; then
  fail "检测到对外禁提词（请立即清理）："
  [ -n "$DOC_HITS" ] && echo "$DOC_HITS" | sed 's/^/        /'
  [ -n "$SRC_HITS" ] && echo "$SRC_HITS" | sed 's/^/        /'
else
  pass "源码、CHANGELOG、README、使用说明及附加物料均未检出禁提词"
fi

# ------------------------------------------------------------
# 4. 全量单元测试（含防崩溃脏数据测试集；跳过 UI 测试避免无签名 Runner 弹窗）
# ------------------------------------------------------------
echo ""
echo "[4/5] 运行全量单元测试 (xcodebuild test -only-testing:ScreenTranslateTests)..."
TEST_LOG="$SRC/build/pre-release-test.log"
TEST_DERIVED="$SRC/build/test-derived"
mkdir -p "$SRC/build"
if xcodebuild test \
  -project "$SRC/ScreenTranslate.xcodeproj" \
  -scheme ScreenTranslate \
  -derivedDataPath "$TEST_DERIVED" \
  -destination 'platform=macOS' \
  -only-testing:ScreenTranslateTests \
  CODE_SIGNING_ALLOWED=NO \
  > "$TEST_LOG" 2>&1; then
  TEST_SUMMARY=$(grep -E "Test run with [0-9]+ tests|Executed [0-9]+ tests" "$TEST_LOG" | tail -n 3 || true)
  pass "全量单元测试通过"
  if [ -n "$TEST_SUMMARY" ]; then
    echo "$TEST_SUMMARY" | sed 's/^/        /'
  fi
else
  fail "单元测试失败！请查看日志：$TEST_LOG"
  tail -n 30 "$TEST_LOG" | sed 's/^/        /'
fi

# ------------------------------------------------------------
# 5. 检查本机近 24 小时崩溃日志
# ------------------------------------------------------------
echo ""
echo "[5/5] 检查本机近 24 小时 ScreenTranslate 崩溃日志..."
CRASH_DIR="$HOME/Library/Logs/DiagnosticReports"
if [ -d "$CRASH_DIR" ]; then
  RECENT_CRASHES=$(find "$CRASH_DIR" -maxdepth 2 -name "ScreenTranslate*.ips" -mtime -1 2>/dev/null || true)
  if [ -n "$RECENT_CRASHES" ]; then
    fail "检测到近 24 小时内存在 ScreenTranslate 崩溃日志，请先排查根因："
    echo "$RECENT_CRASHES" | sed 's/^/        /'
  else
    pass "近 24 小时无 ScreenTranslate 崩溃日志"
  fi
else
  pass "本机无 DiagnosticReports 崩溃日志目录"
fi

# ------------------------------------------------------------
# 汇总结果
# ------------------------------------------------------------
echo ""
echo "============================================================"
if [ "$FAIL_COUNT" -eq 0 ]; then
  printf "  \033[32m全部门禁检查通过！可以继续实机冒烟测试与打包发版。\033[0m\n"
  echo "============================================================"
  exit 0
else
  printf "  \033[31m共有 %d 项门禁检查未通过，禁止打包或发布！\033[0m\n" "$FAIL_COUNT"
  echo "============================================================"
  exit 1
fi
