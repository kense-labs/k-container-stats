# CRI v1 容器统计

- fetch(socket, id, ms, out) 通过本地 Unix 套接字查询 ContainerStats。使用完整容器 ID，ms 为连接后的 1–60000 毫秒超时。
- fetch_pod(socket, sandbox, ids, ms, out) 按完整沙箱 ID 调用 ListContainerStats。调用方提供预期容器集合，最多 64 个，允许空集合。响应必须包含每个 ID 恰好一次，按 ids 顺序发布。已退出但尚未移除的容器可能仍有记录。
- read_stats(response, expected, out) 和 read_list(raw, ids, out) 接受离线 protobuf 字节，最大 1 MiB。实时回复上限 65530 字节。网络接口的 ID 为 1–256 字节 ASCII 字母、数字、点、连字符或下划线。
- Sample 含 id、cpu、memory、writable 和 swap。Usage.time 为纳秒时间戳，values 按 CRI 字段号索引，present 区分零与缺失。containerd 缓存就绪前仅返回文件系统标识和两个空计数包装器，可写层按无采样处理。无任务的记录可能缺少 CPU 和内存。
- cpu_delta(before, after, out) 计算同一容器两次采样间的时间和累积 CPU 纳秒差。回退时设置 reset，不做无符号下溢。

返回 0 表示成功。stats_diagnostic 解释非零结果。1 为格式错误，2 为身份错误，3 为时间错误，4 为计数器缺失，5 为尺寸错误，6 为运行时调用失败，7 为回复集合不匹配。失败保留原输出。未覆盖 PSI、IO、Windows 和流式 RPC。

## Linux Pod 聚合统计

fetch_sandbox(socket, sandbox, ids, ms, out, rows, list) 默认调用 PodSandboxStats。可选的末参数 list 为 true 时使用带完整沙箱 ID 过滤器的 ListPodSandboxStats。read_sandbox(raw, expected, ids, out, rows) 对同一格式的单项回复离线解码。两种请求均要求恰好一个匹配的沙箱及完整的容器 ID 集合。空列表返回 7，运行时调用失败返回 6，原有聚合值和明细均保留。

Sandbox 的 cpu、memory 和 process 按 CRI 字段号访问，process.values[2] 表示进程数。network.time 为网络统计时间，primary 为默认接口，links 的前 count 项为接口列表，最多 32 项。接口名称为 1–63 个受支持的 ASCII ID 字符。同名默认接口与列表条目的四个收发计数器必须一致，不应将默认接口重复计入总流量。缺失的指标组时间为 0，计数器 present 为 false。

每次调用只查询一个沙箱。containerd 需要 Linux 沙箱配置指定实际的父 cgroup 才能生成整组统计。未支持流式传输、任意多沙箱列表、PSI、IO 和 Windows。

## Linux cgroup v2 与内存压力解析（github.com/google/cadvisor/lib）

- `parse_cgroupv2_cpu_stat(text, out)`：解析 `cpu.stat` 键值行（`usage_usec`、`user_usec`、`system_usec`、`nr_periods`、`nr_throttled`、`throttled_usec`），拒绝重复键、非法整数以及 `nr_throttled > nr_periods` 的不一致采样。
- `parse_cgroupv2_mem(current_txt, max_txt, stat_txt, out)`、`parse_cgroupv2_pids(current_txt, max_txt, out)`、`mem_pressure_pct(s)`：解析 `memory.current`/`memory.max`（含 `max` 无上限）/`memory.stat` 与 `pids.current`/`pids.max`，计算 0..100 内存压力百分比（无上限返回 `-1`）。
