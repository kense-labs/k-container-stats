import std;
import container_stats from "..";
fn law(index: i64, expected: bool, actual: bool, post: bool) {
    print(index, " ", if expected { 1 } else { 0 }, " ", if actual { 1 } else { 0 }, " ", if post { 1 } else { 0 });
}
fn main() {
    var k = 0;
    for stamp in 3 { for mode in 5 { for prior in 3 { for identity in 2 { for value in 4 {
        var cpu = str("\x08"); cpu.push(stamp as u8);
        if mode == 1 { cpu.append("\x12\x00"); }
        if mode == 2 { cpu.append("\x12\x02\x08"); cpu.push(value as u8); }
        if mode == 3 { cpu.append("\x12\x01\x08"); }
        if mode == 4 { cpu.append("\x12\x00\x12\x00"); }
        var raw = str("\x0a"); raw.push((7 + cpu.len) as u8); raw.append("\x0a\x03\x0a\x01a\x12"); raw.push(cpu.len as u8); raw.append(cpu);
        var sample = container_stats::Sample { id: "saved", .. };
        let rc = container_stats::read_stats(raw, if identity == 1 { "a" } else { "b" }, sample);
        let want = if identity == 0 { 2 } else if stamp == 0 { 3 } else if mode > 2 { 1 } else { 0 };
        var post = sample.id[..] == "saved" && sample.cpu.time == 0;
        if want == 0 {
            var prev = container_stats::Sample { id: "a", .. }; prev.cpu.time = prior; prev.cpu.values[2] = container_stats::Counter { true, 2 };
            var d = container_stats::Delta { 8, 9, false }; let diff = container_stats::cpu_delta(prev, sample, d);
            let expected = if prior != 1 || stamp != 2 { 3 } else if mode == 0 { 4 } else { 0 };
            let amount = if mode == 2 { value } else { 0 };
            post = sample.id[..] == "a" && sample.cpu.time == stamp && sample.cpu.values[2].present == (mode != 0) && sample.cpu.values[2].value == (amount as u64) && diff == expected;
            if expected != 0 { post = post && d.elapsed == 8 && d.cpu_ns == 9; }
            else { post = post && d.elapsed == 1 && d.reset == (amount < 2) && d.cpu_ns == (max(0, amount - 2) as u64); }
        }
        law(k, want == 0, rc == 0, rc == want && post); k += 1;
    } } } } }
    lists();
    sandbox_cases();
    cgroupv2_cases();
}
fn row(id: u8, time: u8, value: u8) -> u8[>..] {
    var data = str("\x0a\x0d\x0a\x03\x0a\x01"); data.push(id);
    data.append("\x12\x06\x08"); data.push(time); data.append("\x12\x02\x08"); data.push(value); return data;
}
fn lists() {
    var index = 360;
    for a in 3 { for b in 3 { for mode in 8 { for order in 2 {
        var raw = row((97 + a) as u8, 1, 12);
        raw.append(row((97 + b) as u8, 2, 34));
        if mode == 1 { raw.pop(); }
        if mode == 2 { raw.append(row(97, 3, 56)); }
        if mode == 3 { raw[25] = 0; }
        if mode == 4 { raw[16] = 0; }
        if mode == 5 { raw[6] = 0; }
        if mode == 6 { raw[15] = 18; }
        var ids = ["a", "b"];
        if order == 1 { ids[0] = "b"; ids[1] = "a"; }
        if mode == 7 { ids[1] = ids[0]; }
        var out: container_stats::Sample[>..] = []; out.push(container_stats::Sample { id: "saved", .. });
        let ok = container_stats::read_list(raw, ids, out) == 0;
        let valid = mode == 0 && a + b == 1;
        var post = out.len == 1 && out[0].id[..] == "saved";
        if ok && out.len == 2 {
            let first = if order == a { 0 } else { 1 };
            post = out[0].id[..] == ids[0] && out[1].id[..] == ids[1] && out[first].cpu.values[2].value == 12 && out[1 - first].cpu.values[2].value == 34;
        }
        law(index, valid, ok, post); index += 1;
    } } } }
    for mask in 64 {
        var fs = str("\x12\x03\x0a\x01/");
        if (mask & 1) != 0 { fs[4] = 0; }
        if (mask & 2) != 0 { fs.clear(); }
        if (mask & 4) == 0 { fs.append("\x1a\0"); } else { fs.append("\x1a\x02\x08\x03"); }
        if (mask & 8) == 0 { fs.append("\x22\0"); }
        if (mask & 16) != 0 { fs.append("\x1a\0"); }
        if (mask & 32) != 0 { fs.append("\x08\0"); }
        var input = str("\x0a"); input.push((7 + fs.len) as u8); input.append("\x0a\x03\x0a\x01a\x22"); input.push(fs.len as u8); input.append(fs);
        var out = container_stats::Sample { id: "saved", .. };
        let ok = container_stats::read_stats(input, "a", out) == 0;
        let post = if ok { out.id[..] == "a" && out.writable.time == 0 && !out.writable.values[3].present && !out.writable.values[4].present } else { out.id[..] == "saved" };
        law(index, mask == 0, ok, post); index += 1;
    }
}
// Independent one-byte length fixtures, all nested messages below 128 bytes.
fn tagged(raw: u8[>..]&, tag: u8, msg: const u8[:]) {
    assert(msg.len < 128); raw.push(tag); raw.push(msg.len as u8); raw.append(msg);
}
fn sandbox_cases() {
    var index = 568;
    for order in 2 { for mask in 256 {
        var data = str("\x0a\x06\x08\x02\x12\x02\x08\x17\x12\x04\x08\x02\x12\0\x22\x06\x08\x02\x12\x02\x08\x01");
        if (mask & 1) != 0 { data[3] = 0; }
        if (mask & 2) != 0 { data.append("\x22\x02\x08\x01"); }
        var a = str("\x0a\x03\x0a\x01a"); let b = "\x0a\x03\x0a\x01b";
        if (mask & 4) != 0 { a[4] = 98; }
        tagged(data, 42, a);
        if (mask & 8) == 0 { tagged(data, 42, b); }
        var pod = str("\x0a\x03\x0a\x01p");
        if (mask & 16) != 0 { pod[4] = 113; }
        tagged(pod, 18, data);
        if (mask & 32) != 0 { pod.append("\x1a\0"); }
        var raw = str(""); tagged(raw, 10, pod);
        if (mask & 64) != 0 { tagged(raw, 10, pod); }
        if (mask & 128) != 0 { raw.pop(); }
        var ids = ["a", "b"]; if order == 1 { ids[0] = "b"; ids[1] = "a"; }
        var result = container_stats::Sandbox { id: "old", .. };
        var rows: container_stats::Sample[>..] = []; rows.push(container_stats::Sample { id: "prior", .. });
        let ok = container_stats::read_sandbox(raw, "p", ids, result, rows) == 0;
        var post = rows.len == 1 && rows[0].id[..] == "prior" && result.id[..] == "old" && result.process.time == 0;
        if ok {
            post = result.id[..] == "p" && rows.len == 2 && rows[0].id[..] == ids[0] && rows[1].id[..] == ids[1] && result.cpu.values[2].value == 23 && result.memory.values[2].present && result.memory.values[2].value == 0 && result.process.values[2].value == 1;
        }
        law(index, mask == 0, ok, post); index += 1;
    } }
    for mode in 3 { for mask in 64 {
        var link = str("\x0a\x04eth0");
        if mode == 1 { link.append("\x12\0"); }
        if mode == 2 { link.append("\x12\x02\x08\x07"); }
        link.append("\x1a\0\x22\x02\x08\x08\x2a\0");
        var raw = str("\x08\x01"); tagged(raw, 18, link);
        if (mask & 1) != 0 { link[link.len - 3] = 9; }
        if (mask & 2) != 0 { link.append("\x1a\0"); }
        if (mask & 4) != 0 { link[3] = 47; }
        tagged(raw, 26, link);
        if (mask & 8) != 0 { tagged(raw, 26, link); }
        if (mask & 16) != 0 { raw.append("\x08\x02"); }
        if (mask & 32) != 0 { raw.pop(); }
        var network = container_stats::Network { time: 99, .. };
        let ok = container_stats::decode_network(raw, network) == 0;
        var post = network.time == 99 && network.count == 0;
        if ok {
            let item = network.primary;
            post = network.time == 1 && network.count == 1 && item.name[..] == "eth0" && item.rx_bytes.present == (mode != 0) && item.rx_bytes.value == (if mode == 2 { 7 } else { 0 }) && item.tx_bytes.value == 8;
        }
        law(index, mask == 0, ok, post); index += 1;
    } }
    for count in 34 {
        var raw = str("\x08\x01");
        for j in count { var link = str(""); tagged(link, 10, str("v", j)); tagged(raw, 26, link); }
        var network = container_stats::Network { time: 99, .. };
        let ok = container_stats::decode_network(raw, network) == 0;
        let post = if count <= 32 { network.time == 1 && network.count == count } else { network.time == 99 && network.count == 0 };
        law(index, count <= 32, ok, post); index += 1;
    }
}

fn cgroupv2_cases() {
    var index = 1306;
    // 1306..1337 (32): cpu.stat parser (missing usage, duplicate key, throttled > periods, bad int)
    for has_u in 2 {
        for dup in 2 {
            for over_t in 2 {
                for bad_num in 2 {
                    for extra in 2 {
                        var txt = str("");
                        if has_u == 1 { txt.append(if bad_num == 1 { "usage_usec abc\n" } else { "usage_usec 500\n" }); }
                        if dup == 1 { txt.append("nr_periods 10\n"); }
                        txt.append("nr_periods 10\n");
                        txt.append(if over_t == 1 { "nr_throttled 11\n" } else { "nr_throttled 3\n" });
                        if extra == 1 { txt.append("custom_metric 42\n"); }
                        var cg = container_stats::CgroupV2Stats { usage_usec: 77, .. };
                        let ok = container_stats::parse_cgroupv2_cpu_stat(txt[..], cg);
                        let want = has_u == 1 && dup == 0 && over_t == 0 && bad_num == 0;
                        let post = if ok { cg.usage_usec == 500 && cg.nr_throttled == 3 } else { cg.usage_usec == 77 };
                        law(index, want, ok, post); index += 1;
                    }
                }
            }
        }
    }
    // 1338..1369 (32): mem + pids + pressure pct
    for mem_unlim in 2 {
        for over_mem in 2 {
            for bad_mem in 2 {
                for pid_unlim in 2 {
                    for bad_pid in 2 {
                        var cg = container_stats::CgroupV2Stats { mem_current: 9, .. };
                        let cur_m = if bad_mem == 1 { "nope" } else if over_mem == 1 { "1500" } else { "500" };
                        let max_m = if mem_unlim == 1 { "max" } else { "1000" };
                        let ok1 = container_stats::parse_cgroupv2_mem(cur_m, max_m, "anon 200\nfile 100\n", cg);
                        let ok2 = ok1 && container_stats::parse_cgroupv2_pids(if bad_pid == 1 { "-1" } else { "8" }, if pid_unlim == 1 { "max" } else { "64" }, cg);
                        let want = bad_mem == 0 && bad_pid == 0;
                        let pct = container_stats::mem_pressure_pct(cg);
                        let want_pct = if mem_unlim == 1 { -1 } else if over_mem == 1 { 100 } else { 50 };
                        let post = if ok2 { pct == want_pct && cg.pids_unlimited == (pid_unlim == 1) } else { !ok2 };
                        law(index, want, ok2, post); index += 1;
                    }
                }
            }
        }
    }
}
