-- ============================================================
-- 文件名称：init.sql
-- 功能说明：初始化数据库表结构（告警日志表）
-- 开发阶段：第二阶段 任务2.4
-- ============================================================

-- 创建数据库（如果不存在）
CREATE DATABASE IF NOT EXISTS ops_monitor DEFAULT CHARSET utf8mb4;

USE ops_monitor;

-- 创建告警日志表（待开发阶段填充完整字段）
CREATE TABLE IF NOT EXISTS alert_log (
    id INT AUTO_INCREMENT PRIMARY KEY COMMENT '自增主键',
    created_at DATETIME DEFAULT NOW() COMMENT '告警时间'
) COMMENT='系统告警日志表';
