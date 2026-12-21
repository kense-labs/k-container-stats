namespace container_stats;
import std;
import .internal.stats_rpc;
import .internal.stats_pb;
struct Counter { present: bool = false, value: u64 = 0 }
struct Usage { time: i64 = 0, values: Counter[8] = [Counter { .. }; 8] }
struct Sample { id: u8[..256] = "", cpu: Usage = Usage { .. }, memory: Usage = Usage { .. }, writable: Usage = Usage { .. }, swap: Usage = Usage { .. } }
struct Delta { elapsed: i64 = 0, cpu_ns: u64 = 0, reset: bool = false }
inline fn stats_diagnostic(rc: i64) -> const u8[:] {
    if rc == 6 { return "runtime RPC failed"; } if rc == 7 { return "missing or unexpected container"; }
    if rc == 0 { return "ok"; } if rc == 1 { return "invalid protobuf"; } if rc == 2 { return "container mismatch"; }
    if rc == 3 { return "invalid sampling time"; } if rc == 4 { return "missing counter"; } return "invalid sample size";
}
inline fn fields(s: const u8[:], out: stats_pb::Field[>..]&) -> bool {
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
inline fn field(out: u8[>..]&, tag: u8, text: const u8[:]) {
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

struct Link {
    name:     u8[..63] = "",
    rx_bytes: Counter  = Counter { .. }, rx_errors: Counter = Counter { .. },
    tx_bytes: Counter  = Counter { .. }, tx_errors: Counter = Counter { .. },
}
struct Network {
    time:  i64 = 0, primary: Link = Link { .. },
    count: i64 = 0, links: Link[32] = [Link { .. }; 32],
}
struct Sandbox {
    id:      u8[..256] = "", cpu: Usage = Usage { .. }, memory: Usage = Usage { .. },
    network: Network   = Network { .. }, process: Usage = Usage { .. },
}
fn decode_link(raw: const u8[:], out: Link&) -> bool {
    var parts: stats_pb::Field[>..] = []; if !fields(raw, parts) { return false; }
    var name:  u8[..63]             = ""; var values: Counter[6] = [Counter { .. }; 6];
    for f in parts {
        if f.number > 5 { continue; }
        if f.wire != 2 { return false; }
        let msg = raw[f.payload..f.stop];
        if f.number == 1 {
            if name.len != 0 || msg.len > 63 || !valid_id(msg) { return false; }
            name = msg;
        } else if values[f.number].present || !wrapper(msg, values[f.number]) { return false; }
    }
    if name.len == 0 { return false; }
    out = Link { name, values[2], values[3], values[4], values[5] }; return true;
}
inline fn same_counter(a: Counter, b: Counter) -> bool { return a.present == b.present && a.value == b.value; }
fn decode_network(raw: const u8[:], out: Network&) -> i64 {
    var items: stats_pb::Field[>..] = []; if !fields(raw, items) { return 1; }
    var next = Network { .. };
    for f in items {
        if f.number == 1 {
            if f.wire != 0 || f.bits == 0 || f.bits > 9223372036854775807 || next.time != 0 { return 3; }
            next.time = f.bits as i64;
        } else if f.number == 2 {
            if f.wire != 2 || next.primary.name.len != 0 || !decode_link(raw[f.payload..f.stop], next.primary) { return 1; }
        } else if f.number == 3 {
            if f.wire != 2 || next.count >= 32 { return 1; }
            var item = Link { .. }; if !decode_link(raw[f.payload..f.stop], item) { return 1; }
            for j in next.count { if next.links[j].name[..] == item.name[..] { return 1; } }
            next.links[next.count] = item; next.count += 1;
        }
    }
    if next.time == 0 { return 3; }
    let a = next.primary;
    for j in next.count {
        let b = next.links[j];
        if a.name[..] == b.name[..] && (!same_counter(a.rx_bytes, b.rx_bytes) || !same_counter(a.rx_errors, b.rx_errors) || !same_counter(a.tx_bytes, b.tx_bytes) || !same_counter(a.tx_errors, b.tx_errors)) { return 1; }
    }
    out = next; return 0;
}
fn read_sandbox(raw: const u8[:], expected: const u8[:], ids: const u8[:][:], out: Sandbox&, rows: Sample[>..]&) -> i64 {
    if raw.len > 1048576 { return 5; }
    if !valid_id(expected) || !expected_ids(ids) { return 2; }
    var envelope: stats_pb::Field[>..] = []; if !fields(raw, envelope) { return 1; }
    var pod = Sandbox { .. }; var child = str(""); var seen = false;
    for top in envelope {
        if top.number != 1 { continue; }
        if top.wire != 2 || seen { return 1; } seen = true;
        let body = raw[top.payload..top.stop];
        var parts: stats_pb::Field[>..] = []; if !fields(body, parts) { return 1; }
        var linux = false;
        for f in parts {
            if f.number > 3 { continue; }
            if f.number == 3 || f.wire != 2 { return 1; }
            let msg = body[f.payload..f.stop]; var items: stats_pb::Field[>..] = [];
            if !fields(msg, items) { return 1; }
            if f.number == 1 {
                if pod.id.len != 0 { return 2; }
                for attr in items {
                    if attr.number != 1 { continue; }
                    if attr.wire != 2 || pod.id.len != 0 || msg[attr.payload..attr.stop] != expected { return 2; }
                    pod.id = expected;
                }
                if pod.id.len == 0 { return 2; }
                continue;
            }
            if linux { return 1; } linux = true; var mask = 0;
            for item in items {
                if item.number > 5 { continue; }
                if item.wire != 2 { return 1; }
                let payload = msg[item.payload..item.stop];
                if item.number == 5 { field(child, 10, payload); continue; }
                let bit = 1 << item.number; if (mask & bit) != 0 { return 1; } mask |= bit;
                var rc = 0;
                if item.number == 1 { rc = usage(payload, 2, 3, pod.cpu); }
                if item.number == 2 { rc = usage(payload, 2, 7, pod.memory); }
                if item.number == 3 { rc = decode_network(payload, pod.network); }
                if item.number == 4 { rc = usage(payload, 2, 2, pod.process); }
                if rc != 0 { return rc; }
            }
        }
        if !linux || pod.id.len == 0 { return 2; }
    }
    if !seen { return 7; }
    let rc = read_list(child, ids, rows); if rc != 0 { return rc; }
    out = pod; return 0;
}
fn fetch_sandbox(socket: const u8[:], sandbox: const u8[:], ids: const u8[:][:], ms: i64, out: Sandbox&, rows: Sample[>..]&, list: bool = false) -> i64 {
    if !valid_id(sandbox) || !expected_ids(ids) { return 2; }
    var request = str(""); field(request, 10, sandbox);
    if list { let filter = str(request); request.clear(); field(request, 10, filter); }
    let method = if list { "ListPodSandboxStats" } else { "PodSandboxStats" };
    var reply = str(""); var status = -1;
    let rc = stats_rpc::unix_unary(socket, str("/runtime.v1.RuntimeService/", method), request, 65530, ms, reply, status);
    if rc != 0 || status != 0 { return 6; }
    return read_sandbox(reply, sandbox, ids, out, rows);
}

// ---- google/cadvisor/lib Linux cgroup v2 stat parsers ----

struct CgroupV2Stats {
    usage_usec:     u64  = 0,
    user_usec:      u64  = 0,
    system_usec:    u64  = 0,
    nr_periods:     u64  = 0,
    nr_throttled:   u64  = 0,
    throttled_usec: u64  = 0,
    mem_current:    u64  = 0,
    mem_max:        u64  = 0,
    mem_unlimited:  bool = false,
    mem_anon:       u64  = 0,
    mem_file:       u64  = 0,
    pids_current:   u64  = 0,
    pids_max:       u64  = 0,
    pids_unlimited: bool = false,
}

fn parse_u64_dec(s: const u8[:], out: u64&) -> bool {
    if s.len == 0 || s.len > 20 { return false; }
    var v: u64 = 0;
    for c in s {
        if c < '0' || c > '9' { return false; }
        let d = (c - '0') as u64;
        if v > 1844674407370955161 || (v == 1844674407370955161 && d > 5) { return false; }
        v = v * 10 + d;
    }
    out = v;
    return true;
}

fn trim_nl(s: const u8[:]) -> const u8[:] {
    var end = s.len;
    while end > 0 && (s[end - 1] == '\n' || s[end - 1] == '\r' || s[end - 1] == ' ') { end -= 1; }
    var start: i64 = 0;
    while start < end && s[start] == ' ' { start += 1; }
    return s[start..end];
}

fn parse_cgroupv2_cpu_stat(text: const u8[:], out: CgroupV2Stats&) -> bool {
    if text.len == 0 || text.len > 16384 || contains(text, 0) { return false; }
    var tmp = out;
    var has_usage = false;
    var seen_mask: u64 = 0;
    for line in split(text, 10) {
        let ln = trim_nl(line);
        if ln.len == 0 { continue; }
        let k, vstr, ok = split_once(ln, ' ');
        if !ok || k.len == 0 { return false; }
        var v: u64 = 0;
        if !parse_u64_dec(trim_nl(vstr), v) { return false; }
        var bit: u64 = 0;
        if k == "usage_usec" { bit = 1; tmp.usage_usec = v; has_usage = true; }
        else if k == "user_usec" { bit = 2; tmp.user_usec = v; }
        else if k == "system_usec" { bit = 4; tmp.system_usec = v; }
        else if k == "nr_periods" { bit = 8; tmp.nr_periods = v; }
        else if k == "nr_throttled" { bit = 16; tmp.nr_throttled = v; }
        else if k == "throttled_usec" { bit = 32; tmp.throttled_usec = v; }
        if bit != 0 {
            if (seen_mask & bit) != 0 { return false; }
            seen_mask |= bit;
        }
    }
    if !has_usage || tmp.nr_throttled > tmp.nr_periods { return false; }
    out = tmp;
    return true;
}

fn parse_cgroupv2_mem(current_txt: const u8[:], max_txt: const u8[:], stat_txt: const u8[:], out: CgroupV2Stats&) -> bool {
    var tmp = out;
    var cur: u64 = 0;
    if !parse_u64_dec(trim_nl(current_txt), cur) { return false; }
    tmp.mem_current = cur;
    let mt = trim_nl(max_txt);
    if mt == "max" {
        tmp.mem_unlimited = true;
        tmp.mem_max = 0;
    } else {
        var mx: u64 = 0;
        if !parse_u64_dec(mt, mx) { return false; }
        tmp.mem_unlimited = false;
        tmp.mem_max = mx;
    }
    var seen_mask: u64 = 0;
    for line in split(stat_txt, 10) {
        let ln = trim_nl(line);
        if ln.len == 0 { continue; }
        let k, vstr, ok = split_once(ln, ' ');
        if !ok { return false; }
        var v: u64 = 0;
        if !parse_u64_dec(trim_nl(vstr), v) { return false; }
        if k == "anon" {
            if (seen_mask & 1) != 0 { return false; }
            seen_mask |= 1; tmp.mem_anon = v;
        } else if k == "file" {
            if (seen_mask & 2) != 0 { return false; }
            seen_mask |= 2; tmp.mem_file = v;
        }
    }
    out = tmp;
    return true;
}

fn parse_cgroupv2_pids(current_txt: const u8[:], max_txt: const u8[:], out: CgroupV2Stats&) -> bool {
    var tmp = out;
    var cur: u64 = 0;
    if !parse_u64_dec(trim_nl(current_txt), cur) { return false; }
    tmp.pids_current = cur;
    let mt = trim_nl(max_txt);
    if mt == "max" {
        tmp.pids_unlimited = true;
        tmp.pids_max = 0;
    } else {
        var mx: u64 = 0;
        if !parse_u64_dec(mt, mx) { return false; }
        tmp.pids_unlimited = false;
        tmp.pids_max = mx;
    }
    out = tmp;
    return true;
}

inline fn mem_pressure_pct(s: const CgroupV2Stats&) -> i64 {
    if s.mem_unlimited || s.mem_max == 0 { return -1; }
    if s.mem_current >= s.mem_max { return 100; }
    let pct = (s.mem_current * 100) / s.mem_max;
    return pct as i64;
}
