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
}
