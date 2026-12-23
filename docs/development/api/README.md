<!-- doc-meta: kind=reference status=active -->
# API 参考手册（代码驱动自动生成）

[文档首页](../../README.md) · [成员对接接口清单](integration.md) · [文档编写指南](../README.md#文档维护)

本目录采用**两层解耦**维护项目 API 文档：

1. **手写语义与边界**保留在 [成员对接接口清单](integration.md)（架构分层、接入约束、快照结构、存档 v17 契约与禁止事项）。
2. **精确签名与路由清单**由 [api_doc_extractor.py](../../../tools/api_doc_extractor.py) 直接从源码抽取并写入本目录各页，通过 [sync_docs_generated.py](../../../tools/sync_docs_generated.py) 与 `check_docs_health.py --check-generated` 零漂移校验。

## 一、API 文档分册索引

<!-- GENERATED:BEGIN:api_overview -->
> 以下实时统计由 `python3 tools/sync_docs_generated.py` 自动生成。

| API 参考手册 | 代码信源 | 当前规模 |
| --- | --- | --- |
| [核心服务层 API](services.md) | `scripts/services/*.gd` | **18** 份服务 / **177** 个公开方法 |
| [跨层契约与只读门面 API](contracts.md) | `scripts/contracts/**/*.gd` | **27** 份契约 / **364** 个公开方法 |
| [玩法动作命令表](actions.md) | `scripts/models/actions/*_actions.gd` | **7** 个业务域 / **89** 个动作 ID |
| [共享 UI 原语 API](ui-primitives.md) | `UI` / `UIIcons` / `UIMotion` / `TweenSlots` / `Typography` | **5** 份门面 / **123** 个公开方法 |
| [内容编辑器 HTTP API](content-editor-http.md) | `tools/content_editor/server.py` | **12** 条本地 HTTP 路由 |
<!-- GENERATED:END:api_overview -->

## 二、如何维护与同步

- **增改公开接口时**：在源码函数或类上方用 Godot 原生 `##` 注释写清一句话职责与边界，保持 100% 静态类型参数与返回值注解。
- **同步文档**：修改 `scripts/services/`、`scripts/contracts/`、`scripts/models/actions/`、共享 UI 原语门面或 `tools/content_editor/server.py` 后运行：

```sh
python3 tools/sync_docs_generated.py
python3 tools/check_docs_health.py --check-generated
python3 tools/check_glossary.py --docs
```

- **禁止手改生成区**：各分册内 `<!-- GENERATED:BEGIN:... -->` 与 `<!-- GENERATED:END:... -->` 之间的内容全部由脚本覆盖，CI 与预提交钩子会自动拦截未同步的签名改动。
