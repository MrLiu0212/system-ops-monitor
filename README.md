# system-ops-monitor

> Linux 系统健康巡检平台 · 机房运维 / 存储资源运维求职项目

![Shell](https://img.shields.io/badge/Shell-Script-green)
![Python](https://img.shields.io/badge/Python-3-blue)
![Docker](https://img.shields.io/badge/Docker-Compose-2496ED)
![MySQL](https://img.shields.io/badge/MySQL-5.7-orange)
![License](https://img.shields.io/badge/License-MIT-lightgrey)

---

## 项目简介

本项目基于 **Linux + Shell + Python + Docker + MySQL** 技术栈，实现了一套完整的服务器健康巡检系统，涵盖以下核心功能：

- **系统资源巡检**：实时检测 CPU / 内存 / 磁盘 / 网络状态
- **服务存活检测**：支持 systemctl 服务、进程、端口三种检测方式
- **三级告警分级**：正常 / 警告 / 严重，超阈值自动触发告警
- **告警持久化**：告警数据写入 MySQL 数据库，支持历史查询
- **自动报告生成**：Shell 日报 + Python 数据统计双引擎
- **定时自动巡检**：crontab 每小时自动执行，无需人工干预
- **过期文件清理**：自动清理30天前日志、90天前报告，防止磁盘积满
- **一键容器部署**：Docker Compose 一条命令启动全套服务

---

## 技术栈

| 技术 | 版本 | 用途 |
|------|------|------|
| CentOS | 7.9 | 项目运行环境 |
| Shell | Bash | 巡检脚本、告警逻辑、日报生成、清理脚本 |
| Python | 3.x | 数据采集、统计分析、趋势报告 |
| MySQL | 5.7 | 存储告警日志 |
| Docker | 20.x | 容器化运行环境 |
| Docker Compose | 2.x | 一键编排多容器服务 |

---

## 目录结构

```
system-ops-monitor/
├── README.md                   # 项目说明文档
├── Dockerfile                  # 巡检服务容器化配置
├── docker-compose.yml          # 一键启动全套服务
│
├── scripts/                    # Shell 脚本目录
│   ├── check.sh                # 系统巡检主脚本（CPU/内存/磁盘/网络/服务）
│   ├── alert.sh                # 告警分析脚本（三级告警分级）
│   ├── report.sh               # 日报生成脚本
│   └── cleanup.sh              # 过期文件自动清理脚本
│
├── python/                     # Python 脚本目录
│   ├── collect.py              # 数据采集（扩展预留）
│   └── report.py               # 数据统计分析脚本（近N天趋势）
│
├── sql/                        # 数据库脚本
│   └── init.sql                # 初始化建表 SQL
│
├── docs/                       # 文档目录
│   └── screenshots/            # 运行截图
│
└── logs/                       # 日志目录（运行时自动生成）
    ├── check_YYYYMMDD.log      # 每日巡检日志
    ├── alert_YYYYMMDD.log      # 每日告警日志
    ├── cleanup_YYYYMMDD.log    # 每日清理日志
    └── cron.log                # 定时任务运行日志
```

---

## 快速开始

### 环境要求

- CentOS 7 / Linux
- Docker 20.x+
- Docker Compose 2.x+

### 一键启动

```bash
# 1. 克隆项目
git clone git@github.com:你的用户名/system-ops-monitor.git
cd system-ops-monitor

# 2. 一键启动（MySQL + 巡检服务）
docker-compose up -d

# 3. 查看运行状态
docker-compose ps

# 4. 查看巡检日志
docker-compose logs -f ops-monitor
```

### 手动运行

```bash
# 进入项目目录
cd /home/root/system-ops-monitor

# 系统巡检
bash scripts/check.sh

# 查看今日告警分析
bash scripts/alert.sh

# 生成今日日报
bash scripts/report.sh

# Python 数据统计（近7天）
python3 python/report.py 7

# 清理过期文件（默认日志30天、报告90天）
bash scripts/cleanup.sh

# 自定义保留天数（只保留最近7天）
bash scripts/cleanup.sh 7
```

---

## 核心功能演示

### 1. 系统巡检输出

```
╔══════════════════════════════════════════════════╗
║         Linux 系统健康巡检报告                   ║
║  巡检时间：2025-07-01 14:30:00                   ║
╚══════════════════════════════════════════════════╝

▶ CPU 检测
  [正常] CPU 使用率：12.3%
    └ CPU 核心数：2 核

▶ 内存检测
  [警告] 内存 使用率：75.0%（阈值 70%）
    └ 总内存：1990MB | 已用：1492MB | 可用：498MB

▶ 磁盘检测
  [正常] 磁盘[/] 使用率：35%
    └ 总容量：50G | 已用：17G | 可用：33G

▶ 网络检测
  [正常] 网络连通 → 国内DNS（114.114.114.114）

▶ 服务存活检测
  [正常] 服务运行中 → sshd（PID: 1024）
  [正常] 服务运行中 → docker（PID: 1289）
  [严重] 端口未监听 → :3306
    └ 汇总：正常 5 项 | 异常 1 项 ✖
```

### 2. 告警三级分级逻辑

| 级别 | 阈值 | 颜色 | 处理建议 |
|------|------|------|----------|
| INFO 正常 | < 70% | 🟢 绿色 | 无需操作 |
| WARN 警告 | ≥ 70% | 🟡 黄色 | 关注趋势 |
| CRIT 严重 | ≥ 90% | 🔴 红色 | 立即排查 |

### 3. 数据库告警记录

```sql
SELECT check_time, alert_level, alert_type, alert_msg, metric_value
FROM alert_log ORDER BY id DESC LIMIT 5;

+---------------------+-------------+------------+---------------------------+-------+
| check_time          | alert_level | alert_type | alert_msg                 | value |
+---------------------+-------------+------------+---------------------------+-------+
| 2025-07-01 14:30:00 | WARN        | 内存        | 内存使用率超过警告阈值70%  | 75.0% |
| 2025-07-01 14:30:00 | INFO        | CPU         | CPU使用率正常              | 12.3% |
| 2025-07-01 14:30:00 | CRIT        | 服务        | 端口未监听 :3306           |       |
+---------------------+-------------+------------+---------------------------+-------+
```

### 4. Python 统计报告（近7天趋势）

```
  四、每日告警趋势（近 7 天）
  日期         CRIT  WARN   趋势图
  2025-06-25      0     6   │████████            │
  2025-06-26      2     8   │████████████████    │
  2025-06-27      0     4   │████                │
```

### 5. 过期文件自动清理

```
╔══════════════════════════════════════════════════╗
║           过期文件自动清理                       ║
║  日志保留：30 天 │ 报告保留：90 天              ║
╚══════════════════════════════════════════════════╝

▶ 清理巡检日志（保留近 30 天）
  删除：check_20250601.log
  已删除 1 个文件

▶ 精简 cron.log（只保留最新 500 行）
  已精简：1280 行 → 500 行

✅ 清理完成！清理前：25M → 清理后：18M
```

---

## 定时任务配置

```bash
# 每小时整点自动巡检
0 * * * * /bin/bash /home/root/system-ops-monitor/scripts/check.sh >> /home/root/system-ops-monitor/logs/cron.log 2>&1

# 每天早上 08:00 自动生成日报
0 8 * * * /bin/bash /home/root/system-ops-monitor/scripts/report.sh >> /home/root/system-ops-monitor/logs/cron.log 2>&1

# 每天凌晨 02:00 自动清理过期文件
0 2 * * * /bin/bash /home/root/system-ops-monitor/scripts/cleanup.sh >> /home/root/system-ops-monitor/logs/cron.log 2>&1
```

---

## 清理策略说明

| 文件类型 | 文件名格式 | 默认保留天数 |
|----------|-----------|------------|
| 巡检日志 | `check_YYYYMMDD.log` | 30 天 |
| 告警日志 | `alert_YYYYMMDD.log` | 30 天 |
| 清理日志 | `cleanup_YYYYMMDD.log` | 30 天 |
| cron 日志 | `cron.log` | 保留最新500行 |
| Shell 日报 | `daily_report_*.txt` | 90 天 |
| Python 报告 | `py_report_*.txt` | 90 天 |

---

## 告警阈值配置

修改 `scripts/check.sh` 顶部配置区即可：

```bash
CPU_WARN=70    # CPU 警告阈值（%）
CPU_CRIT=90    # CPU 严重阈值（%）
MEM_WARN=70    # 内存警告阈值（%）
MEM_CRIT=90    # 内存严重阈值（%）
DISK_WARN=70   # 磁盘警告阈值（%）
DISK_CRIT=90   # 磁盘严重阈值（%）
```

---

## 演示截图

> 截图存放于 `docs/screenshots/` 目录

| 截图 | 说明 |
|------|------|
| 01_normal_check.png | 正常巡检输出 |
| 02_cpu_alert.png | 高CPU告警触发 |
| 03_disk_alert.png | 磁盘告警触发 |
| 04_service_down.png | 服务停止告警 |
| 05_alert_report.png | 告警分析报告 |
| 06_daily_report.png | Shell日报输出 |
| 07_python_stats.png | Python统计报告 |
| 08_mysql_data.png | 数据库告警记录 |
| 09_docker_compose.png | 容器运行状态 |
| 10_cron_log.png | 定时任务日志 |
| 11_cleanup.png | 过期文件清理输出 |

---

## 对应岗位技能覆盖

| 岗位要求 | 项目实现 |
|----------|----------|
| 熟悉 Linux 操作系统 | ✅ 全程 CentOS 7 环境开发运行 |
| 熟悉 Shell 脚本 | ✅ check.sh / alert.sh / report.sh / cleanup.sh |
| 日常巡检工作 | ✅ 自动化巡检，覆盖CPU/内存/磁盘/网络/服务 |
| 告警处理 | ✅ 三级告警分级，CRIT/WARN/INFO |
| IDC 运行报告 | ✅ 自动生成 Shell 日报 + Python 统计报告 |
| 掌握编程语言 | ✅ Shell + Python 双语言 |
| 熟悉主流数据库 SQL | ✅ MySQL 存储告警日志，含索引优化 |
| 掌握 Docker | ✅ Dockerfile + Docker Compose 容器化部署 |

---

## License

MIT License
