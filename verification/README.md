# 有限域契约验证

- 实现提交 `aec747505bd6540c8961e1200c93d67cfb7237f4`，工具 `k v0.4.1-65-gaa152f5 (runtime ad0b647c1a57)`
- [端到端程序](../tests/e2e.k) 通过。验证范围为解码 CRI v1 容器与 Pod 沙箱统计 protobuf 并计算 CPU 差值，并新增面向 google/cadvisor/lib 的 Linux cgroup v2 cpu.stat、memory.current/max/stat 与 pids 解析及内存压力百分比计算。
- [独立判据及枚举](model.k) 生成 1370 个观察值，期望为真的有 125 个，为假的有 1245 个。
- 输入边界为保留原 1306 项 CRI 容器与沙箱统计判据，新增 32 项 cgroup v2 cpu.stat 节流一致性判据及 32 项内存/进程数与压力百分比判据，共 1370 项。
- 契约文件 SHA-256 为 `4bcce1b18372893caeb08219f07eb734409c936cd5ca991e05aee9f8d3a17263`。

## 结果

```text
states: 2739 generated, 1370 distinct, 0 left on queue, depth 2
actions (times enabled): Done=1369 Evaluate=1369
VERDICT: PASS
states: 2741 generated, 1371 distinct, 0 left on queue, depth 2
actions (times enabled): Done=1370 Evaluate=1370
VERDICT: PASS
```

TLC 穷举前 N−1 和全部 N 个观察值。每个编号由 K 测试程序的循环确定。每行包含编号、独立预期、实际判定与后置条件。模型校验判定相符且后置条件成立。检查对象是实际 K 代码在有限域内的结果表，不覆盖未枚举输入、真实并发交错、编译器正确性或外部服务行为。

## 反例

在临时副本把 `    if !has_usage || tmp.nr_throttled > tmp.nr_periods { return false; }` 改为 `    if !has_usage { return false; }` 后，第 1326 号观察值出现反例。预期 0，实际 1，后置条件 0。模型中反转 Observed 判断也触发 ContractHolds 违规。原始源码未被更改。

## 复核

运行 `k run tests/e2e.k` 和 `k run verification/model.k`。正式复核使用 kense 主仓库的 [验证脚本](https://github.com/kense-labs/kense/blob/main/ecosystem/verify.py) 和 dmoka/skills 的 model-check-design 工具。
