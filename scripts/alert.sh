#!/bin/bash
# ============================================================
# 脚本名称：alert.sh
# 功能说明：告警处理脚本
#           - 读取 check.sh 产生的日志
#           - 按 正常/警告/严重 三级分类统计
#           - 输出告警汇总报告
#           - 严重告警写入专属告警记录文件
# 对应任务：第二阶段 任务2.3
# 使用方法：bash alert.sh
#           bash alert.sh 2025-07-01   （查看指定日期的告警）
# ============================================================

# ══════════════════════════════════════════════════════════════
# 【第一部分】全局配置
# ══════════════════════════════════════════════════════════════

# ── 颜色定义
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
BLUE='\033[0;34m'
NC='\033[0m'

# ── 路径配置
BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG_DIR="$BASE_DIR/logs"

# ── 支持传入日期参数，默认查当天
# 用法：bash alert.sh 2025-07-01
if [ -n "$1" ]; then
    # 有参数：查指定日期，把横线去掉变成 20250701 格式
    TARGET_DATE=$(echo "$1" | tr -d '-')
else
    # 无参数：查今天
    TARGET_DATE=$(date +%Y%m%d)
fi

# 根据日期拼接日志文件路径
CHECK_LOG="$LOG_DIR/check_${TARGET_DATE}.log"

# 告警记录文件（只存 WARN 和 CRIT 级别）
ALERT_LOG="$LOG_DIR/alert_${TARGET_DATE}.log"

# 当前时间（写日志用）
NOW=$(date '+%Y-%m-%d %H:%M:%S')

# ══════════════════════════════════════════════════════════════
# 【第二部分】工具函数
# ══════════════════════════════════════════════════════════════

# ── 函数：打印分隔线
print_line() {
    echo -e "${CYAN}──────────────────────────────────────────────────${NC}"
}

# ── 函数：写告警记录文件
# 只有 WARN / CRIT 才写，INFO 不写
write_alert() {
    local level="$1"
    local msg="$2"
    mkdir -p "$LOG_DIR"
    echo "[${NOW}] [${level}] ${msg}" >> "$ALERT_LOG"
}

# ══════════════════════════════════════════════════════════════
# 【第三部分】核心函数：解析日志 & 告警分级
# ══════════════════════════════════════════════════════════════

# ── 函数：检查日志文件是否存在
check_log_exists() {
    if [ ! -f "$CHECK_LOG" ]; then
        echo -e "${RED}❌ 未找到日志文件：${CHECK_LOG}${NC}"
        echo -e "${YELLOW}   请先运行 bash check.sh 生成巡检日志${NC}"
        exit 1
    fi
}

# ── 函数：统计各级别数量
count_levels() {
    # grep -c：统计匹配行数，文件不存在或无匹配返回0
    INFO_COUNT=$(grep -c '\[INFO\]' "$CHECK_LOG" 2>/dev/null || echo 0)
    WARN_COUNT=$(grep -c '\[WARN\]' "$CHECK_LOG" 2>/dev/null || echo 0)
    CRIT_COUNT=$(grep -c '\[CRIT\]' "$CHECK_LOG" 2>/dev/null || echo 0)
    TOTAL_COUNT=$((INFO_COUNT + WARN_COUNT + CRIT_COUNT))
}

# ── 函数：显示严重告警（CRIT）详情
show_crit_alerts() {
    echo -e "${RED}【严重告警 CRIT】共 ${CRIT_COUNT} 条${NC}"

    if [ "$CRIT_COUNT" -eq 0 ]; then
        echo -e "  ${GREEN}无严重告警 ✔${NC}"
        return
    fi

    # 逐行读取 CRIT 日志并格式化输出
    local index=1
    while IFS= read -r line; do
        # 从日志行里提取时间和内容
        # 日志格式：[2025-07-01 14:30:00] [CRIT] 内容
        local time_part
        local msg_part
        time_part=$(echo "$line" | grep -oP '\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\]' | tr -d '[]')
        msg_part=$(echo "$line" | sed 's/\[.*\] \[CRIT\] //')

        echo -e "  ${RED}[$index] ${time_part}${NC}"
        echo -e "       ${RED}↳ ${msg_part}${NC}"

        # 同时写入告警记录文件
        write_alert "CRIT" "$msg_part"

        ((index++))
    done < <(grep '\[CRIT\]' "$CHECK_LOG")
}

# ── 函数：显示警告信息（WARN）详情
show_warn_alerts() {
    echo -e "${YELLOW}【警告信息 WARN】共 ${WARN_COUNT} 条${NC}"

    if [ "$WARN_COUNT" -eq 0 ]; then
        echo -e "  ${GREEN}无警告信息 ✔${NC}"
        return
    fi

    local index=1
    while IFS= read -r line; do
        local time_part msg_part
        time_part=$(echo "$line" | grep -oP '\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\]' | tr -d '[]')
        msg_part=$(echo "$line" | sed 's/\[.*\] \[WARN\] //')

        echo -e "  ${YELLOW}[$index] ${time_part}${NC}"
        echo -e "       ${YELLOW}↳ ${msg_part}${NC}"

        write_alert "WARN" "$msg_part"

        ((index++))
    done < <(grep '\[WARN\]' "$CHECK_LOG")
}

# ── 函数：显示正常信息（INFO）摘要
# INFO 太多不逐条显示，只显示前5条做参考
show_info_summary() {
    echo -e "${GREEN}【正常信息 INFO】共 ${INFO_COUNT} 条${NC}"

    if [ "$INFO_COUNT" -eq 0 ]; then
        echo -e "  ${YELLOW}无正常记录（日志可能为空）${NC}"
        return
    fi

    # 只显示前5条，避免刷屏
    local shown=0
    while IFS= read -r line && [ $shown -lt 5 ]; do
        local msg_part
        msg_part=$(echo "$line" | sed 's/\[.*\] \[INFO\] //')
        echo -e "  ${GREEN}· ${msg_part}${NC}"
        ((shown++))
    done < <(grep '\[INFO\]' "$CHECK_LOG")

    # 如果超过5条，提示剩余数量
    if [ "$INFO_COUNT" -gt 5 ]; then
        echo -e "  ${GREEN}  ... 还有 $((INFO_COUNT - 5)) 条正常记录（查看完整日志：${CHECK_LOG}）${NC}"
    fi
}

# ── 函数：输出整体健康状态评级
# 根据 CRIT/WARN 数量给出系统健康评级
show_health_grade() {
    print_line
    echo -e "${CYAN}【系统健康评级】${NC}"

    if [ "$CRIT_COUNT" -gt 0 ]; then
        # 有严重告警：红色，需要立即处理
        echo -e "  ${RED}★ 评级：危险 ✖${NC}"
        echo -e "  ${RED}  原因：存在 ${CRIT_COUNT} 条严重告警，请立即排查！${NC}"
        write_alert "CRIT" "系统健康评级=危险 CRIT=${CRIT_COUNT} WARN=${WARN_COUNT}"

    elif [ "$WARN_COUNT" -gt 0 ]; then
        # 只有警告：黄色，需要关注
        echo -e "  ${YELLOW}★ 评级：警惕 ⚠${NC}"
        echo -e "  ${YELLOW}  原因：存在 ${WARN_COUNT} 条警告，建议关注资源使用趋势${NC}"
        write_alert "WARN" "系统健康评级=警惕 CRIT=${CRIT_COUNT} WARN=${WARN_COUNT}"

    else
        # 全部正常：绿色
        echo -e "  ${GREEN}★ 评级：健康 ✔${NC}"
        echo -e "  ${GREEN}  系统运行正常，无告警${NC}"
    fi
}

# ── 函数：显示统计汇总表格
show_summary_table() {
    print_line
    echo -e "${CYAN}【告警统计汇总】日期：${TARGET_DATE}${NC}"
    echo ""
    printf "  %-12s %-10s %-20s\n" "级别" "数量" "说明"
    print_line
    printf "  ${RED}%-12s %-10s %-20s${NC}\n" \
        "[CRIT] 严重" "${CRIT_COUNT} 条" "需立即处理"
    printf "  ${YELLOW}%-12s %-10s %-20s${NC}\n" \
        "[WARN] 警告" "${WARN_COUNT} 条" "建议关注"
    printf "  ${GREEN}%-12s %-10s %-20s${NC}\n" \
        "[INFO] 正常" "${INFO_COUNT} 条" "运行正常"
    print_line
    printf "  ${CYAN}%-12s %-10s${NC}\n" "合计" "${TOTAL_COUNT} 条"
}

# ══════════════════════════════════════════════════════════════
# 【第四部分】主程序入口
# ══════════════════════════════════════════════════════════════
main() {
    # 打印报告头部
    echo ""
    echo -e "${CYAN}╔══════════════════════════════════════════════════╗${NC}"
    echo -e "${CYAN}║           系统告警分析报告                       ║${NC}"
    echo -e "${CYAN}║  分析时间：${NOW}              ║${NC}"
    echo -e "${CYAN}║  分析日期：${TARGET_DATE}                              ║${NC}"
    echo -e "${CYAN}║  日志来源：check_${TARGET_DATE}.log              ║${NC}"
    echo -e "${CYAN}╚══════════════════════════════════════════════════╝${NC}"
    echo ""

    # 第一步：确认日志文件存在
    check_log_exists

    # 第二步：统计各级别数量
    count_levels

    # 第三步：显示统计汇总表格
    show_summary_table
    echo ""

    # 第四步：逐级展示告警详情（严重→警告→正常）
    show_crit_alerts
    echo ""
    show_warn_alerts
    echo ""
    show_info_summary
    echo ""

    # 第五步：系统健康评级
    show_health_grade

    # 第六步：输出告警记录文件路径（只有有告警才提示）
    echo ""
    if [ "$WARN_COUNT" -gt 0 ] || [ "$CRIT_COUNT" -gt 0 ]; then
        echo -e "${YELLOW}📋 告警记录已保存至：${ALERT_LOG}${NC}"
    fi
    echo -e "${GREEN}✅ 告警分析完成！${NC}"
    echo ""
}

main
