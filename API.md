# CRI v1 容器统计

- fetch(socket, id, ms, out) 通过本地 Unix 套接字查询 ContainerStats。使用完整容器 ID，ms 为连接后的 1–60000 毫秒超时。
- fetch_pod(socket, sandbox, ids, ms, out) 按完整沙箱 ID 调用 ListContainerStats。调用方提供预期容器集合，最多 64 个，允许空集合。响应必须包含每个 ID 恰好一次，按 ids 顺序发布。已退出但尚未移除的容器可能仍有记录。
- read_stats(response, expected, out) 和 read_list(raw, ids, out) 接受离线 protobuf 字节，最大 1 MiB。实时回复上限 65530 字节。网络接口的 ID 为 1–256 字节 ASCII 字母、数字、点、连字符或下划线。
- Sample 含 id、cpu、memory、writable 和 swap。Usage.time 为纳秒时间戳，values 按 CRI 字段号索引，present 区分零与缺失。containerd 缓存就绪前仅返回文件系统标识和两个空计数包装器，可写层按无采样处理。无任务的记录可能缺少 CPU 和内存。
- cpu_delta(before, after, out) 计算同一容器两次采样间的时间和累积 CPU 纳秒差。回退时设置 reset，不做无符号下溢。

返回 0 表示成功。stats_diagnostic 解释非零结果。1 为格式错误，2 为身份错误，3 为时间错误，4 为计数器缺失，5 为尺寸错误，6 为运行时调用失败，7 为回复集合不匹配。失败保留原输出。未覆盖 PSI、IO、Windows 和流式 RPC。
