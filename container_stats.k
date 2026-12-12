namespace container_stats;
import std;
import .internal.stats_pb;
struct Counter { present: bool = false, value: u64 = 0 }
struct Usage { time: i64 = 0, values: Counter[8] = [Counter { .. }; 8] }
struct Sample { id: u8[..256] = "", cpu: Usage = Usage { .. }, memory: Usage = Usage { .. }, writable: Usage = Usage { .. }, swap: Usage = Usage { .. } }
struct Delta { elapsed: i64 = 0, cpu_ns: u64 = 0, reset: bool = false }
fn stats_diagnostic(rc: i64) -> const u8[:] {
    if rc == 0 { return "ok"; } if rc == 1 { return "invalid protobuf"; } if rc == 2 { return "container mismatch"; }
    if rc == 3 { return "invalid sampling time"; } if rc == 4 { return "missing counter"; } return "invalid sample size";
}
fn fields(s: const u8[:], out: stats_pb::Field[>..]&) -> bool {
    var p = 0; return stats_pb::parse_message(s, 0, out, p) == 0;
}
// UInt64Value may be present with an empty message for zero.
fn wrapper(s: const u8[:], out: Counter&) -> bool {
    var items: stats_pb::Field[>..] = []; if !fields(s, items) { return false; }
    var seen = false; var v: u64 = 0;
    for f in items { if f.number == 1 { if seen || f.wire != 0 { return false; } v = f.bits; seen = true; } }
    out = Counter { true, v }; return true;
}
// Values are indexed by the CRI field number. Timestamp is field 1.
fn usage(raw: const u8[:], first: i64, last: i64, out: Usage&) -> i64 {
    var items: stats_pb::Field[>..] = []; if !fields(raw, items) { return 1; }
    var sample = Usage { .. };
    for f in items {
        if f.number == 1 {
            if f.wire != 0 || sample.time != 0 || f.bits == 0 || f.bits > 9223372036854775807 { return 3; }
            sample.time = f.bits as i64;
        } else if f.number >= first && f.number <= last {
            if f.wire != 2 || sample.values[f.number].present || !wrapper(raw[f.payload..f.stop], sample.values[f.number]) { return 1; }
        }
    }
    if sample.time == 0 { return 3; } out = sample; return 0;
}
fn read_stats(response: const u8[:], expected: const u8[:], out: Sample&) -> i64 {
    if response.len > 1048576 || response.len == 0 { return 5; } if expected.len == 0 || expected.len > 256 { return 2; }
    var envelope: stats_pb::Field[>..] = []; if !fields(response, envelope) { return 1; }
    var seen = false; var sample = Sample { .. };
    for top in envelope {
        if top.number != 1 { continue; } if seen || top.wire != 2 { return 1; } seen = true;
        let raw = response[top.payload..top.stop]; var parts: stats_pb::Field[>..] = []; if !fields(raw, parts) { return 1; }
        var mask = 0;
        for f in parts {
            if f.number > 5 { continue; }
            let bit = 1 << f.number; if (mask & bit) != 0 || f.wire != 2 { return 1; } mask |= bit;
            let msg = raw[f.payload..f.stop]; var rc = 0;
            if f.number == 1 {
                var attrs: stats_pb::Field[>..] = []; if !fields(msg, attrs) { return 1; }
                for attr in attrs {
                    if attr.number != 1 { continue; }
                    if attr.wire != 2 || sample.id.len > 0 || msg[attr.payload..attr.stop] != expected { return 2; }
                    sample.id = expected;
                }
            } else if f.number == 2 { rc = usage(msg, 2, 3, sample.cpu); }
            else if f.number == 3 { rc = usage(msg, 2, 7, sample.memory); }
            else if f.number == 4 { rc = usage(msg, 3, 4, sample.writable); }
            else { rc = usage(msg, 2, 3, sample.swap); }
            if rc != 0 { return rc; }
        }
    }
    if !seen || sample.id.len == 0 { return 2; } out = sample; return 0;
}
fn cpu_delta(before: const Sample&, after: const Sample&, out: Delta&) -> i64 {
    if before.id.len == 0 || before.id[..] != after.id[..] { return 2; }
    if before.cpu.time <= 0 || after.cpu.time <= before.cpu.time { return 3; }
    let a = before.cpu.values[2]; let b = after.cpu.values[2]; if !a.present || !b.present { return 4; }
    var d = Delta { elapsed: after.cpu.time - before.cpu.time, .. };
    if b.value < a.value { d.reset = true; } else { d.cpu_ns = b.value - a.value; }
    out = d; return 0;
}
