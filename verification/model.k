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
