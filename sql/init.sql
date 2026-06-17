-- ============================================================
-- 文件名称：init.sql
-- 功能说明：初始化数据库表结构
--           Docker Compose 启动时自动执行此文件
-- ============================================================

-- 切换到目标数据库
USE ops_monitor;

-- 创建告警日志表（IF NOT EXISTS 避免重复创建报错）
CREATE TABLE IF NOT EXISTS alert_log (
    id           INT AUTO_INCREMENT PRIMARY KEY COMMENT '自增主键',
    check_time   DATETIME     NOT NULL           COMMENT '巡检时间',
    host_name    VARCHAR(64)  NOT NULL           COMMENT '主机名',
    alert_level  VARCHAR(10)  NOT NULL           COMMENT '告警级别：INFO/WARN/CRIT',
    alert_type   VARCHAR(32)  NOT NULL           COMMENT '告警类型：CPU/内存/磁盘/网络/服务',
    alert_msg    VARCHAR(255) NOT NULL           COMMENT '告警详细内容',
    metric_value VARCHAR(16)  DEFAULT NULL       COMMENT '指标数值，如 85.3%',
    created_at   DATETIME     DEFAULT NOW()      COMMENT '记录创建时间',
    -- 建立索引，加快按时间和级别查询的速度
    INDEX idx_check_time  (check_time),
    INDEX idx_alert_level (alert_level),
    INDEX idx_host_name   (host_name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='系统巡检告警日志表';
