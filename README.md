# k-container-stats

K0975 · 容器资源统计 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

解码至多 1 MiB 的 CRI v1 ContainerStatsResponse，按容器 ID 检查 CPU、内存、可写层和交换区的独立时间戳及可选 UInt64Value 计数器。使用协议字段号作为数组索引。CPU 累积值回落报告重置，不构造负差值。未解析 PSI、IO、标签及 Windows 消息。 通过本地 Unix 套接字调用 ContainerStats 和按沙箱筛选的 ListContainerStats。按调用方指定的最多 64 个完整 ID 排序，拒绝重复或缺失。未填充的可写层快照标记为缺失。 新增 Linux PodSandboxStats 与按沙箱 ID 筛选的 ListPodSandboxStats。解码整组 CPU、内存、进程数、默认网卡及至多 32 个接口，按预期 ID 发布容器明细。

## 使用与验证

在消费项目运行 `k add kense-labs/k-container-stats` 和 `k lock`，然后在源码中使用 `import container_stats;`。

[实现](container_stats.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

三个采样时间、五种包装器、三个前态、两个身份与四个计数值。核对零与缺失、重复、损坏、时序和计数重置。另测文件重开、全部截断、四组计数及无符号 64 位上限。 另有 144 项列表顺序、身份、损坏和失败隔离及 64 项未缓存磁盘快照判定。未证明并发采样时刻一致或运行时正确性。 保留 568 项，新增 512 项沙箱和明细组合、192 项默认接口及同名统计一致性、34 项接口数量。未证明底层内核统计或运行时行为。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
