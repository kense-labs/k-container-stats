# k-container-stats

K0975 · 容器资源统计 · **实验性实现** · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

解码 CRI v1 容器与 Pod 沙箱统计 protobuf 并计算 CPU 差值，并新增面向 google/cadvisor/lib 的 Linux cgroup v2 cpu.stat、memory.current/max/stat 与 pids 解析及内存压力百分比计算。

## 使用与验证

在消费项目运行 `k add kense-labs/k-container-stats` 和 `k lock`，然后在源码中使用 `import container_stats;`。

[实现](container_stats.k) · [端到端示例](tests/e2e.k) · [验证记录与反例](verification/README.md)

~~~sh
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
~~~

保留原 1306 项 CRI 容器与沙箱统计判据，新增 32 项 cgroup v2 cpu.stat 节流一致性判据及 32 项内存/进程数与压力百分比判据，共 1370 项。

[设计](DESIGN.md)、[接口草案](API.md)和[验收规划](ACCEPTANCE.md)保留立项时的约定。已验证边界以当前证据为准。
