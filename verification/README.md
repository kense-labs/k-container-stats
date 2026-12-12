# 有限域契约验证

- 实现提交 `d3898c19609a1f60d121f88eadee56e3c25b069f`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为解码至多 1 MiB 的 CRI v1 ContainerStatsResponse，按容器 ID 检查 CPU、内存、可写层和交换区的独立时间戳及可选 UInt64Value 计数器。使用协议字段号作为数组索引。CPU 累积值回落报告重置，不构造负差值。未解析 PSI、IO、标签及 Windows 消息。 通过本地 Unix 套接字调用 ContainerStats 和按沙箱筛选的 ListContainerStats。按调用方指定的最多 64 个完整 ID 排序，拒绝重复或缺失。未填充的可写层快照标记为缺失。 新增 Linux PodSandboxStats 与按沙箱 ID 筛选的 ListPodSandboxStats。解码整组 CPU、内存、进程数、默认网卡及至多 32 个接口，按预期 ID 发布容器明细。
- [独立判据及枚举](model.k) 生成 1306 个观察值，期望为真的有 115 个，为假的有 1191 个。
- 输入边界为三个采样时间、五种包装器、三个前态、两个身份与四个计数值。核对零与缺失、重复、损坏、时序和计数重置。另测文件重开、全部截断、四组计数及无符号 64 位上限。 另有 144 项列表顺序、身份、损坏和失败隔离及 64 项未缓存磁盘快照判定。未证明并发采样时刻一致或运行时正确性。 保留 568 项，新增 512 项沙箱和明细组合、192 项默认接口及同名统计一致性、34 项接口数量。未证明底层内核统计或运行时行为。
- 契约文件 SHA-256 为 `e286493d63e4f4004962ad6d15cc9584b416da874f2601188d749cfed570c4dc`。

## 结果

```text
states: 2611 generated, 1306 distinct, 0 left on queue, depth 2
actions (times enabled): Done=1305 Evaluate=1305
VERDICT: PASS
states: 2613 generated, 1307 distinct, 0 left on queue, depth 2
actions (times enabled): Done=1306 Evaluate=1306
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `if next.links[j].name[..] == item.name[..] { return 1; }` 改为 `if next.links[j].name.len == 0 { return 1; }` 后，第 1088 号观察值出现反例。预期 0，实际 1，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
