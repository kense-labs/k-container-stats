import std;
import container_stats from "..";
import container_stats.internal.stats_h2;
import container_stats.internal.stats_pb;
import container_stats.internal.stats_rpc;
import net;
import os;
fn main() {
    let av = args();
    if av.len == 3 && av[1] == "--stats-srv" {
        stats_mock_server(av[2]);
        return;
    }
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
    extra_stats_checks();
    print("E2E OK");
}

fn h2_resp(peer: i64, body: const u8[:], status: const u8[:]) {
    var wire = str("\0\0\0\x04\0\0\0\0\0\0\0\x0e\x01\x04\0\0\0\x01\x88\x5f\x8b\x1d\x75\xd0\x62\x0d\x26\x3d\x4c\x4d\x65\x64\0\0");
    wire.push((5 + body.len) as u8); wire.append("\0\0\0\0\0\x01\0\0\0\0"); wire.push(body.len as u8); wire.append(body);
    wire.append("\0\0\x0f\x01\x05\0\0\0\x01\x00\x0bgrpc-status\x01"); wire.append(status);
    assert(net::write_all(peer, wire));
}

fn stats_mock_server(port_s: const u8[:]) {
    let port, ok = parse_int(port_s); assert(ok);
    let l = net::listen_tcp("127.0.0.1", port as i32); assert(l > 0); defer net::close(l);
    write_stderr("READY\n");
    let attrs = "\x0a\x03\x0a\x01a";
    let cpu = "\x12\x08\x08\x01\x12\x02\x08\x64\x1a\x00";
    let mem = "\x1a\x06\x08\x01\x12\x02\x08\x7f";
    let disk = "\x22\x06\x08\x01\x1a\x02\x08\x20";
    let swap = "\x2a\x04\x08\x01\x1a\x00";
    let one = str("\x0a\x25", attrs, cpu, mem, disk, swap);
    let link = "\x0a\x04eth0\x12\x02\x08\x05\x1a\0\x22\x02\x08\x06\x2a\0";
    var netb = str("\x08\x03"); container_stats::field(netb, 18, link); container_stats::field(netb, 26, link);
    var linux = str("\x0a\x04\x08\x02\x12\0\x12\x06\x08\x03\x12\x02\x08\x09");
    container_stats::field(linux, 26, netb);
    linux.append("\x22\x06\x08\x04\x12\x02\x08\x01\x2a\x05\x0a\x03\x0a\x01a");
    var pod = str("\x0a\x03\x0a\x01p"); container_stats::field(pod, 18, linux);
    var sbox = str(""); container_stats::field(sbox, 10, pod);
    for i in 4 {
        let peer = net::accept(l, 2000);
        if peer <= 0 { break; }
        var buf = str("");
        let _ = net::set_timeout(peer, 1000, 1000);
        let _ = net::read(peer, buf, 4096);
        if find(buf, "PodSandboxStats") >= 0 { h2_resp(peer, sbox, "0"); }
        else { h2_resp(peer, one, "0"); }
        net::close(peer);
    }
}

fn extra_stats_checks() {
    // 1. uncached writable layer + parse_cgroupv2_mem("max") + parse_cgroupv2_pids(numeric)
    let unc_disk = "\x22\x09\x12\x03\x0a\x01x\x1a\x00\x22\x00";
    var unc_raw = str("");
    container_stats::field(unc_raw, 10, str("\x0a\x03\x0a\x01a\x12\x08\x08\x01\x12\x02\x08\x64\x1a\x00", unc_disk));
    var us = container_stats::Sample { .. };
    assert(container_stats::read_stats(unc_raw, "a", us) == 0 && !us.writable.values[2].present);
    assert(!container_stats::uncached("\x0a\x00"));
    assert(!container_stats::uncached("\x12\x03\x0a\x01x\x1a\x01y\x22\x00"));
    assert(!container_stats::uncached("\x12\x00\x1a\x00\x22\x00"));
    var cg2 = container_stats::CgroupV2Stats { .. };
    assert(container_stats::parse_cgroupv2_mem("100\n", "max\n", "", cg2) && cg2.mem_unlimited && container_stats::mem_pressure_pct(cg2) == -1);
    assert(container_stats::parse_cgroupv2_pids("12\n", "64\n", cg2) && !cg2.pids_unlimited && cg2.pids_max == 64);

    // 2. stats_pb remaining branches
    var pf: stats_pb::Field[>..] = []; var ppos = 0;
    assert(stats_pb::parse_message("\x08\x80\x80\x80\x80\x80\x80\x80\x80\x80\x80", 4, pf, ppos) == 2);
    assert(stats_pb::parse_message("\x09\x01\x02\x03\x04\x05\x06\x07\x08\x0d\x01\x02\x03\x04", 4, pf, ppos) == 0);
    assert(stats_pb::parse_message("\x0b\x0c", 4, pf, ppos) == 0);
    assert(stats_pb::parse_message("\x0b\x0b", 1, pf, ppos) == 5);
    assert(stats_pb::parse_message("\x0c", 4, pf, ppos) == 4);

    // 3. stats_rpc + stats_h2 unit & Unix socket fetch/fetch_pod/fetch_sandbox via TCP mock + Unix relay
    let probe = net::listen_tcp("127.0.0.1", 0); assert(probe > 0); let tport = net::local_port(probe); net::close(probe);
    let ch = proc_spawn_ex(str("k\0run\0tests/e2e.k\0--\0--stats-srv\0", tport, "\0\0"), "", "", true, "", false, true); assert(ch > 0);
    var rdy = str("");
    for tk in 200 { if (proc_poll(ch, 20) & 2) != 0 { let rn = proc_read_err(ch, rdy, 64); if rn > 0 && find(rdy, "READY") >= 0 { break; } } }
    var tmp = str(""); assert(temp_dir(tmp));
    let sock = str(tmp, "/stats-", clock_ns(), ".sock");
    let py = "import socket,sys,threading\nu=socket.socket(socket.AF_UNIX,socket.SOCK_STREAM);u.bind(sys.argv[1]);u.listen(16);u.settimeout(8)\nsys.stderr.write('READY\\n');sys.stderr.flush()\ndef pp(a,b):\n try:\n  while True:\n   d=a.recv(4096)\n   if not d: break\n   b.sendall(d)\n except Exception: pass\n finally:\n  try: b.shutdown(socket.SHUT_WR)\n  except Exception: pass\nwhile True:\n try: c,_=u.accept()\n except Exception: break\n t=socket.create_connection(('127.0.0.1',int(sys.argv[2])))\n threading.Thread(target=pp,args=(c,t),daemon=True).start()\n threading.Thread(target=pp,args=(t,c),daemon=True).start()\n";
    let br = proc_spawn_ex(str("python3\0-c\0", py, "\0", sock, "\0", tport, "\0\0"), "", "", true, "", false, true); assert(br > 0);
    rdy.clear();
    for tk in 200 { if (proc_poll(br, 20) & 2) != 0 { let rn = proc_read_err(br, rdy, 64); if rn > 0 && find(rdy, "READY") >= 0 { break; } } }
    var sf = container_stats::Sample { .. };
    assert(container_stats::fetch(sock, "a", 2000, sf) == 0 && sf.id[..] == "a");
    var sl: container_stats::Sample[>..] = [];
    assert(container_stats::fetch_pod(sock, "p", ["a"], 2000, sl) == 0 && sl.len == 1);
    var sb = container_stats::Sandbox { .. };
    assert(container_stats::fetch_sandbox(sock, "p", ["a"], 2000, sb, sl) == 0 && sb.id[..] == "p");
    proc_kill(br, 15); proc_wait(br); proc_close(br);
    proc_kill(ch, 15); proc_wait(ch); proc_close(ch);
    let _ = delete_file(sock);

    // stats_rpc edge cases
    var c = stats_rpc::Call { .. }; var out = str("");
    assert(stats_rpc::invoke_method(c, "bad", "", 10, out) == 1);
    assert(stats_rpc::invoke_method(c, "/a.b/c", "1234", 2, out) == 3);
    assert(stats_rpc::invoke_method(c, "/a.b/c", "ok", 10, out) == 0);
    assert(stats_rpc::invoke_method(c, "/a.b/c", "ok", 10, out) == 2);
    assert(stats_rpc::finish(c, "", 99, out) == 5);
    assert(stats_rpc::finish(c, "", 7, out) == 6);
    assert(stats_rpc::finish(c, "", 0, out) == 2);
    assert(stats_rpc::decode("\x01\x00\x00\x00\x00", 10, out) == 4);
    assert(stats_rpc::decode("\x00\x00\x00\x00\x20", 10, out) == 3);
    assert(stats_rpc::decode("\x00\x00\x00\x00\x05ab", 10, out) == 4);
    var st_dummy: i64 = -1;
    assert(stats_rpc::unary(-1, "/a.b/c", "", 10, 0, out, st_dummy) == 1);
    assert(stats_rpc::unary(-1, "/a.b/c", "", 70000, 1000, out, st_dummy) == 3);
    assert(stats_rpc::end_h2(c, -1, stats_h2::deadline(1000), out) == 2);

    // stats_h2 remaining branches
    var ipos = 0;
    assert(stats_h2::integer("\x7f\x01", ipos, 127) == 128);
    ipos = 0; assert(stats_h2::integer("\x7f", ipos, 127) == -1);
    ipos = 0; assert(stats_h2::integer("\x7f\x80\x80\x80\x80", ipos, 127) == -1);
    var big = str(""); for i in 260 { big.push('a'); }
    var h2f = str(""); stats_h2::field(h2f, big); assert(h2f.len > 260);
    var hst: i64 = -1;
    assert(!stats_h2::headers("\xa8", false, false, "", hst));
    assert(!stats_h2::headers("\x20\x80", false, false, "", hst));
    assert(!stats_h2::headers("\x00\x05:fake\x01x", true, false, "/a/b", hst));
    assert(!stats_h2::headers("\x00\x01a\x01b\x88", false, false, "", hst));
    var huf = str(""); assert(!stats_h2::huffman("\xff\xff\xff\xff", huf));
    let hl = net::listen_tcp("127.0.0.1", 0); assert(hl > 0); defer net::close(hl);
    {
        let fd = net::connect_tcp("127.0.0.1", net::local_port(hl), 1000); let peer = net::accept(hl, 1000);
        assert(fd > 0 && peer > 0); defer net::close(fd); defer net::close(peer);
        var wire = str(""); assert(stats_h2::request_bytes("/s.S/M", "\0\0\0\0\0", wire));
        assert(net::write_all(fd, wire));
        var rbody = str(""); var rcode: i64 = -1;
        assert(stats_h2::receive(peer, stats_h2::deadline(1000), true, "/s.S/M", 1024, rbody, rcode) == 0);
    }
    let h2_cases = [
        "BAD PREFACE 012345678901",
        "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n\x00\x00\x06\x04\x00\x00\x00\x00\x00\x00\x02\x00\x00\x00\x02",
        "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n\x00\x00\x06\x04\x00\x00\x00\x00\x00\x00\x04\x00\x00\x00\x01",
        "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n\x00\x00\x06\x04\x00\x00\x00\x00\x00\x00\x05\x00\x00\x00\x01",
        "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n\x00\x00\x00\x04\x00\x00\x00\x00\x00\x00\x00\x01\x06\x00\x00\x00\x00\x00x",
        "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n\x00\x00\x00\x04\x00\x00\x00\x00\x00\x00\x00\x08\x06\x00\x00\x00\x00\x0012345678\x00\x00\x04\x08\x00\x00\x00\x00\x00\x00\x00\x00\x00",
    ];
    for hc in h2_cases {
        let fd = net::connect_tcp("127.0.0.1", net::local_port(hl), 1000); let peer = net::accept(hl, 1000);
        assert(fd > 0 && peer > 0); defer net::close(fd); defer net::close(peer);
        assert(net::write_all(fd, hc));
        var rbody = str(""); var rcode: i64 = -1;
        assert(stats_h2::receive(peer, stats_h2::deadline(1000), true, "/s.S/M", 1024, rbody, rcode) == 8);
    }
    {
        let fd = net::connect_tcp("127.0.0.1", net::local_port(hl), 1000); let peer = net::accept(hl, 1000);
        assert(fd > 0 && peer > 0); defer net::close(fd); defer net::close(peer);
        var burst = str("\x00\x00\x00\x04\x00\x00\x00\x00\x00");
        for k in 127 { burst.append("\x00\x00\x00\x04\x01\x00\x00\x00\x00"); }
        assert(net::write_all(fd, burst));
        var rbody = str(""); var rcode: i64 = -1;
        assert(stats_h2::receive(peer, stats_h2::deadline(1000), false, "", 1024, rbody, rcode) == 8);
    }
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
