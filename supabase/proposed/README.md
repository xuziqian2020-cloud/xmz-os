# V0.3 SQL 实现候选

XMZADD 20261211。此目录是本地开发交付，未执行远程DDL、未创建/启动测试数据库，未创建Auth工具账号。原001–004迁移保持原文。

| 文件 | 用途 |
| --- | --- |
| 00_preflight.readonly.sql | 迁移前目录/ACL/策略/旧跨owner异常计数及迁移登记，只读 |
| 10_governance_schema.review.sql | 旧表增量、10张完整治理表、private工具目录、NOLOGIN发布角色 |
| 20_security_boundary.review.sql | 原30策略原表达式防漂移比较及工具隔离、22表ACL与默认权限收紧 |
| 30_governance_rpc.review.sql | 七个RPC、七类原表受控发布、不可变版本/编号/审计及回执约束 |
| 90_postflight.readonly.sql | 迁移后目录/有效权限/异常计数，只读 |
| 91_validate_constraints.review.sql | 在异常已核对为0后，独立事务VALIDATE旧行owner外键 |
| static-verification.json | 字段完整性、静态语法、旧文件指纹及未验证清单 |

父代理拥有40_storage文件，此目录清单不替代其Storage授权实现。网站接口和全部DTO详见docs/kb-init-001/sql-contract.md。

正式迁移必须由主代理用CLI生成当前时间戳文件，再按00→10→20→30→40→90的顺序审阅和应用。不要手造历史stamp，不重跑001–004，不repair仅SELECT 1的004登记。91是独立验收，不将NOT VALID误写成旧行已经通过。结构基线与旧迁移历史是两类证据。

执行前需保存schema-only数据库备份及00目录/ACL快照，备份由主代理负责，本文不读取认证信息。每个mutation候选均BEGIN/COMMIT、锁等待5秒；失败事务整体ROLLBACK。10还要求迁移角色postgres，禁止将角色接到不明成员关系。只有postgres具备发布角色SET ROLE用于维护，authenticated/anon/authenticator和工具不获成员关系；函数转移所有权时临时CREATE在30末尾收回。

恢复：事务未提交时ROLLBACK；某文件已提交而后续失败时先停后续写入、保留目录及新增治理记录，按失败点前向修正。已经产生正式版本后不得通过DROP新表或回放旧001–004恢复，以免丢失永久编号、审计及历史。需恢复备份时由平台管理流程核对备份时点、已提交新增记录与网站版本后执行。这里故意不附破坏式自动down脚本。

静态核验通过：PG17顶层SQL/SQL函数体、额外PG18 PL/pgSQL语法、10表全部字段逐项对照批准§7、原30策略表达式快照、7 public RPC、全部新函数显式REVOKE和XML等效COMMENT、旧四文件SHA256不变、UTF8典型乱码扫描。它们不证明实际对象绑定、平台授权、RLS、幂等、并发、界面或性能通过。没有运行SQL，也没有PGlite或其他DB环境。
