# system-ops-monitor

> Linux 系统健康巡检平台

## 项目简介

本项目为机房运维/存储资源运维求职项目，实现系统健康巡检、告警分级、自动报告生成等核心运维功能。

## 技术栈

- Linux / CentOS 7
- Shell 脚本
- Python 3
- MySQL（Docker 容器）
- Docker / Docker Compose

## 目录结构

```
system-ops-monitor/
├── README.md              # 项目说明文档
├── docker-compose.yml     # 一键部署配置
├── Dockerfile             # 容器化配置
├── scripts/               # Shell脚本目录
│   ├── check.sh           # 系统巡检主脚本
│   ├── alert.sh           # 告警处理脚本
│   └── report.sh          # 日报生成脚本
├── python/                # Python脚本目录
│   ├── collect.py         # 数据采集
│   └── report.py          # 报告生成
├── sql/                   # 数据库脚本
│   └── init.sql           # 初始化建表SQL
├── docs/                  # 文档目录
│   └── screenshots/       # 运行截图
└── logs/                  # 日志目录（本地）
```

## 运行方法

（待补充）

## 演示截图

（待补充）
