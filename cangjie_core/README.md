# 仓颉纯内存规则演示（保留对照）

本目录保留的是上一阶段的最小仓颉 CLI：`cangjie_core/src/main.cj` 用 Cangjie 1.0.5 编写，数据全部在内存里，30 项规则检查通过。它不是 App 当前的后端。

**当前交付的后续端是 [cangjie_server](../cangjie_server/README.md)**：仓颉源码直接实现 HTTP、SQLite 访问和事务；App 通过 `@kit.NetworkKit` 调用它。不要再把这个 CLI 说成手机端正在使用的服务。

## 运行

在仓库根目录执行：

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\run-cangjie.ps1
```

脚本会调用 `cjc` 编译到 `cangjie_core/build/campus_core.exe` 并立即运行。本机已验证结果：**30 项检查全部通过，退出码 0**。

## 演示内容

- 学生报名成功，占用一个名额；重复报名被拒绝且不重复占名额。
- 满额报名被拒绝，名额不超发。
- 报名时间窗外无法报名；非学生不能报名。
- 截止前取消后名额归还，并且可以重新报名；截止后不能取消。
- 负责人权限：只能管理自己发布的活动。
- 负责人快速发布活动：默认现在开放报名、48 小时后截止、72 小时后开始。

## 边界

- 这是内存里的单进程规则演示，没有 HTTP 服务、没有接数据库、没有真实并发事务。它是新服务的规则对照/教学材料，不是 App 的运行时依赖。
- 新服务在 `cangjie_server/` 中独立实现同一套规则的 SQL 版本，不读取这个 CLI 的内存状态。
- 本期没有消息、统计、管理员、签到、导出。旧规划里的 PostgreSQL/GaussDB、云部署、鉴权等也没有做。
