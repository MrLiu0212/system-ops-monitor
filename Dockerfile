# ============================================================
# Dockerfile
# 功能说明：将巡检服务容器化
#           基于 CentOS 7，包含 Shell/Python 运行环境
# 对应任务：第三阶段 任务3.3
# 构建命令：docker build -t ops-monitor .
# 运行命令：docker run --name ops-monitor ops-monitor
# ============================================================

# ── 基础镜像：使用 CentOS 7，与虚拟机环境一致
FROM centos:7

# ── 镜像元信息（面试时体现规范意识）
LABEL maintainer="ops-monitor"
LABEL description="Linux系统健康巡检平台"
LABEL version="1.0"

# ── 换国内源加速（CentOS 7 默认源在国内很慢）
RUN sed -i 's/mirrorlist/#mirrorlist/g' /etc/yum.repos.d/CentOS-*.repo && \
    sed -i 's|#baseurl=http://mirror.centos.org|baseurl=https://vault.centos.org|g' \
        /etc/yum.repos.d/CentOS-*.repo

# ── 安装系统依赖
# procps-ng：提供 top、ps 等命令（巡检脚本需要）
# net-tools：提供 netstat（网络检测用）
# iproute：提供 ss 命令（端口检测用）
# iputils：提供 ping 命令（网络连通性检测）
# mysql：提供 mysql 客户端（写入告警数据库）
# python3 + pip：运行数据统计脚本
# cronie：提供 crontab 定时任务
RUN yum install -y \
        procps-ng \
        net-tools \
        iproute \
        iputils \
        mysql \
        python3 \
        python3-pip \
        cronie \
        which \
    && yum clean all \
    && rm -rf /var/cache/yum

# ── 安装 Python 依赖
# pymysql：Python 连接 MySQL 的库
RUN pip3 install --no-cache-dir pymysql -i https://pypi.tuna.tsinghua.edu.cn/simple

# ── 创建项目目录结构
# 容器内的工作目录统一放在 /app
RUN mkdir -p /app/scripts \
             /app/python \
             /app/logs \
             /app/docs/screenshots

# ── 设置工作目录
WORKDIR /app

# ── 复制项目文件到容器内
# 顺序：先复制不常变的文件，利用 Docker 层缓存加速重复构建
COPY scripts/  /app/scripts/
COPY python/   /app/python/
COPY sql/      /app/sql/

# ── 给所有 Shell 脚本赋予执行权限
RUN chmod +x /app/scripts/*.sh

# ── 配置定时任务
# 把 cron 任务写入系统 crontab，容器启动后自动运行巡检
RUN echo "0 * * * * /bin/bash /app/scripts/check.sh >> /app/logs/cron.log 2>&1" \
        >> /etc/crontab

# ── 容器启动命令
# 1. 先手动执行一次巡检，确认环境正常
# 2. 再启动 crond 服务保持前台运行（-n 表示前台，容器不会退出）
CMD ["/bin/bash", "-c", \
     "echo '容器启动，执行首次巡检...' && \
      bash /app/scripts/check.sh && \
      echo '启动定时任务服务...' && \
      crond -n"]
