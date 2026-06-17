#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# ============================================================
# 脚本名称：report.py
# 功能说明：Python 数据统计脚本
#           - 连接 MySQL 查询历史告警数据
#           - 统计告警次数、各类型分布
#           - 分析近7天告警趋势
#           - 输出统计报告到终端 + 保存文件
# 对应任务：第三阶段 任务3.2
# 依赖安装：pip3 install pymysql
# 使用方法：python3 report.py            （统计今天）
#           python3 report.py 7         （统计近7天）
#           python3 report.py 30        （统计近30天）
# ============================================================

import sys
import os
from datetime import datetime, timedelta

# ── 第三方库：pymysql 用于连接 MySQL
# 如果报错 ModuleNotFoundError，先执行：pip3 install pymysql
try:
    import pymysql
except ImportError:
    print("❌ 缺少 pymysql 模块，请先执行：pip3 install pymysql")
    sys.exit(1)

# ══════════════════════════════════════════════════════════════
# 【第一部分】配置区
# ══════════════════════════════════════════════════════════════

# MySQL 连接配置（与 check.sh 保持一致）
DB_CONFIG = {
    "host":     "127.0.0.1",
    "port":     3306,
    "user":     "root",
    "password": "ops123456",
    "database": "ops_monitor",
    "charset":  "utf8mb4",
}

# 统计天数：从命令行参数读取，默认7天
DAYS = int(sys.argv[1]) if len(sys.argv) > 1 else 7

# 时间范围
END_DATE   = datetime.now()
START_DATE = END_DATE - timedelta(days=DAYS - 1)

# 日期字符串（用于 SQL 查询）
START_STR = START_DATE.strftime("%Y-%m-%d 00:00:00")
END_STR   = END_DATE.strftime("%Y-%m-%d 23:59:59")

# 报告输出路径
BASE_DIR    = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
REPORT_DIR  = os.path.join(BASE_DIR, "docs")
REPORT_FILE = os.path.join(
    REPORT_DIR,
    f"py_report_{START_DATE.strftime('%Y%m%d')}_{END_DATE.strftime('%Y%m%d')}.txt"
)

# ══════════════════════════════════════════════════════════════
# 【第二部分】数据库连接工具类
# ══════════════════════════════════════════════════════════════

class DBHelper:
    """封装 MySQL 连接和查询操作"""

    def __init__(self):
        self.conn = None

    def connect(self):
        """建立数据库连接"""
        try:
            self.conn = pymysql.connect(**DB_CONFIG)
            return True
        except pymysql.Error as e:
            print(f"❌ 数据库连接失败：{e}")
            print("   请确认 MySQL 容器正在运行：docker ps | grep mysql-ops")
            return False

    def query(self, sql, params=None):
        """
        执行 SELECT 查询，返回所有结果行
        params：防止SQL注入的参数化查询占位符
        """
        try:
            with self.conn.cursor() as cursor:
                cursor.execute(sql, params or ())
                return cursor.fetchall()   # 返回 list of tuple
        except pymysql.Error as e:
            print(f"❌ 查询失败：{e}\n   SQL: {sql}")
            return []

    def close(self):
        """关闭连接"""
        if self.conn:
            self.conn.close()

# ══════════════════════════════════════════════════════════════
# 【第三部分】数据查询函数
# ══════════════════════════════════════════════════════════════

def query_total_stats(db):
    """查询：统计期间内各级别告警总数"""
    sql = """
        SELECT alert_level, COUNT(*) AS cnt
        FROM alert_log
        WHERE check_time BETWEEN %s AND %s
        GROUP BY alert_level
        ORDER BY FIELD(alert_level, 'CRIT', 'WARN', 'INFO')
    """
    rows = db.query(sql, (START_STR, END_STR))
    # 转成字典方便取用，如 {"CRIT": 5, "WARN": 12, "INFO": 80}
    return {row[0]: row[1] for row in rows}


def query_daily_trend(db):
    """查询：每天的 CRIT + WARN 数量（用于趋势分析）"""
    sql = """
        SELECT DATE(check_time) AS day,
               alert_level,
               COUNT(*) AS cnt
        FROM alert_log
        WHERE check_time BETWEEN %s AND %s
          AND alert_level IN ('CRIT', 'WARN')
        GROUP BY DATE(check_time), alert_level
        ORDER BY day, FIELD(alert_level, 'CRIT', 'WARN')
    """
    return db.query(sql, (START_STR, END_STR))


def query_type_distribution(db):
    """查询：各告警类型（CPU/内存/磁盘/网络/服务）的数量分布"""
    sql = """
        SELECT alert_type, alert_level, COUNT(*) AS cnt
        FROM alert_log
        WHERE check_time BETWEEN %s AND %s
          AND alert_level IN ('CRIT', 'WARN')
        GROUP BY alert_type, alert_level
        ORDER BY cnt DESC, alert_type
    """
    return db.query(sql, (START_STR, END_STR))


def query_top_alerts(db):
    """查询：出现最频繁的告警内容 TOP 5"""
    sql = """
        SELECT alert_msg, alert_level, COUNT(*) AS cnt
        FROM alert_log
        WHERE check_time BETWEEN %s AND %s
          AND alert_level IN ('CRIT', 'WARN')
        GROUP BY alert_msg, alert_level
        ORDER BY cnt DESC
        LIMIT 5
    """
    return db.query(sql, (START_STR, END_STR))


def query_check_times(db):
    """查询：统计期间总巡检次数"""
    sql = """
        SELECT COUNT(DISTINCT check_time)
        FROM alert_log
        WHERE check_time BETWEEN %s AND %s
    """
    rows = db.query(sql, (START_STR, END_STR))
    return rows[0][0] if rows else 0


def query_peak_by_type(db):
    """查询：各资源类型的峰值使用率"""
    sql = """
        SELECT alert_type,
               MAX(CAST(REPLACE(metric_value, '%%', '') AS DECIMAL(5,1))) AS peak,
               AVG(CAST(REPLACE(metric_value, '%%', '') AS DECIMAL(5,1))) AS avg_val
        FROM alert_log
        WHERE check_time BETWEEN %s AND %s
          AND metric_value LIKE '%%%%'
          AND alert_type IN ('CPU', '内存', '磁盘')
        GROUP BY alert_type
        ORDER BY alert_type
    """
    return db.query(sql, (START_STR, END_STR))


# ══════════════════════════════════════════════════════════════
# 【第四部分】报告生成函数
# ══════════════════════════════════════════════════════════════

# 收集报告内容的列表，最后一次性写文件
report_lines = []

def rpt(line=""):
    """添加一行到报告内容，同时打印到终端"""
    report_lines.append(line)
    print(line)

def section(title):
    """输出章节标题"""
    rpt()
    rpt("=" * 64)
    rpt(f"  {title}")
    rpt("-" * 64)

def bar_chart(value, max_value, width=30):
    """
    生成简单的文字柱状图
    例如：value=7, max_value=10, width=20 → '██████████████      '
    """
    if max_value == 0:
        return " " * width
    filled = int((value / max_value) * width)
    return "█" * filled + " " * (width - filled)


def gen_report(db):
    """主报告生成函数，依次调用各查询并格式化输出"""

    now = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    host = os.popen("hostname").read().strip()

    # ── 报告头部
    rpt("=" * 64)
    rpt("    Linux 系统健康巡检  数据统计报告")
    rpt("    Python Statistical Analysis Report")
    rpt("=" * 64)
    rpt(f"  生成时间：{now}")
    rpt(f"  主机名称：{host}")
    rpt(f"  统计范围：{START_DATE.strftime('%Y-%m-%d')} ～ {END_DATE.strftime('%Y-%m-%d')}（{DAYS}天）")
    rpt("=" * 64)

    # ── 一、总体概览
    section("一、总体概览")

    total_checks = query_check_times(db)
    level_stats  = query_total_stats(db)

    crit_cnt = level_stats.get("CRIT", 0)
    warn_cnt = level_stats.get("WARN", 0)
    info_cnt = level_stats.get("INFO", 0)
    total    = crit_cnt + warn_cnt + info_cnt

    rpt(f"  统计天数    ：{DAYS} 天")
    rpt(f"  总巡检次数  ：{total_checks} 次")
    rpt(f"  总记录条数  ：{total} 条")
    rpt()
    rpt(f"  {'级别':<10} {'数量':>6}   {'占比':>6}   {'状态'}")
    rpt(f"  {'-'*45}")

    for level, cnt, label in [
        ("CRIT 严重", crit_cnt, "⚠ 需处理"),
        ("WARN 警告", warn_cnt, "△ 需关注"),
        ("INFO 正常", info_cnt, "✔ 正常"),
    ]:
        pct = f"{cnt/total*100:.1f}%" if total > 0 else "0.0%"
        rpt(f"  {level:<10} {cnt:>6} 条  {pct:>6}   {label}")

    # 健康评级
    rpt()
    if crit_cnt > 0:
        grade = f"【危险】共 {crit_cnt} 条严重告警，请立即排查！"
    elif warn_cnt > 0:
        grade = f"【警惕】共 {warn_cnt} 条警告，建议持续关注"
    else:
        grade = "【健康】统计周期内无告警，系统运行良好 ✔"
    rpt(f"  综合评级：{grade}")

    # ── 二、资源峰值 & 均值
    section("二、资源使用率统计（峰值 & 均值）")

    peak_rows = query_peak_by_type(db)
    if peak_rows:
        rpt(f"  {'类型':<8} {'峰值':>8}   {'均值':>8}   {'峰值状态'}")
        rpt(f"  {'-'*45}")
        for atype, peak, avg_val in peak_rows:
            peak = float(peak) if peak else 0
            avg_val = float(avg_val) if avg_val else 0
            if peak >= 90:
                status = "严重 ✖"
            elif peak >= 70:
                status = "警告 △"
            else:
                status = "正常 ✔"
            rpt(f"  {atype:<8} {peak:>7.1f}%   {avg_val:>7.1f}%   {status}")
    else:
        rpt("  暂无资源数据")

    # ── 三、告警类型分布
    section("三、告警类型分布（WARN + CRIT）")

    type_rows = query_type_distribution(db)
    if type_rows:
        # 先合并同类型的总数，用于计算柱状图比例
        type_totals = {}
        for atype, level, cnt in type_rows:
            type_totals[atype] = type_totals.get(atype, 0) + cnt
        max_cnt = max(type_totals.values()) if type_totals else 1

        # 输出每个类型
        printed_types = set()
        for atype, level, cnt in type_rows:
            if atype not in printed_types:
                total_for_type = type_totals[atype]
                bar = bar_chart(total_for_type, max_cnt, width=20)
                rpt(f"  {atype:<8} │{bar}│ {total_for_type} 条")
                printed_types.add(atype)
            # 缩进显示各级别明细
            rpt(f"           ├ {level}: {cnt} 条")
    else:
        rpt("  统计期间无 WARN/CRIT 告警 ✔")

    # ── 四、每日告警趋势
    section(f"四、每日告警趋势（近 {DAYS} 天）")

    daily_rows = query_daily_trend(db)

    # 整理成 {日期: {CRIT: n, WARN: n}} 结构
    daily_map = {}
    for day, level, cnt in daily_rows:
        day_str = str(day)
        if day_str not in daily_map:
            daily_map[day_str] = {"CRIT": 0, "WARN": 0}
        daily_map[day_str][level] = cnt

    if daily_map:
        # 找最大值用于柱状图比例
        max_day_total = max(
            v["CRIT"] + v["WARN"] for v in daily_map.values()
        ) or 1

        rpt(f"  {'日期':<12} {'CRIT':>5} {'WARN':>5}   趋势图（每█=1条）")
        rpt(f"  {'-'*55}")

        # 遍历统计范围内每一天（没有告警的日期显示为0）
        current = START_DATE
        while current <= END_DATE:
            day_str = current.strftime("%Y-%m-%d")
            data    = daily_map.get(day_str, {"CRIT": 0, "WARN": 0})
            c = data["CRIT"]
            w = data["WARN"]
            day_total = c + w
            bar = bar_chart(day_total, max_day_total, width=20)
            rpt(f"  {day_str}  {c:>5} {w:>5}   │{bar}│")
            current += timedelta(days=1)
    else:
        rpt("  统计期间无告警趋势数据")

    # ── 五、高频告警 TOP 5
    section("五、高频告警 TOP 5")

    top_rows = query_top_alerts(db)
    if top_rows:
        rpt(f"  {'排名':<4} {'出现次数':>6}   {'级别':<6} 告警内容")
        rpt(f"  {'-'*60}")
        for i, (msg, level, cnt) in enumerate(top_rows, 1):
            # 超长内容截断显示
            short_msg = msg[:40] + "..." if len(msg) > 40 else msg
            rpt(f"  No.{i}  {cnt:>6} 次   {level:<6} {short_msg}")
    else:
        rpt("  统计期间无高频告警 ✔")

    # ── 六、运维建议
    section("六、运维建议")

    advice_count = 0
    for atype, peak, avg_val in (peak_rows or []):
        peak = float(peak) if peak else 0
        if peak >= 70:
            advice_count += 1
            rpt(f"  [{atype}] 峰值 {peak:.1f}%，建议：")
            if atype == "CPU":
                rpt("    · top -bn1 查看高占用进程")
                rpt("    · 检查 crontab 定时任务是否集中触发")
            elif atype == "内存":
                rpt("    · ps aux --sort=-%mem | head 排查内存占用")
                rpt("    · 检查是否存在内存泄漏进程")
            elif atype == "磁盘":
                rpt("    · du -sh /* 定位大目录")
                rpt("    · find /var/log -name '*.log' -mtime +30 -delete 清理旧日志")
            rpt()

    if advice_count == 0:
        rpt("  各项资源指标良好，无特殊建议。")
        rpt("  建议继续保持定时巡检，持续关注趋势变化。")

    # ── 报告尾部
    rpt()
    rpt("=" * 64)
    rpt(f"  报告文件：{REPORT_FILE}")
    rpt("=" * 64)
    rpt()


def save_report():
    """把报告内容写入文件"""
    os.makedirs(REPORT_DIR, exist_ok=True)
    with open(REPORT_FILE, "w", encoding="utf-8") as f:
        for line in report_lines:
            f.write(line + "\n")
    print(f"\n✅ 报告已保存至：{REPORT_FILE}\n")

# ══════════════════════════════════════════════════════════════
# 【第五部分】主程序入口
# ══════════════════════════════════════════════════════════════

if __name__ == "__main__":
    print(f"\n正在统计近 {DAYS} 天的巡检数据...\n")

    # 建立数据库连接
    db = DBHelper()
    if not db.connect():
        sys.exit(1)

    try:
        # 生成报告（内容同时打印到终端）
        gen_report(db)
        # 保存到文件
        save_report()
    finally:
        # 无论成功失败都关闭连接
        db.close()
