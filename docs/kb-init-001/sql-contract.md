# KB-INIT-001 V0.3 数据库与网站调用契约

XMZADD 20261211。状态：本地SQL实现候选，未执行数据库迁移、未进行真实Auth/RLS/并发回归。SQL位于supabase/proposed，不是已经应用的生产能力；旧001–004原文不变。

## RPC 与身份

所有7个函数位于public，返回jsonb；仅authenticated获得EXECUTE。调用者使用自己的普通Auth会话，owner、actor_kind、actor_user_id、actor_ref均由服务器派生。工具账号与owner不同；登记任意状态或live auth.users.raw_app_meta_data.xmz_actor_class=tool均永久视为工具。active、未过期和scope同时满足才可调用。未登记但标记tool、disabled/revoked/过期均拒绝，不能回退人类。

人类审核须live app_metadata.xmz_knowledge_publisher=true，且非工具。user_metadata、浏览器标记、学习审核资格不构成发布权限。工具没有发布角色成员关系、SET ROLE、原表读写权限或private目录读写权限。

| SQL签名 | 工具scope | 返回结构 |
| --- | --- | --- |
| xmz_knowledge_search(p_query jsonb DEFAULT '{}') | knowledge:read | {items: AssetSummary[]或AssetContent[], meta: SearchMeta} |
| xmz_asset_detail(p_asset_id uuid, p_revision bigint DEFAULT NULL) | knowledge:read | {item: AssetContent, meta:{source:'remote'}} |
| xmz_submit_proposal(p_payload jsonb, p_operation_id uuid) | knowledge:submit | ProposalReceipt |
| xmz_review_proposal(p_proposal_id uuid, p_decision text, p_reason text, p_expected_revision bigint) | 工具拒绝 | ReviewReceipt |
| xmz_submit_feedback(p_payload jsonb, p_operation_id uuid) | knowledge:feedback | FeedbackReceipt |
| xmz_knowledge_workspace() | 工具拒绝 | Workspace |
| xmz_changes(p_after bigint DEFAULT 0, p_limit integer DEFAULT 100) | knowledge:read | {items: Change[],meta:ChangeMeta} |

不接受owner/user_id/actor_ref/审核人或发布状态入参。全部search_path固定为空、对象全限定。七个public函数SECURITY DEFINER、所有者为NOLOGIN/NOBYPASSRLS发布角色；Auth目录查询由postgres所有的窄权限private helper完成，发布角色不获auth.users整表SELECT。

## 枚举与可见性

- EntityKind：project / work_plan / knowledge / prompt / file / diagram / report。
- ReviewState：legacy_unassessed / pending / in_review / approved / rejected。
- PublicationState：legacy_unassessed / pending / published / archived。
- VerificationState：unverified / verified_scope / contradicted / stale。
- OriginContext：current / historical / legacy_unknown。
- ProposalKind：create / update / link / archive / merge。
- ProposalState：pending / in_review / approved / rejected / conflict / applied / cancelled。
- EvidenceKind：reported / tested / observed / counterexample / reference。
- FeedbackResult：helpful / failed / unclear / outdated。
- ActorKind：human / agent / system；RPC只派生human或agent，system预留管理流程。
- Knowledge subtype：achievement / development_experience / bug_experience / tip / summary / failure_case / shared_method / standard / mcp / skill / agent / open_source_research / technical_knowledge；可空。
- work_plan subtype：requirement / bug / custom；其他实体subtype可空或等于entity_kind。

搜索和详情共同要求owner匹配、registry.review_state=approved、publication_state=published、对应正式version存在且快照也是approved+published。归档后旧版本详情同样拒绝。不会因猜中UUID或永久编号放宽可见性。所有7实体使用同一正式列表；尚未纳管的旧实体保留原页面能力，不能被冒充成已审核知识。

## 搜索输入与DTO

SearchQuery只接受以下键，未知键拒绝：keyword?:string（最多256字符；空白分词、字面量AND）；entity_kind?:EntityKind；subtype?:string；category?:string；project_id?:UUID；software?:string；software_version?:string；verification_state?:VerificationState；permanent_id?:string（逐字精确）；asset_id?:UUID；limit?:integer（1–100，默认30）；offset?:integer（0–10000，默认0）；view?:'summary'|'content'（默认summary）；literal?:boolean（默认false，为true时完整keyword作为单个字面串，适合完整错误消息/代码标识符）。整个query上限4096 UTF8字节。出现的keyword、全部文本filter、view及UUID键必须是JSON string；literal必须是JSON boolean；limit/offset必须是JSON integer number，不接受字符串数字、小数、对象、数组或null。UUID在字符串类型核验后转换，畸形UUID拒绝；可选字段请省略，不能用null代替。

literal=false按空白分词后字面量AND，literal=true不按空白拆词。关键词支持中文单字/短词、百分号和下划线原字匹配；不拼接SQL、不调用FTS语法。keyword恰好等于永久编号或registry UUID时优先匹配。排序：精确编号/UUID1000、完整关键词命中标题100/标签80/正文30/证据10/范围5，verified_scope另加20；随后updated_at倒序、asset_id。AND分词可跨标题/标签/正文/证据/范围命中，匹配原因是exact_identifier / approved_listing / literal / literal_and。

AssetSummary完整字段：asset_id:UUID；entity_kind:EntityKind；subtype:string|null；identifiers:{namespace:string,permanent_id:string,identifier_role:'primary'|'alias'}[]；title:string；summary:string（最多400字符）；category:string|null；tags:string[]|null；project_id:UUID|null；review_state:'approved'；publication_state:'published'；verification_state:VerificationState；scope:Scope；details:Details；revision:bigint（JSON数字）；content_hash:string（远程该获准版本的64位小写SHA256，缓存原值保存，禁止本地以其他JSON排序重算代替）；published_at:ISO时间；origin_context:OriginContext；event_at:ISO时间|null；sources:SourceSummary[]；source:'remote'。搜索项目再增加match_score:number和match_reason:string；详情不增加匹配字段。指定旧revision时，subtype与body/content_hash均取该revision不可变快照，不使用registry的当前subtype。

AssetContent在AssetSummary上增加content:string，以及approved_fields:Body（按下述固定实体白名单，额外剔除storage_path/local_path/git_url/source_person/source_department）。文件只返回批准的名称、类型、大小与说明，不直接返回内部Storage路径。content优先原content，其次description/mermaid_content/remark；所有正文来自审核版本快照，原业务表仍是当前唯一可编辑正文，版本只读追加。

SourceSummary完整字段：source_code:string；display_label:string；approved_summary:string|null；evidence_code:string；evidence_kind:EvidenceKind；summary:string；scope:Scope。不返回源会话、消息、原SRC/LOC、绝对路径、原始指纹、账号或密钥。

Scope只允许environment/software/software_version/system/module/platform/valid_from/valid_until/limitations键；Details只允许purpose/prerequisites/limitations/official_url/license/tool_version/protocol/interfaces/canonical_asset_id键，其中canonical_asset_id只由merge审核服务填写，提案不能直接提交。它们是获准描述，不是任意执行配置，不保存第二份正文。

SearchMeta：source:'remote'；query_mode:'literal'|'literal_and'；limit:number；offset:number；total:number；has_more:boolean；view:'summary'|'content'。

## 提案输入与回执

ProposalPayload精确键：proposal_kind:ProposalKind；entity_kind:EntityKind；reason:string（必填非空白，最多2000字符）；target_asset_id?:UUID；base_revision?:bigint；existing_entity_id?:UUID；body?:Body；governance?:Governance；identifiers?:IdentifierInput[]；evidence?:EvidenceInput[]；link?:LinkInput；merge?:{target_asset_id:UUID}。完整序列化载荷最多65536 UTF8字节。

create要求target_asset_id为空、base_revision为0（可省略），existing_entity_id仅人类可传，用于保留原业务UUID并首次纳管；该场景body必须显式包含该实体完整白名单字段（可空字段也要明确null），避免旧source或其他未核对字段被顺带发布；不传时新建原表实体。update/link/archive/merge要求target_asset_id和base_revision；提案只进pending，不直接改正文。工具只能修改自己获准owner的当前正式可见资产；不能指定owner、审核人、revision、published/verified等系统结果。所有7实体create/update/archive均有固定分支实现。link和merge只允许本文列出的语义。

Body精确白名单（update为稀疏补丁，缺失保留旧值；显式null依原字段约束处理）：

| entity_kind | 允许字段 | 正式审核时必填非空 |
| --- | --- | --- |
| project | name,code,description,tech_stack,project_type,status | name |
| work_plan | project_id,type,title,description,priority,status,progress,start_date,due_date,completed_at,requirement_background,acceptance_criteria,bug_severity,bug_symptom,bug_error_message,bug_reason,bug_solution,review_summary,tags,record_context,source_status,status_quality | project_id,type,title,status,record_context,status_quality |
| knowledge | project_id,title,content,category,tags,source | title |
| prompt | project_id,title,content,model_scope,scene,version,rating,tags,is_favorite | title,content |
| file | project_id,file_name,file_type,file_size,storage_path,remark | file_name,file_type,storage_path |
| diagram | project_id,title,description,mermaid_content,process_type,tags | title,mermaid_content |
| report | template_id,title,type,date_range,content,project_id,period_start,period_end,timezone,data_cutoff_at,coverage | title,type,content,period_start,period_end,timezone,data_cutoff_at,coverage |

Body类型：tags/tech_stack为string[]|null（最多200项）；progress/rating非负integer；file_size非负bigint；is_favorite为boolean；coverage为对象；其余是string|null，UUID/日期/时间需可解析到目标类型。正文不使用LINQ或新正文表。所有项目、模板、资产、来源关联以同owner复合FK强制隔离。

work_plan.record_context=current/historical/legacy_unknown；status_quality=recognized/unmapped/legacy_unassessed。current要求recognized；recognized只接受进行中/已完成/已拒绝；unmapped要求status=待确认、progress/completed_at为空。record_context须与governance.origin_context一致；没有明示上下文的新建默认legacy_unknown，不猜当前。progress若有值须0–100。历史转当前必须是独立人工审核修订；旧状态绝不批量改写。

file.storage_path正式新格式为storage:user-files/<owner_uuid>/<object_uuid>，两段均为规范UUID，不带扩展名。旧URL/data/local/相对路径不自动回写；本版明确限制：旧文件首次正式纳管必须由人类显式提供已存在且获准的新规范定位符，否则拒绝发布，原旧行保持原样。这只校验获准引用，不上传文件字节、不替代Storage策略。report周期是[period_start,period_end)，结束必须晚于开始，timezone必须存在于服务器时区目录。coverage只允许total_count/fetched_count/truncated/rules_version/filters/notes，前两项非负整数且fetched≤total，truncated为boolean，rules_version非空白；必须真实说明分页与截断。旧报告新增列保持空，不猜填日期、时区或统计口径。

Governance：subtype?:string|null；scope?:Scope；details?:Details；origin_context?:OriginContext；event_at?:ISO时间|null；verification_request?:VerificationState。verification_request只是请求，由人类approve时作出决定；verified_scope要求scope非空且同资产存在未撤销tested/observed证据，证据scope包含资产scope。改正文默认退回unverified，除非人类明确批准请求且证据成立；reported/reference不自动变成已验证。

IdentifierInput：namespace:string；permanent_id:string（逐字符保留，最多200字符）；identifier_role?:primary|alias（默认alias）。每提案最多50项；永久编号不能改绑其他资产，永久映射不可更新删除，同资产可多编号；禁止以原SRC-/LOC-来源号冒充业务资产编号。

EvidenceInput：source_id:UUID（必须已经在同owner获准来源目录）；evidence_code:string；evidence_kind:EvidenceKind；summary:string非空；evidence_at?:ISO时间|null；scope?:Scope。最多50项。同一证据可支持多个不同资产或关系；重试同subject、同code不覆盖不同证据内容。此版本提案能追加资产证据；来源目录、关系证据与获准批次的管理写入口未向普通RPC开放（批次表及子项具有幂等唯一键、回执一致性和同事务审计约束，尚无公开批次执行器），需要单独受控管理流程，不能直接用raw表写入替代。

LinkInput只能二选一：新增{target_asset_id:UUID或target_source_id:UUID,relation_type:string}；撤销{revoked_relation_id:UUID}。新增目标资产必须同owner且approved+published，来源目标必须是同owner已批准来源；relation_type仅related_to/depends_on/derived_from/supports/contradicts/documents/uses/references。不能自关联。撤销只允许锚点target_asset_id作为source的governed关系，保留revoked_at墓碑。所有link动作给锚点增加版本与审计。

merge明确表示人工合并判定：目标须同owner、同entity_kind且approved+published；源归档、保留源原实体和全部编号/版本，details.canonical_asset_id指向目标，新增merged_into关系。不会物理删除、自动转移编号或按相似标题合并。

ProposalReceipt完整字段：proposal_id:UUID；state:ProposalState；base_revision:bigint；applied_revision:bigint|null；idempotent:boolean。相同owner+operation_id同完整载荷返回原回执；异载荷报XMZ_OPERATION_PAYLOAD_CONFLICT，无覆盖。

## 审核与反馈

Review入参decision仅approve/reject，reason非空最多2000字符，expected_revision必须等于提案base_revision和当前registry版本。create为0。approve在owner advisory_xact_lock内锁提案/资产/业务行，写原正文、registry、不可变version、编号/证据/关系、proposal及audit；任一步失败整笔事务回滚。过期版本持久化state=conflict，不覆盖正文。reject不生成正式版本。

ReviewReceipt：proposal_id:UUID；state:'applied'|'rejected'|'conflict'；asset_id:UUID|null；revision:bigint|null；idempotent:boolean；首次成功另含entity_id:UUID；conflict另含current_revision:bigint。重复approve/reject返回已完成结果，不重复写版本；冲突需基于新版本重新提案。审核后的最终状态采用applied，approved词表保留但不作为应用成功回执。

FeedbackPayload只允许asset_id:UUID；target_revision:bigint≥1；result:FeedbackResult；scope?:Scope；feedback_text?:string|null；evidence_id?:UUID。上限16384 UTF8字节。资产与该具体版本须满足正式可见规则；证据必须未撤销，且支持该资产或有效关系的任一端。FeedbackReceipt：feedback_id:UUID；asset_id:UUID；target_revision:bigint；idempotent:boolean。幂等比较规范化全部业务字段，不接受同号异载荷。反馈只追加，不改正文、审核或验证状态。

## 工作台与增量

Workspace：proposals:WorkspaceProposal[]；counts:{assets,published,archived,legacy_unassessed,verified_scope:number}；permissions:{can_submit:boolean,can_review:boolean}；meta:{source:'remote',queue_limit:200,queue_total:number}。WorkspaceProposal完整字段：proposal_id,target_asset_id,base_revision,proposal_kind,entity_kind,payload,reason,state,created_at,actor_kind,review_reason；仅本人pending/in_review/conflict，created_at升序最多200项。can_review仅来自live发布资格，界面显示不代替服务器检查。

Change：change_seq:bigint；event_type:asset_published|asset_archived|asset_merged|relation_linked|relation_revoked；asset_id:UUID；revision:bigint；details:{proposal_id:UUID,relation_id?:UUID,target_asset_id?:UUID,target_source_id?:UUID,publication_state:PublicationState}；created_at:ISO时间。ChangeMeta：source:'remote'；next_after:bigint；limit:number；has_more:boolean。p_limit为1–500。只输出有approved正式version的增量及归档墓碑，不输出提案、反馈、草稿或原日志。change_seq在owner事务锁内分配，锁持有至提交；不能用identity/sequence或updated_at代替。客户端保存next_after继续请求，空页保持原游标。

## SQL交付与验收限制

候选执行顺序：00_preflight（只读，保存结果）→10_governance_schema→20_security_boundary→30_governance_rpc→父代理40_storage→90_postflight（只读）。所有mutation文件BEGIN/COMMIT。正式CLI迁移文件须由主代理使用当前CLI生成；不得手造历史timestamp、重跑001–004或repair那条仅SELECT 1的004登记。

跨owner旧FK使用NOT VALID，新写仍校验；91_validate_constraints是独立事务的后续验收，只有00/90异常计数为0并人工核对后才执行。异常只列出计数/待处理清单，不修数据、不造默认项目、不删除旧关系。未执行VALIDATE前，不能宣称旧行均符合owner约束。

10表字段严格来自批准设计§7，private.integration_clients来自安全方案。原22业务表权限只收回anon全部及authenticated的TRUNCATE/REFERENCES/TRIGGER/MAINTAIN；现CRUD/service/platform保持，30原策略原表达式加NOT is_tool_actor并改TO authenticated，存在漂移立即中止。单个rls_auto_enable函数收回普通EXECUTE；不全局撤平台函数。所有新函数在同事务显式REVOKE PUBLIC/anon，按需GRANT。

恢复优先使用迁移前备份及前后目录/ACL快照。候选结构在真实业务已经发布后不可简单DROP，否则丢失版本、编号和审计；不要提供破坏式自动down脚本。迁移事务未提交时ROLLBACK即可；提交后先停写、保留新增治理记录、按具体失败点做前向修正。SQL文件不是数据库备份。

未运行项目：真实PostgreSQL对象解析/权限安装、两个人类owner及工具Auth/RLS、撤销旧JWT、并发提交交错、网站端到端、Storage HTTP、性能EXPLAIN。WASM语法解析和字段/权限静态核对只证明文本结构，不证明上述行为通过。没有建立或启动任何数据库测试环境。

文档依据：[PG17 RLS](https://www.postgresql.org/docs/17/ddl-rowsecurity.html)、[ALTER TABLE / NOT VALID](https://www.postgresql.org/docs/17/sql-altertable.html)、[ALTER FUNCTION所有权前置](https://www.postgresql.org/docs/17/sql-alterfunction.html)、[事务级advisory lock](https://www.postgresql.org/docs/17/explicit-locking.html)。
