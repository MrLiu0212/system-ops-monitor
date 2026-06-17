#!/bin/bash
# ============================================================
# 脚本名称：cleanup.sh
# 功能说明：自动清理过期文件
#           - logs/     巡检日志、cron日志、告警日志
#           - docs/     日报文件、Python统计报告
#           清理策略：超过指定天数的文件自动删除
# 对应任务：运维工具脚本
# 使用方法：bash cleanup.sh           （使用默认保留天数）
#           bash cleanup.sh 7        （只保留最近7天）
# 建议配置：每天凌晨2点自动执行
# ============================================================

# ══════════════════════════════════════════════════════════════
# 【第一部分】配置区
# ══════════════════════════════════════════════════════════════

RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
NC='\033[0m'

# ── 保留天数配置
# 命令行传参优先，否则用默认值
LOG_KEEP_DAYS=${1:-30}      # 日志保留天数，默认30天
REPORT_KEEP_DAYS=${1:-90}   # 报告保留天数，默认90天

# ── 路径配置
BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG_DIR="$BASE_DIR/logs"
REPORT_DIR="$BASE_DIR/docs"

# ── 清理记录文件（记录每次清理了什么）
CLEANUP_LOG="$LOG_DIR/cleanup_$(date +%Y%m%d).log"
NOW=$(date '+%Y-%m-%d %H:%M:%S')

# ══════════════════════════════════════════════════════════════
# 【第二部分】工具函数
# ══════════════════════════════════════════════════════════════

# ── 写清理日志
log() {
    local msg="$1"
    mkdir -p "$LOG_DIR"
    echo "[${NOW}] ${msg}" >> "$CLEANUP_LOG"
    echo -e "${msg}"
}

# ── 统计目录大小（清理前后对比用）
dir_size() {
    local dir="$1"
    du -sh "$dir" 2>/dev/null | awk '{print $1}'
}

# ── 统计目录文件数量
dir_count() {
    local dir="$1"
    local pattern="$2"
    find "$dir" -maxdepth 1 -name "$pattern" 2>/dev/null | wc -l
}

# ══════════════════════════════════════════════════════════════
# 【第三部分】清理函数
# ══════════════════════════════════════════════════════════════

# ── 清理巡检日志（check_YYYYMMDD.log）
cleanup_check_logs() {
    echo -e "${CYAN}▶ 清理巡检日志（保留近 ${LOG_KEEP_DAYS} 天）${NC}"

    local before_size before_count deleted=0

    # 清理前统计
    before_size=$(dir_size "$LOG_DIR")
    before_count=$(dir_count "$LOG_DIR" "check_*.log")

    # find 找到超过 LOG_KEEP_DAYS 天的 check_*.log 文件并删除
    # -mtime +N 表示修改时间超过N天
    while IFS= read -r file; do
        echo -e "  ${YELLOW}删除：$(basename "$file")${NC}"
        log "删除巡检日志：$file"
        rm -f "$file"
        ((deleted++))
    done < <(find "$LOG_DIR" -maxdepth 1 -name "check_*.log" \
             -mtime "+${LOG_KEEP_DAYS}" 2>/dev/null)

    if [ "$deleted" -eq 0 ]; then
        echo -e "  ${GREEN}无需清理（共 ${before_count} 个文件，均在 ${LOG_KEEP_DAYS} 天内）${NC}"
    else
        echo -e "  ${GREEN}已删除 ${deleted} 个文件${NC}"
        log "巡检日志清理完成：删除 ${deleted} 个"
    fi
}

# ── 清理告警日志（alert_YYYYMMDD.log）
cleanup_alert_logs() {
    echo -e "${CYAN}▶ 清理告警日志（保留近 ${LOG_KEEP_DAYS} 天）${NC}"

    local deleted=0
    while IFS= read -r file; do
        echo -e "  ${YELLOW}删除：$(basename "$file")${NC}"
        log "删除告警日志：$file"
        rm -f "$file"
        ((deleted++))
    done < <(find "$LOG_DIR" -maxdepth 1 -name "alert_*.log" \
             -mtime "+${LOG_KEEP_DAYS}" 2>/dev/null)

    if [ "$deleted" -eq 0 ]; then
        echo -e "  ${GREEN}无需清理${NC}"
    else
        echo -e "  ${GREEN}已删除 ${deleted} 个文件${NC}"
    fi
}

# ── 清理 cron 运行日志（cron.log 只保留最近500行）
cleanup_cron_log() {
    echo -e "${CYAN}▶ 精简 cron.log（只保留最新 500 行）${NC}"

    local cron_log="$LOG_DIR/cron.log"

    if [ ! -f "$cron_log" ]; then
        echo -e "  ${GREEN}cron.log 不存在，跳过${NC}"
        return
    fi

    local total_lines
    total_lines=$(wc -l < "$cron_log")

    if [ "$total_lines" -gt 500 ]; then
        # 只保留最后500行（tail 取尾部，写到临时文件再替换）
        tail -500 "$cron_log" > "${cron_log}.tmp"
        mv "${cron_log}.tmp" "$cron_log"
        echo -e "  ${GREEN}已精简：${total_lines} 行 → 500 行${NC}"
        log "cron.log 精简：${total_lines} 行 → 500 行"
    else
        echo -e "  ${GREEN}无需精简（当前 ${total_lines} 行，未超过500行）${NC}"
    fi
}

# ── 清理过期日报文件（daily_report_*.txt）
cleanup_reports() {
    echo -e "${CYAN}▶ 清理日报文件（保留近 ${REPORT_KEEP_DAYS} 天）${NC}"

    local deleted=0
    while IFS= read -r file; do
        echo -e "  ${YELLOW}删除：$(basename "$file")${NC}"
        log "删除日报：$file"
        rm -f "$file"
        ((deleted++))
    done < <(find "$REPORT_DIR" -maxdepth 1 \
             \( -name "daily_report_*.txt" -o -name "py_report_*.txt" \) \
             -mtime "+${REPORT_KEEP_DAYS}" 2>/dev/null)

    if [ "$deleted" -eq 0 ]; then
        echo -e "  ${GREEN}无需清理（均在 ${REPORT_KEEP_DAYS} 天内）${NC}"
    else
        echo -e "  ${GREEN}已删除 ${deleted} 个文件${NC}"
    fi
}

# ── 清理过期 cleanup 日志本身（避免 cleanup 日志越积越多）
cleanup_self_logs() {
    echo -e "${CYAN}▶ 清理历史清理日志（保留近 ${LOG_KEEP_DAYS} 天）${NC}"

    local deleted=0
    while IFS= read -r file; do
        rm -f "$file"
        ((deleted++))
    done < <(find "$LOG_DIR" -maxdepth 1 -name "cleanup_*.log" \
             -mtime "+${LOG_KEEP_DAYS}" 2>/dev/null)

    if [ "$deleted" -eq 0 ]; then
        echo -e "  ${GREEN}无需清理${NC}"
    else
        echo -e "  ${GREEN}已删除 ${deleted} 个${NC}"
    fi
}

# ══════════════════════════════════════════════════════════════
# 【第四部分】主程序
# ══════════════════════════════════════════════════════════════
main() {
    echo ""
    echo -e "${CYAN}╔══════════════════════════════════════════════════╗${NC}"
    echo -e "${CYAN}║           过期文件自动清理                       ║${NC}"
    echo -e "${CYAN}║  执行时间：${NOW}              ║${NC}"
    echo -e "${CYAN}║  日志保留：${LOG_KEEP_DAYS} 天 │ 报告保留：${REPORT_KEEP_DAYS} 天          ║${NC}"
    echo -e "${CYAN}╚══════════════════════════════════════════════════╝${NC}"
    echo ""

    # 清理前统计磁盘占用
    local size_before
    size_before=$(dir_size "$BASE_DIR")
    echo -e "${CYAN}清理前项目目录大小：${size_before}${NC}"
    echo ""

    log "========== 清理开始 =========="

    # 依次执行各类清理
    cleanup_check_logs;   echo ""
    cleanup_alert_logs;   echo ""
    cleanup_cron_log;     echo ""
    cleanup_reports;      echo ""
    cleanup_self_logs;    echo ""

    log "========== 清理结束 =========="

    # 清理后统计
    local size_after
    size_after=$(dir_size "$BASE_DIR")

    echo -e "${CYAN}──────────────────────────────────────────────────${NC}"
    echo -e "${GREEN}✅ 清理完成！${NC}"
    echo -e "${GREEN}   清理前：${size_before} → 清理后：${size_after}${NC}"
    echo -e "${GREEN}   清理日志：${CLEANUP_LOG}${NC}"
    echo -e "${CYAN}──────────────────────────────────────────────────${NC}"
    echo ""
}

main
