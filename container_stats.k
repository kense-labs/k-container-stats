namespace container_stats;
import std;
import .internal.stats_rpc;
import .internal.stats_pb;
struct Counter { present: bool = false, value: u64 = 0 }
struct Usage { time: i64 = 0, values: Counter[8] = [Counter { .. }; 8] }
struct Sample { id: u8[..256] = "", cpu: Usage = Usage { .. }, memory: Usage = Usage { .. }, writable: Usage = Usage { .. }, swap: Usage = Usage { .. } }
struct Delta { elapsed: i64 = 0, cpu_ns: u64 = 0, reset: bool = false }
fn stats_diagnostic(rc: i64) -> const u8[:] {
    if rc == 6 { return "runtime RPC failed"; } if rc == 7 { return "missing or unexpected container"; }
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
// containerd reports a filesystem ID and two zero wrappers before its first snapshot scan.
fn uncached(raw: const u8[:]) -> bool {
    var items: stats_pb::Field[>..] = [];
    if !fields(raw, items) || items.len != 3 { return false; }
    var mask = 0;
    for f in items {
        if f.wire != 2 || f.number < 2 || f.number > 4 { return false; }
        mask |= 1 << f.number;
        let msg = raw[f.payload..f.stop];
        if f.number == 2 {
            var fs: stats_pb::Field[>..] = [];
            if !fields(msg, fs) || fs.len != 1 || fs[0].number != 1 || fs[0].wire != 2 || fs[0].stop == fs[0].payload || contains(msg[fs[0].payload..fs[0].stop], 0) { return false; }
        } else if msg.len != 0 { return false; }
    }
    return mask == 28;
}
fn read_stats(response: const u8[:], expected: const u8[:], out: Sample&) -> i64 {
    if response.len > 1048576 || response.len == 0 { return 5; } if expected.len == 0 || expected.len > 256 { return 2; }
    var envelope: stats_pb::Field[>..] = []; if !fields(response, envelope) { return 1; }
    var seen = false; var sample = Sample { .. };
    for top in envelope {
        if top.number != 1 { continue; } if seen || top.wire != 2 { return 1; } seen = true;
        let rc = decode_sample(response[top.payload..top.stop], expected, sample);
        if rc != 0 { return rc; }
    }
    if !seen || sample.id.len == 0 { return 2; } out = sample; return 0;
}
fn decode_sample(raw: const u8[:], expected: const u8[:], out: Sample&) -> i64 {
    var sample = Sample { .. };
    var parts: stats_pb::Field[>..] = []; if !fields(raw, parts) { return 1; }
    var mask = 0;
    for f in parts {
        if f.number > 5 { continue; }
        let bit = 1 << f.number; if (mask & bit) != 0 || f.wire != 2 { return 1; } mask |= bit;
        let msg = raw[f.payload..f.stop]; var rc = 0;
        if f.number == 1 {
            var attrs: stats_pb::Field[>..] = []; if !fields(msg, attrs) { return 1; }
            for attr in attrs {
                if attr.number != 1 { continue; }
                if attr.wire != 2 || sample.id.len > 0 || attr.stop <= attr.payload || attr.stop - attr.payload > 256 || (expected.len > 0 && msg[attr.payload..attr.stop] != expected) { return 2; }
                sample.id = msg[attr.payload..attr.stop];
            }
        } else if f.number == 2 { rc = usage(msg, 2, 3, sample.cpu); }
        else if f.number == 3 { rc = usage(msg, 2, 7, sample.memory); }
        else if f.number == 4 { rc = usage(msg, 3, 4, sample.writable); if rc == 3 && uncached(msg) { rc = 0; } }
        else { rc = usage(msg, 2, 3, sample.swap); }
        if rc != 0 { return rc; }
    }
    if sample.id.len == 0 { return 2; }
    out = sample; return 0;
}
fn cpu_delta(before: const Sample&, after: const Sample&, out: Delta&) -> i64 {
    if before.id.len == 0 || before.id[..] != after.id[..] { return 2; }
    if before.cpu.time <= 0 || after.cpu.time <= before.cpu.time { return 3; }
    let a = before.cpu.values[2]; let b = after.cpu.values[2]; if !a.present || !b.present { return 4; }
    var d = Delta { elapsed: after.cpu.time - before.cpu.time, .. };
    if b.value < a.value { d.reset = true; } else { d.cpu_ns = b.value - a.value; }
    out = d; return 0;
}

fn valid_id(id: const u8[:]) -> bool {
    if id.len < 1 || id.len > 256 { return false; }
    for c in id {
        if !((c >= 48 && c <= 57) || (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95 || c == 45 || c == 46) { return false; }
    }
    return true;
}
fn expected_ids(ids: const u8[:][:]) -> bool {
    if ids.len > 64 { return false; }
    for i in ids.len {
        if !valid_id(ids[i]) { return false; }
        for j in i { if ids[i] == ids[j] { return false; } }
    }
    return true;
}
fn read_list(raw: const u8[:], ids: const u8[:][:], out: Sample[>..]&) -> i64 {
    if raw.len > 1048576 { return 5; }
    if !expected_ids(ids) { return 2; }
    var items:  stats_pb::Field[>..] = []; if !fields(raw, items) { return 1; }
    var staged: Sample[>..]          = [];
    for i in ids.len { staged.push(Sample { .. }); }
    var count = 0;
    for f in items {
        if f.number != 1 { continue; }
        if f.wire != 2 { return 1; }
        var one = Sample { .. };
        let rc = decode_sample(raw[f.payload..f.stop], "", one); if rc != 0 { return rc; }
        var slot = -1;
        for i in ids.len { if ids[i] == one.id[..] { slot = i; break; } }
        if slot < 0 || staged[slot].id.len != 0 { return 7; }
        staged[slot] = one; count += 1;
    }
    if count != ids.len { return 7; }
    out.clear(); out.append(staged); return 0;
}
fn field(out: u8[>..]&, tag: u8, text: const u8[:]) {
    out.push(tag); stats_pb::put(out, text.len as u64); out.append(text);
}
fn fetch(socket: const u8[:], id: const u8[:], ms: i64, out: Sample&) -> i64 {
    if !valid_id(id) { return 2; }
    var request = str(""); field(request, 10, id);
    var reply = str(""); var status = -1;
    let rc = stats_rpc::unix_unary(socket, "/runtime.v1.RuntimeService/ContainerStats", request, 65530, ms, reply, status);
    if rc != 0 || status != 0 { return 6; }
    return read_stats(reply, id, out);
}
fn fetch_pod(socket: const u8[:], sandbox: const u8[:], ids: const u8[:][:], ms: i64, out: Sample[>..]&) -> i64 {
    if !valid_id(sandbox) || !expected_ids(ids) { return 2; }
    var filter = str(""); field(filter, 18, sandbox); var request = str(""); field(request, 10, filter);
    var reply = str(""); var status = -1;
    let rc = stats_rpc::unix_unary(socket, "/runtime.v1.RuntimeService/ListContainerStats", request, 65530, ms, reply, status);
    if rc != 0 || status != 0 { return 6; }
    return read_list(reply, ids, out);
}
