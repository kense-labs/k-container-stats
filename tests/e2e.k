import std;
import container_stats from "..";
import os;
fn main() {
    let attrs = "\x0a\x03\x0a\x01a";
    let cpu = "\x12\x08\x08\x01\x12\x02\x08\x64\x1a\x00";
    let mem = "\x1a\x06\x08\x01\x12\x02\x08\x7f";
    let disk = "\x22\x06\x08\x01\x1a\x02\x08\x20";
    let swap = "\x2a\x04\x08\x01\x1a\x00";
    let data = str("\x0a\x25", attrs, cpu, mem, disk, swap);
    let path = str("stats-", random_seed()); var raw = str(""); assert(write_file(path, data) && read_file(path, raw) && delete_file(path));
    var a = container_stats::Sample { .. }; assert(container_stats::read_stats(raw, "a", a) == 0);
    assert(a.cpu.values[2].value == 100 && a.cpu.values[3].present && a.cpu.values[3].value == 0 && a.memory.values[2].value == 127);
    assert(a.writable.values[3].value == 32 && a.swap.values[3].present && !a.swap.values[2].present);
    for i in raw.len { assert(container_stats::read_stats(raw[..i], "a", a) != 0 && a.cpu.values[2].value == 100); }
    var b = container_stats::Sample { .. };
    assert(container_stats::read_stats(str("\x0a\x15", attrs, "\x12\x0e\x08\x02\x12\x0a\x08\xff\xff\xff\xff\xff\xff\xff\xff\x7f"), "a", b) == 0);
    var d = container_stats::Delta { .. }; assert(container_stats::cpu_delta(a, b, d) == 0 && !d.reset && d.elapsed == 1 && d.cpu_ns == 9223372036854775707);
    assert(container_stats::stats_diagnostic(4) == "missing counter"); assert(container_stats::read_stats(str("\x0a\x16", attrs, "\x12\x0f\x08\x03\x12\x0b\x08\xff\xff\xff\xff\xff\xff\xff\xff\xff\x01"), "a", a) == 0);
    assert(container_stats::cpu_delta(b, a, d) == 0 && d.cpu_ns == (1 as u64) << 63);
    var list: container_stats::Sample[>..] = [];
    let pair = str(raw, "\x0a\x05\x0a\x03\x0a\x01b");
    assert(container_stats::read_list(pair, ["b", "a"], list) == 0 && list.len == 2 && list[0].id[..] == "b" && list[1].cpu.values[2].value == 100);
    assert(container_stats::read_list(pair, ["a", "c"], list) == 7 && list.len == 2 && list[0].id[..] == "b");
    assert(container_stats::fetch_pod("", "pod", ["a", "a"], 100, list) == 2 && list.len == 2);
    assert(container_stats::fetch("", "a", 100, b) == 6 && b.cpu.time == 2);
    let empty: const u8[:][0] = [];
    assert(container_stats::read_list("", empty, list) == 0 && list.len == 0);
    print("E2E OK");
}
