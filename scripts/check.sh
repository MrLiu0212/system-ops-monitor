#!/bin/bash
# ============================================================
# 脚本名称：check.sh
# 功能说明：系统健康巡检主脚本（最终完整版）
#           任务2.1 CPU/内存/磁盘/网络检测
#           任务2.2 服务存活检测
#           任务2.4 告警结果写入 MySQL 数据库
# 使用方法：bash check.sh
# ============================================================

# ══════════════════════════════════════════════════════════════
# 【第一部分】全局配置
# ══════════════════════════════════════════════════════════════

RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
CYAN='\033[0;36m'
NC='\033[0m'

# ── 告警阈值
CPU_WARN=70;  CPU_CRIT=90
MEM_WARN=70;  MEM_CRIT=90
DISK_WARN=70; DISK_CRIT=90

# ── 日志路径
BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LOG_DIR="$BASE_DIR/logs"
LOG_FILE="$LOG_DIR/check_$(date +%Y%m%d).log"
CHECK_TIME=$(date '+%Y-%m-%d %H:%M:%S')
HOST_NAME=$(hostname)

# ── MySQL 连接配置（与 docker run 时的参数保持一致）
DB_HOST="127.0.0.1"
DB_PORT="3306"
DB_USER="root"
DB_PASS="ops123456"
DB_NAME="ops_monitor"

# ── 监控服务列表
SERVICES=(
    "sshd:systemctl"
    "crond:systemctl"
    "docker:systemctl"
    "mysqld:process"
    "22:port"
    "3306:port"
)

# ══════════════════════════════════════════════════════════════
# 【第二部分】工具函数
# ══════════════════════════════════════════════════════════════

# ── 写本地日志文件
log_msg() {
    mkdir -p "$LOG_DIR"
    echo "[${CHECK_TIME}] [$1] $2" >> "$LOG_FILE"
}

# ── 【任务2.4 核心】写入 MySQL 数据库
# 用法：db_insert "CRIT" "CPU" "CPU使用率过高" "92.5%"
db_insert() {
    local level="$1"       # 告警级别：INFO/WARN/CRIT
    local type="$2"        # 告警类型：CPU/内存/磁盘/网络/服务
    local msg="$3"         # 告警内容
    local value="${4:-}"   # 指标数值（可选）

    # 用 mysql 命令行客户端执行 INSERT
    # -h 主机 -P 端口 -u 用户 -p密码（注意-p后面不加空格）
    # -e 执行SQL后退出，2>/dev/null 隐藏密码警告
    mysql -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" -p"$DB_PASS" \
          "$DB_NAME" \
          -e "INSERT INTO alert_log
                (check_time, host_name, alert_level, alert_type, alert_msg, metric_value)
              VALUES
                ('${CHECK_TIME}','${HOST_NAME}','${level}','${type}','${msg}','${value}');" \
          2>/dev/null

    # 检查插入是否成功（$? 是上一条命令的返回值，0=成功）
    if [ $? -ne 0 ]; then
        # 写入失败时只记录本地日志，不影响巡检继续运行
        log_msg "WARN" "MySQL写入失败 level=${level} type=${type} msg=${msg}"
    fi
}

# ── 判断告警级别 + 输出颜色 + 写日志 + 写数据库
check_threshold() {
    local name="$1"    # 显示名称
    local value="$2"   # 当前值
    local warn="$3"    # 警告阈值
    local crit="$4"    # 严重阈值
    local unit="$5"    # 单位
    local type="$6"    # 告警类型（写DB用）

    if awk "BEGIN {exit !($value >= $crit)}"; then
        echo -e "  ${RED}[严重] ${name} 使用率：${value}${unit}（阈值 ${crit}${unit}）${NC}"
        log_msg "CRIT" "${name}=${value}${unit} 超过严重阈值${crit}${unit}"
        db_insert "CRIT" "$type" "${name}使用率超过严重阈值${crit}${unit}" "${value}${unit}"

    elif awk "BEGIN {exit !($value >= $warn)}"; then
        echo -e "  ${YELLOW}[警告] ${name} 使用率：${value}${unit}（阈值 ${warn}${unit}）${NC}"
        log_msg "WARN" "${name}=${value}${unit} 超过警告阈值${warn}${unit}"
        db_insert "WARN" "$type" "${name}使用率超过警告阈值${warn}${unit}" "${value}${unit}"

    else
        echo -e "  ${GREEN}[正常] ${name} 使用率：${value}${unit}${NC}"
        log_msg "INFO" "${name}=${value}${unit} 正常"
        db_insert "INFO" "$type" "${name}使用率正常" "${value}${unit}"
    fi
}

# ══════════════════════════════════════════════════════════════
# 【第三部分】检测函数
# ══════════════════════════════════════════════════════════════

check_cpu() {
    echo -e "${CYAN}▶ CPU 检测${NC}"
    local cpu_idle
    cpu_idle=$(top -bn1 | grep "Cpu(s)" | awk '{print $8}' | tr -d '%,')
    if [ -z "$cpu_idle" ]; then
        local line idle total
        line=$(grep '^cpu ' /proc/stat)
        idle=$(echo $line | awk '{print $5}')
        total=$(echo $line | awk '{s=0;for(i=2;i<=NF;i++)s+=$i;print s}')
        cpu_idle=$(awk "BEGIN{printf \"%.1f\",($idle/$total)*100}")
    fi
    local cpu_usage
    cpu_usage=$(awk "BEGIN{printf \"%.1f\",100-$cpu_idle}")
    # 第6个参数传入类型名"CPU"，用于数据库 alert_type 字段
    check_threshold "CPU" "$cpu_usage" "$CPU_WARN" "$CPU_CRIT" "%" "CPU"
    echo -e "  ${CYAN}  └ CPU 核心数：$(nproc) 核${NC}"
}

check_memory() {
    echo -e "${CYAN}▶ 内存检测${NC}"
    local total used available usage
    total=$(free -m | awk 'NR==2{print $2}')
    used=$(free -m | awk 'NR==2{print $3}')
    available=$(free -m | awk 'NR==2{print $7}')
    usage=$(awk "BEGIN{printf \"%.1f\",($used/$total)*100}")
    check_threshold "内存" "$usage" "$MEM_WARN" "$MEM_CRIT" "%" "内存"
    echo -e "  ${CYAN}  └ 总：${total}MB | 已用：${used}MB | 可用：${available}MB${NC}"
}

check_disk() {
    echo -e "${CYAN}▶ 磁盘检测${NC}"
    df -h -x tmpfs -x devtmpfs | awk 'NR>1' | while read line; do
        local mp pct total used avail
        mp=$(echo "$line" | awk '{print $NF}')
        pct=$(echo "$line" | awk '{print $(NF-1)}' | tr -d '%')
        [ -z "$pct" ] && continue
        total=$(echo "$line" | awk '{print $2}')
        used=$(echo "$line" | awk '{print $3}')
        avail=$(echo "$line" | awk '{print $4}')
        check_threshold "磁盘[$mp]" "$pct" "$DISK_WARN" "$DISK_CRIT" "%" "磁盘"
        echo -e "  ${CYAN}  └ 总：${total} | 已用：${used} | 可用：${avail}${NC}"
    done
}

check_network() {
    echo -e "${CYAN}▶ 网络检测${NC}"
    local targets=("8.8.8.8" "114.114.114.114" "www.baidu.com")
    local names=("谷歌DNS" "国内DNS" "百度")
    for i in "${!targets[@]}"; do
        local t="${targets[$i]}" n="${names[$i]}"
        if ping -c1 -W2 -q "$t" &>/dev/null; then
            echo -e "  ${GREEN}[正常] 网络连通 → ${n}（${t}）${NC}"
            log_msg "INFO" "网络连通 ${n}(${t})"
            db_insert "INFO" "网络" "网络连通 ${n}(${t})" ""
        else
            echo -e "  ${RED}[严重] 网络不通 → ${n}（${t}）${NC}"
            log_msg "CRIT" "网络不通 ${n}(${t})"
            db_insert "CRIT" "网络" "网络不通 ${n}(${t})" ""
        fi
    done
    echo -e "  ${CYAN}  └ 本机IP：$(hostname -I | awk '{print $1}')${NC}"
}

# ── 服务检测子函数（结果同时写数据库）
_svc_systemctl() {
    local svc="$1"
    local status pid
    status=$(systemctl is-active "$svc" 2>/dev/null)
    if [ "$status" = "active" ]; then
        pid=$(systemctl show "$svc" --property=MainPID 2>/dev/null | cut -d= -f2)
        echo -e "  ${GREEN}[正常] 服务运行中 → ${svc}（PID: ${pid}）${NC}"
        log_msg "INFO" "服务正常 ${svc} PID=${pid}"
        db_insert "INFO" "服务" "服务运行正常 ${svc}" "PID=${pid}"
        return 0
    else
        echo -e "  ${RED}[严重] 服务已停止 → ${svc}（状态: ${status}）${NC}"
        log_msg "CRIT" "服务异常 ${svc} 状态=${status}"
        db_insert "CRIT" "服务" "服务已停止 ${svc}" "状态=${status}"
        return 1
    fi
}

_svc_process() {
    local proc="$1"
    local pid elapsed
    pid=$(pgrep -x "$proc" 2>/dev/null | head -1)
    if [ -n "$pid" ]; then
        elapsed=$(ps -p "$pid" -o etime= 2>/dev/null | tr -d ' ')
        echo -e "  ${GREEN}[正常] 进程存在 → ${proc}（PID: ${pid} | 运行：${elapsed}）${NC}"
        log_msg "INFO" "进程正常 ${proc} PID=${pid}"
        db_insert "INFO" "服务" "进程运行正常 ${proc}" "PID=${pid}"
        return 0
    else
        echo -e "  ${RED}[严重] 进程不存在 → ${proc}${NC}"
        log_msg "CRIT" "进程异常 ${proc} 未找到"
        db_insert "CRIT" "服务" "进程不存在 ${proc}" ""
        return 1
    fi
}

_svc_port() {
    local port="$1"
    if ss -tlnp 2>/dev/null | grep -q ":${port} "; then
        echo -e "  ${GREEN}[正常] 端口监听中 → :${port}${NC}"
        log_msg "INFO" "端口正常 :${port}"
        db_insert "INFO" "服务" "端口监听正常 :${port}" ""
        return 0
    else
        echo -e "  ${RED}[严重] 端口未监听 → :${port}${NC}"
        log_msg "CRIT" "端口异常 :${port} 未监听"
        db_insert "CRIT" "服务" "端口未监听 :${port}" ""
        return 1
    fi
}

check_services() {
    echo -e "${CYAN}▶ 服务存活检测${NC}"
    local ok=0 fail=0
    for item in "${SERVICES[@]}"; do
        local name="${item%%:*}" method="${item##*:}"
        case "$method" in
            systemctl) _svc_systemctl "$name" && ((ok++)) || ((fail++)) ;;
            process)   _svc_process   "$name" && ((ok++)) || ((fail++)) ;;
            port)      _svc_port      "$name" && ((ok++)) || ((fail++)) ;;
        esac
    done
    echo ""
    if [ "$fail" -eq 0 ]; then
        echo -e "  ${GREEN}  └ 汇总：全部 ${ok} 项检测正常 ✔${NC}"
    else
        echo -e "  ${RED}  └ 汇总：正常 ${ok} 项 | 异常 ${fail} 项 ✖${NC}"
    fi
}

# ══════════════════════════════════════════════════════════════
# 【第四部分】验证数据库写入结果
# ══════════════════════════════════════════════════════════════

# 巡检结束后查询本次写入的数据，直观确认写入成功
show_db_result() {
    echo -e "${CYAN}▶ 数据库写入验证${NC}"

    # 查询本次巡检时间写入的记录数和各级别统计
    local result
    result=$(mysql -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" -p"$DB_PASS" \
        "$DB_NAME" 2>/dev/null \
        -e "SELECT alert_level AS 级别, COUNT(*) AS 数量
            FROM alert_log
            WHERE check_time='${CHECK_TIME}' AND host_name='${HOST_NAME}'
            GROUP BY alert_level
            ORDER BY FIELD(alert_level,'CRIT','WARN','INFO');")

    if [ -n "$result" ]; then
        echo -e "${GREEN}  ✔ 数据已写入 MySQL，本次巡检统计：${NC}"
        # 缩进显示查询结果
        echo "$result" | sed 's/^/    /'
    else
        echo -e "${YELLOW}  ⚠ 未查询到数据，请检查 MySQL 是否正常运行${NC}"
    fi
}

# ══════════════════════════════════════════════════════════════
# 【第五部分】主程序
# ══════════════════════════════════════════════════════════════
main() {
    echo ""
    echo -e "${CYAN}╔══════════════════════════════════════════════════╗${NC}"
    echo -e "${CYAN}║         Linux 系统健康巡检报告                   ║${NC}"
    echo -e "${CYAN}║  巡检时间：${CHECK_TIME}              ║${NC}"
    echo -e "${CYAN}║  主机名：  ${HOST_NAME}${NC}"
    echo -e "${CYAN}╚══════════════════════════════════════════════════╝${NC}"
    echo ""

    log_msg "INFO" "========== 巡检开始 主机=${HOST_NAME} =========="

    check_cpu;      echo ""
    check_memory;   echo ""
    check_disk;     echo ""
    check_network;  echo ""
    check_services; echo ""
    show_db_result; echo ""   # ← 任务2.4 新增：显示写入结果

    log_msg "INFO" "========== 巡检结束 =========="

    echo -e "${CYAN}──────────────────────────────────────────────────${NC}"
    echo -e "${GREEN}✅ 巡检完成！日志：${LOG_FILE}${NC}"
    echo -e "${CYAN}──────────────────────────────────────────────────${NC}"
    echo ""
}

main
