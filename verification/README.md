# 有限域契约验证

- 实现提交 `aa2de13305b0cf789305afb7aad19db9169156db`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为解码至多 1 MiB 的 CRI v1 ContainerStatsResponse，按容器 ID 检查 CPU、内存、可写层和交换区的独立时间戳及可选 UInt64Value 计数器。使用协议字段号作为数组索引。CPU 累积值回落报告重置，不构造负差值。未解析 PSI、IO、标签及 Windows 消息，不直接发起运行时 RPC。
- [独立判据及枚举](model.k) 生成 360 个观察值，期望为真的有 72 个，为假的有 288 个。
- 输入边界为三个采样时间、五种包装器、三个前态、两个身份与四个计数值。核对零与缺失、重复、损坏、时序和计数重置。另测文件重开、全部截断、四组计数及无符号 64 位上限。未在真实容器上对照统计。
- 契约文件 SHA-256 为 `7213f2be73e427da6cc1daaa9a51205f3c9b1c352816ea0312a7f5cb7bcaac9b`。

## 结果

```text
states: 719 generated, 360 distinct, 0 left on queue, depth 2
actions (times enabled): Done=359 Evaluate=359
VERDICT: PASS
states: 721 generated, 361 distinct, 0 left on queue, depth 2
actions (times enabled): Done=360 Evaluate=360
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `b.value < a.value` 改为 `b.value <= a.value` 后，第 302 号观察值出现反例。预期 1，实际 1，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
