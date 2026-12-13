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
    pod_checks();
    var cg = container_stats::CgroupV2Stats { .. };
    assert(container_stats::parse_cgroupv2_cpu_stat("usage_usec 50000\nuser_usec 30000\nsystem_usec 20000\nnr_periods 100\nnr_throttled 5\nthrottled_usec 4000\n", cg));
    assert(cg.usage_usec == 50000 && cg.nr_throttled == 5);
    assert(!container_stats::parse_cgroupv2_cpu_stat("usage_usec 10\nnr_periods 5\nnr_throttled 6\n", cg));
    assert(container_stats::parse_cgroupv2_mem("750\n", "1000\n", "anon 500\nfile 250\n", cg));
    assert(container_stats::mem_pressure_pct(cg) == 75 && cg.mem_anon == 500);
    assert(container_stats::parse_cgroupv2_pids("12\n", "max\n", cg) && cg.pids_unlimited && cg.pids_current == 12);
    print("E2E OK");
}

fn pod_checks() {
    let link = "\x0a\x04eth0\x12\x02\x08\x05\x1a\0\x22\x02\x08\x06\x2a\0";
    var net = str("\x08\x03"); container_stats::field(net, 18, link); container_stats::field(net, 26, link);
    var linux = str("\x0a\x04\x08\x02\x12\0\x12\x06\x08\x03\x12\x02\x08\x09");
    container_stats::field(linux, 26, net);
    linux.append("\x22\x06\x08\x04\x12\x02\x08\x01\x2a\x05\x0a\x03\x0a\x01a");
    var pod = str("\x0a\x03\x0a\x01p"); container_stats::field(pod, 18, linux);
    var raw = str(""); container_stats::field(raw, 10, pod);
    var sample = container_stats::Sandbox { .. }; var rows: container_stats::Sample[>..] = [];
    assert(container_stats::read_sandbox(raw, "p", ["a"], sample, rows) == 0);
    assert(sample.cpu.time == 2 && sample.cpu.values[2].present && sample.memory.values[2].value == 9 && sample.process.time == 4);
    assert(sample.network.primary.rx_bytes.value == 5 && sample.network.links[0].tx_bytes.value == 6);
    for i in raw.len {
        assert(container_stats::read_sandbox(raw[..i], "p", ["a"], sample, rows) != 0 && rows.len == 1 && rows[0].id[..] == "a" && sample.network.count == 1);
    }
    assert(container_stats::fetch_sandbox("", "p", ["a"], 100, sample, rows) == 6 && sample.id[..] == "p");
}
