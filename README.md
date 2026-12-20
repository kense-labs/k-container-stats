# k-container-stats

K0975 · 容器资源统计 · **v0.2.0** · K `>=0.8.5` · [MIT](LICENSE) · [生态目录](https://github.com/kense-labs/kense/tree/main/ecosystem)

解码 CRI v1 容器与 Pod 沙箱统计 protobuf 并计算 CPU 差值，并新增面向 google/cadvisor/lib 的 Linux cgroup v2 cpu.stat、memory.current/max/stat 与 pids 解析及内存压力百分比计算。

## 架构与安装

根门面 [`container_stats.k`](container_stats.k) 暴露公开类型与 API，核心实现隔离在 [`internal/`](internal/) 目录。

在消费项目运行以下命令安装并锁定兼容版本，随后在源码中 `import container_stats;`：

```sh
k add kense-labs/k-container-stats --version "^0.2.0"
k lock
k audit
```

## 本地验证与版本演进

[实现](container_stats.k) · [端到端测试](tests/e2e.k) · [形式化验证与反例](verification/README.md) · [变更日志](CHANGELOG.md)

```sh
k task ci
# 或分步执行：
k install --locked --offline
k test --locked --offline
k verify
k build --locked --offline
k publish --dry-run
```

验证域：保留原 1306 项 CRI 容器与沙箱统计判据，新增 32 项 cgroup v2 cpu.stat 节流一致性判据及 32 项内存/进程数与压力百分比判据，共 1370 项。

[设计](DESIGN.md)、[接口草案](API.md)与[验收规划](ACCEPTANCE.md)保留立项约定；版本演进遵循 [SemVer 2.0.0](https://github.com/kense-labs/kense/blob/main/ecosystem/VERSIONING.md)。
