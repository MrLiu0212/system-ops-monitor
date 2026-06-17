#!/bin/bash
# ============================================================
# 脚本名称：report.sh
# 功能说明：日报生成脚本
#           - 从 MySQL 查询当天巡检数据
#           - 统计各类告警数量和趋势
#           - 生成格式化文本日报文件
# 对应任务：第三阶段 任务3.1
# 使用方法：bash report.sh              （生成今天的日报）
#           bash report.sh 2025-07-01  （生成指定日期日报）
# ============================================================

# ══════════════════════════════════════════════════════════════
# 【第一部分】全局配置
# ══════════════════════════════════════════════════════════════

# ── 颜色（终端预览用）
RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
NC='\033[0m'

# ── 路径配置
BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
REPORT_DIR="$BASE_DIR/docs"           # 日报存放目录
LOG_DIR="$BASE_DIR/logs"

# ── 支持传入日期参数，默认今天
if [ -n "$1" ]; then
    REPORT_DATE="$1"                               # 用户传入，如 2025-07-01
else
    REPORT_DATE=$(date '+%Y-%m-%d')                # 默认今天
fi

# 日期格式转换（MySQL查询用带横线，文件名用不带横线）
DATE_FOR_FILE=$(echo "$REPORT_DATE" | tr -d '-')   # 20250701
REPORT_FILE="$REPORT_DIR/daily_report_${DATE_FOR_FILE}.txt"

# ── 报告生成时间 & 主机信息
NOW=$(date '+%Y-%m-%d %H:%M:%S')
HOST_NAME=$(hostname)
HOST_IP=$(hostname -I | awk '{print $1}')
OS_VERSION=$(cat /etc/redhat-release 2>/dev/null || echo "Unknown")
UPTIME_INFO=$(uptime -p 2>/dev/null || uptime)

# ── MySQL 连接配置
DB_HOST="127.0.0.1"
DB_PORT="3306"
DB_USER="root"
DB_PASS="ops123456"
DB_NAME="ops_monitor"

# ══════════════════════════════════════════════════════════════
# 【第二部分】数据库查询函数
# ══════════════════════════════════════════════════════════════

# ── 执行 SQL 并返回结果（统一的数据库查询入口）
run_sql() {
    local sql="$1"
    mysql -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" -p"$DB_PASS" \
          "$DB_NAME" --skip-column-names -e "$sql" 2>/dev/null
}

# ── 查询：当天巡检总次数（用巡检开始记录计算）
query_check_count() {
    run_sql "SELECT COUNT(DISTINCT check_time)
             FROM alert_log
             WHERE DATE(check_time) = '${REPORT_DATE}'
               AND host_name = '${HOST_NAME}';"
}

# ── 查询：各级别告警数量
query_level_stats() {
    run_sql "SELECT alert_level, COUNT(*) AS cnt
             FROM alert_log
             WHERE DATE(check_time) = '${REPORT_DATE}'
               AND host_name = '${HOST_NAME}'
             GROUP BY alert_level
             ORDER BY FIELD(alert_level,'CRIT','WARN','INFO');"
}

# ── 查询：各类型告警数量（CPU/内存/磁盘/网络/服务）
query_type_stats() {
    run_sql "SELECT alert_type, alert_level, COUNT(*) AS cnt
             FROM alert_log
             WHERE DATE(check_time) = '${REPORT_DATE}'
               AND host_name = '${HOST_NAME}'
               AND alert_level IN ('CRIT','WARN')
             GROUP BY alert_type, alert_level
             ORDER BY alert_type, FIELD(alert_level,'CRIT','WARN');"
}

# ── 查询：严重告警明细（最多显示20条）
query_crit_detail() {
    run_sql "SELECT check_time, alert_type, alert_msg, metric_value
             FROM alert_log
             WHERE DATE(check_time) = '${REPORT_DATE}'
               AND host_name = '${HOST_NAME}'
               AND alert_level = 'CRIT'
             ORDER BY check_time DESC
             LIMIT 20;"
}

# ── 查询：各指标当天最大值（CPU/内存/磁盘峰值）
query_peak_values() {
    # metric_value 格式如 "85.3%"，用 CAST 去掉%号转数字取最大值
    run_sql "SELECT alert_type,
                    MAX(CAST(REPLACE(metric_value,'%','') AS DECIMAL(5,1))) AS peak
             FROM alert_log
             WHERE DATE(check_time) = '${REPORT_DATE}'
               AND host_name = '${HOST_NAME}'
               AND metric_value LIKE '%\%%'
               AND alert_type IN ('CPU','内存','磁盘')
             GROUP BY alert_type
             ORDER BY alert_type;"
}

# ── 查询：每小时告警趋势（统计每小时的CRIT+WARN数量）
query_hourly_trend() {
    run_sql "SELECT HOUR(check_time) AS hour, COUNT(*) AS cnt
             FROM alert_log
             WHERE DATE(check_time) = '${REPORT_DATE}'
               AND host_name = '${HOST_NAME}'
               AND alert_level IN ('CRIT','WARN')
             GROUP BY HOUR(check_time)
             ORDER BY hour;"
}

# ══════════════════════════════════════════════════════════════
# 【第三部分】报告内容生成函数
# ══════════════════════════════════════════════════════════════

# ── 辅助：输出分隔线（同时写文件和终端）
section_line() {
    local line="================================================================"
    echo "$line" >> "$REPORT_FILE"
}

sub_line() {
    local line="----------------------------------------------------------------"
    echo "$line" >> "$REPORT_FILE"
}

# ── 辅助：写一行内容到报告文件
rpt() {
    echo "$1" >> "$REPORT_FILE"
}

# ── 生成：报告头部
gen_header() {
    section_line
    rpt "        Linux 系统健康巡检 日报"
    rpt "        System Operations Daily Report"
    section_line
    rpt "  报告日期：${REPORT_DATE}"
    rpt "  生成时间：${NOW}"
    rpt "  主机名称：${HOST_NAME}"
    rpt "  主机IP  ：${HOST_IP}"
    rpt "  操作系统：${OS_VERSION}"
    rpt "  系统运行：${UPTIME_INFO}"
    section_line
    rpt ""
}

# ── 生成：巡检概览（当天总次数 + 各级别数量）
gen_overview() {
    rpt "【一、巡检概览】"
    sub_line

    # 从数据库取数据
    local check_count
    check_count=$(query_check_count)
    check_count="${check_count:-0}"

    rpt "  当日巡检次数：${check_count} 次"
    rpt ""

    # 各级别统计
    rpt "  告警级别统计："
    local crit_cnt=0 warn_cnt=0 info_cnt=0

    while IFS=$'\t' read -r level cnt; do
        [ -z "$level" ] && continue
        case "$level" in
            CRIT) crit_cnt="$cnt" ;;
            WARN) warn_cnt="$cnt" ;;
            INFO) info_cnt="$cnt" ;;
        esac
    done < <(query_level_stats)

    local total=$((crit_cnt + warn_cnt + info_cnt))

    rpt "  ┌─────────────┬────────┬────────────────────┐"
    rpt "  │ 级别        │ 数量   │ 说明               │"
    rpt "  ├─────────────┼────────┼────────────────────┤"
    printf "  │ %-11s │ %-6s │ %-18s │\n" \
        "[CRIT] 严重" "${crit_cnt}条" "需立即处理" >> "$REPORT_FILE"
    printf "  │ %-11s │ %-6s │ %-18s │\n" \
        "[WARN] 警告" "${warn_cnt}条" "建议关注" >> "$REPORT_FILE"
    printf "  │ %-11s │ %-6s │ %-18s │\n" \
        "[INFO] 正常" "${info_cnt}条" "运行正常" >> "$REPORT_FILE"
    rpt "  ├─────────────┼────────┼────────────────────┤"
    printf "  │ %-11s │ %-6s │ %-18s │\n" \
        "合计" "${total}条" "" >> "$REPORT_FILE"
    rpt "  └─────────────┴────────┴────────────────────┘"
    rpt ""

    # 健康评级
    rpt "  系统健康评级："
    if [ "$crit_cnt" -gt 0 ]; then
        rpt "  ★ 评级：【危险】- 存在 ${crit_cnt} 条严重告警，请立即排查！"
    elif [ "$warn_cnt" -gt 0 ]; then
        rpt "  ★ 评级：【警惕】- 存在 ${warn_cnt} 条警告，建议关注资源使用趋势"
    else
        rpt "  ★ 评级：【健康】- 系统运行正常，无告警"
    fi
    rpt ""
}

# ── 生成：各指标峰值
gen_peak_values() {
    rpt "【二、资源峰值统计】"
    sub_line
    rpt "  （当日各项资源使用率最高值）"
    rpt ""

    local has_data=0
    while IFS=$'\t' read -r atype peak; do
        [ -z "$atype" ] && continue
        has_data=1

        # 根据峰值数字判断状态标记
        local mark="[正常]"
        if awk "BEGIN{exit !($peak >= 90)}"; then
            mark="[严重]"
        elif awk "BEGIN{exit !($peak >= 70)}"; then
            mark="[警告]"
        fi

        printf "  %-8s 峰值：%6s%%  %s\n" "${atype}" "${peak}" "${mark}" >> "$REPORT_FILE"
    done < <(query_peak_values)

    if [ "$has_data" -eq 0 ]; then
        rpt "  暂无资源数据（请确认当日已执行巡检）"
    fi
    rpt ""
}

# ── 生成：告警类型分布
gen_type_stats() {
    rpt "【三、告警类型分布】"
    sub_line
    rpt "  （仅统计 WARN 和 CRIT 级别）"
    rpt ""

    local has_data=0
    while IFS=$'\t' read -r atype level cnt; do
        [ -z "$atype" ] && continue
        has_data=1
        printf "  %-8s  %-6s  %s 条\n" "${atype}" "${level}" "${cnt}" >> "$REPORT_FILE"
    done < <(query_type_stats)

    if [ "$has_data" -eq 0 ]; then
        rpt "  当日无 WARN/CRIT 告警，系统运行良好 ✔"
    fi
    rpt ""
}

# ── 生成：严重告警明细
gen_crit_detail() {
    rpt "【四、严重告警明细（CRIT）】"
    sub_line
    rpt ""

    local index=1
    local has_data=0
    while IFS=$'\t' read -r ctime atype msg value; do
        [ -z "$ctime" ] && continue
        has_data=1
        rpt "  [${index}] 时间：${ctime}"
        rpt "       类型：${atype}"
        rpt "       内容：${msg}"
        [ -n "$value" ] && rpt "       数值：${value}"
        rpt ""
        ((index++))
    done < <(query_crit_detail)

    if [ "$has_data" -eq 0 ]; then
        rpt "  当日无严重告警 ✔"
        rpt ""
    fi
}

# ── 生成：每小时趋势（用字符画简易柱状图）
gen_hourly_trend() {
    rpt "【五、每小时告警趋势】"
    sub_line
    rpt "  （每小时 WARN+CRIT 告警数量，▓ 每个代表1条）"
    rpt ""

    local has_data=0
    while IFS=$'\t' read -r hour cnt; do
        [ -z "$hour" ] && continue
        has_data=1

        # 用 printf 补齐小时格式，如 08:00
        local hour_fmt
        printf -v hour_fmt "%02d:00" "$hour"

        # 生成 ▓ 字符柱状图（最多显示30个，避免太长）
        local bar_len=$cnt
        [ "$bar_len" -gt 30 ] && bar_len=30
        local bar=""
        for ((i=0; i<bar_len; i++)); do
            bar="${bar}▓"
        done

        printf "  %s │ %-30s │ %s条\n" "$hour_fmt" "$bar" "$cnt" >> "$REPORT_FILE"
    done < <(query_hourly_trend)

    if [ "$has_data" -eq 0 ]; then
        rpt "  当日无告警趋势数据（无 WARN/CRIT 记录）"
    fi
    rpt ""
}

# ── 生成：处理建议
gen_suggestions() {
    rpt "【六、运维建议】"
    sub_line
    rpt ""

    # 根据峰值数据给出针对性建议
    local suggestions=0

    while IFS=$'\t' read -r atype peak; do
        [ -z "$atype" ] && continue
        if awk "BEGIN{exit !($peak >= 70)}"; then
            suggestions=1
            if [ "$atype" = "CPU" ]; then
                rpt "  [CPU]  峰值 ${peak}%，建议："
                rpt "         · 执行 top 查看占用 CPU 最多的进程"
                rpt "         · 检查是否有异常脚本或定时任务集中执行"
            elif [ "$atype" = "内存" ]; then
                rpt "  [内存] 峰值 ${peak}%，建议："
                rpt "         · 执行 free -m 和 ps aux --sort=-%mem 排查内存占用"
                rpt "         · 考虑增加 swap 或扩充内存"
            elif [ "$atype" = "磁盘" ]; then
                rpt "  [磁盘] 峰值 ${peak}%，建议："
                rpt "         · 执行 du -sh /* 定位大文件目录"
                rpt "         · 清理日志文件：find /var/log -name '*.log' -mtime +30"
            fi
            rpt ""
        fi
    done < <(query_peak_values)

    if [ "$suggestions" -eq 0 ]; then
        rpt "  当日各项指标正常，无特殊建议。"
        rpt "  建议继续保持每小时定时巡检，关注趋势变化。"
        rpt ""
    fi
}

# ── 生成：报告尾部
gen_footer() {
    section_line
    rpt "  报告生成完毕"
    rpt "  日志文件：${LOG_DIR}/check_${DATE_FOR_FILE}.log"
    rpt "  本报告：  ${REPORT_FILE}"
    section_line
}

# ══════════════════════════════════════════════════════════════
# 【第四部分】主程序
# ══════════════════════════════════════════════════════════════
main() {
    # 确保报告目录存在
    mkdir -p "$REPORT_DIR"

    # 清空旧报告（重新生成）
    > "$REPORT_FILE"

    echo ""
    echo -e "${CYAN}正在生成 ${REPORT_DATE} 的巡检日报...${NC}"
    echo ""

    # 依次生成各章节
    gen_header
    echo -e "  ${GREEN}✔ 报告头部${NC}"

    gen_overview
    echo -e "  ${GREEN}✔ 巡检概览${NC}"

    gen_peak_values
    echo -e "  ${GREEN}✔ 资源峰值${NC}"

    gen_type_stats
    echo -e "  ${GREEN}✔ 告警类型分布${NC}"

    gen_crit_detail
    echo -e "  ${GREEN}✔ 严重告警明细${NC}"

    gen_hourly_trend
    echo -e "  ${GREEN}✔ 每小时趋势${NC}"

    gen_suggestions
    echo -e "  ${GREEN}✔ 运维建议${NC}"

    gen_footer
    echo -e "  ${GREEN}✔ 报告尾部${NC}"

    echo ""
    echo -e "${CYAN}──────────────────────────────────────────────────${NC}"
    echo -e "${GREEN}✅ 日报生成完成！${NC}"
    echo -e "${GREEN}   文件路径：${REPORT_FILE}${NC}"
    echo -e "${CYAN}──────────────────────────────────────────────────${NC}"
    echo ""

    # 终端预览报告前30行
    echo -e "${CYAN}【报告预览（前30行）】${NC}"
    echo -e "${CYAN}──────────────────────────────────────────────────${NC}"
    head -30 "$REPORT_FILE"
    echo -e "${CYAN}──────────────────────────────────────────────────${NC}"
    echo -e "${YELLOW}（完整报告请查看文件：${REPORT_FILE}）${NC}"
    echo ""
}

main
