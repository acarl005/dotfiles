use std::collections::HashMap;
use std::ffi::CString;
use std::fs;
use std::io::{self, BufRead, Write};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Condvar, Mutex};
use std::thread;
use std::time::{Duration, Instant};

#[repr(C)]
struct StatVfs {
    f_bsize: u64,
    f_frsize: u64,
    f_blocks: u64,
    f_bfree: u64,
    f_bavail: u64,
    f_files: u64,
    f_ffree: u64,
    f_favail: u64,
    f_fsid: u64,
    f_flag: u64,
    f_namemax: u64,
    __f_spare: [i32; 6],
}

extern "C" {
    fn statvfs(path: *const i8, buf: *mut StatVfs) -> i32;
}

fn read_trimmed(path: &Path) -> Option<String> {
    fs::read_to_string(path).ok().map(|s| s.trim().to_string())
}

fn read_u64(path: &Path) -> Option<u64> {
    read_trimmed(path)?.parse::<u64>().ok()
}

fn read_i64(path: &Path) -> Option<i64> {
    read_trimmed(path)?.parse::<i64>().ok()
}

fn json_escape(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            c if (c as u32) < 0x20 => {}
            c => out.push(c),
        }
    }
    out
}

#[derive(Default, Clone, Copy)]
struct CpuTimes {
    idle: u64,
    total: u64,
}

fn read_cpu_times() -> (CpuTimes, Vec<CpuTimes>) {
    let mut agg = CpuTimes::default();
    let mut cores = Vec::new();
    let Ok(content) = fs::read_to_string("/proc/stat") else {
        return (agg, cores);
    };
    for line in content.lines() {
        if !line.starts_with("cpu") {
            break;
        }
        let mut parts = line.split_whitespace();
        let Some(tag) = parts.next() else { continue };
        let nums: Vec<u64> = parts.filter_map(|p| p.parse::<u64>().ok()).collect();
        if nums.len() < 4 {
            continue;
        }
        let idle = nums[3] + nums.get(4).copied().unwrap_or(0);
        let total: u64 = nums.iter().sum();
        let ct = CpuTimes { idle, total };
        if tag == "cpu" {
            agg = ct;
        } else if tag.as_bytes()[3].is_ascii_digit() {
            cores.push(ct);
        }
    }
    (agg, cores)
}

fn cpu_pct(prev: CpuTimes, cur: CpuTimes) -> f64 {
    let dt = cur.total.saturating_sub(prev.total);
    let di = cur.idle.saturating_sub(prev.idle);
    if dt == 0 {
        0.0
    } else {
        ((dt.saturating_sub(di)) as f64 / dt as f64 * 100.0).clamp(0.0, 100.0)
    }
}

fn read_avg_cpu_ghz(num_cores: usize) -> f64 {
    let mut sum_khz = 0u64;
    let mut count = 0u64;
    for i in 0..num_cores {
        let p = format!("/sys/devices/system/cpu/cpu{i}/cpufreq/scaling_cur_freq");
        if let Some(khz) = read_u64(Path::new(&p)) {
            sum_khz += khz;
            count += 1;
        }
    }
    if count == 0 {
        0.0
    } else {
        (sum_khz as f64 / count as f64) / 1_000_000.0
    }
}

struct MemInfo {
    total: f64,
    used: f64,
    cache: f64,
    swap_total: f64,
    swap_used: f64,
    app: f64,
    kern: f64,
    file_cache: f64,
    dirty: f64,
}

fn read_meminfo() -> MemInfo {
    let mut mem_total = 0u64;
    let mut mem_free = 0u64;
    let mut mem_avail = 0u64;
    let mut buffers = 0u64;
    let mut cached = 0u64;
    let mut sreclaim = 0u64;
    let mut anon_pages = 0u64;
    let mut shmem = 0u64;
    let mut dirty = 0u64;
    let mut writeback = 0u64;
    let mut swap_total = 0u64;
    let mut swap_free = 0u64;

    if let Ok(content) = fs::read_to_string("/proc/meminfo") {
        for line in content.lines() {
            let mut it = line.split_whitespace();
            let Some(k) = it.next() else { continue };
            let Some(v) = it.next().and_then(|x| x.parse::<u64>().ok()) else {
                continue;
            };
            match k {
                "MemTotal:" => mem_total = v,
                "MemFree:" => mem_free = v,
                "MemAvailable:" => mem_avail = v,
                "Buffers:" => buffers = v,
                "Cached:" => cached = v,
                "SReclaimable:" => sreclaim = v,
                "AnonPages:" => anon_pages = v,
                "Shmem:" => shmem = v,
                "Dirty:" => dirty = v,
                "Writeback:" => writeback = v,
                "SwapTotal:" => swap_total = v,
                "SwapFree:" => swap_free = v,
                _ => {}
            }
        }
    }
    let kib_to_gib = 1024.0 * 1024.0;
    let used = mem_total.saturating_sub(mem_avail);
    let cache = buffers + cached + sreclaim;
    let swap_used = swap_total.saturating_sub(swap_free);

    // Non-overlapping physical RAM partition: app + kern + file_cache + dirty + free == mem_total
    let allocated = mem_total.saturating_sub(mem_free);
    let dirty_kib = dirty + writeback;
    let app_kib = (anon_pages + shmem).min(allocated);
    let file_cache_kib = (buffers + cached)
        .saturating_sub(shmem)
        .saturating_sub(dirty_kib)
        .min(allocated.saturating_sub(app_kib));
    let dirty_clamped = dirty_kib.min(allocated.saturating_sub(app_kib + file_cache_kib));
    let kern_kib = allocated.saturating_sub(app_kib + file_cache_kib + dirty_clamped);

    MemInfo {
        total: mem_total as f64 / kib_to_gib,
        used: used as f64 / kib_to_gib,
        cache: cache as f64 / kib_to_gib,
        swap_total: swap_total as f64 / kib_to_gib,
        swap_used: swap_used as f64 / kib_to_gib,
        app: app_kib as f64 / kib_to_gib,
        kern: kern_kib as f64 / kib_to_gib,
        file_cache: file_cache_kib as f64 / kib_to_gib,
        dirty: dirty_clamped as f64 / kib_to_gib,
    }
}

fn read_proc_ticks() -> HashMap<u32, (String, u64)> {
    let mut map = HashMap::new();
    let Ok(entries) = fs::read_dir("/proc") else {
        return map;
    };
    for entry in entries.flatten() {
        let name = entry.file_name();
        let Some(s) = name.to_str() else { continue };
        let Ok(pid) = s.parse::<u32>() else { continue };
        let stat_path = entry.path().join("stat");
        let Ok(stat) = fs::read_to_string(&stat_path) else {
            continue;
        };
        let Some(lparen) = stat.find('(') else { continue };
        let Some(rparen) = stat.rfind(')') else { continue };
        if rparen <= lparen {
            continue;
        }
        let comm = stat[lparen + 1..rparen].to_string();
        let rest = &stat[rparen + 2..];
        let fields: Vec<&str> = rest.split_whitespace().collect();
        // utime is field 14 overall => index 11 after state (field 3)
        if fields.len() > 12 {
            let utime = fields[11].parse::<u64>().unwrap_or(0);
            let stime = fields[12].parse::<u64>().unwrap_or(0);
            map.insert(pid, (comm, utime + stime));
        }
    }
    map
}

fn read_net_bytes() -> (u64, u64) {
    let mut rx = 0u64;
    let mut tx = 0u64;
    if let Ok(content) = fs::read_to_string("/proc/net/dev") {
        for line in content.lines().skip(2) {
            let Some((iface, rest)) = line.split_once(':') else {
                continue;
            };
            let iface = iface.trim();
            if iface == "lo" || iface.starts_with("veth") || iface.starts_with("docker") {
                continue;
            }
            let nums: Vec<u64> = rest
                .split_whitespace()
                .filter_map(|p| p.parse::<u64>().ok())
                .collect();
            if nums.len() >= 9 {
                rx += nums[0];
                tx += nums[8];
            }
        }
    }
    (rx, tx)
}

fn read_disk_sectors() -> u64 {
    let mut sectors = 0u64;
    if let Ok(content) = fs::read_to_string("/proc/diskstats") {
        for line in content.lines() {
            let f: Vec<&str> = line.split_whitespace().collect();
            if f.len() < 10 {
                continue;
            }
            let dev = f[2];
            // Only count whole NVMe/SATA/virtio disks, not individual partitions
            let is_whole_nvme = dev.starts_with("nvme") && !dev.contains('p');
            let is_whole_sd = (dev.starts_with("sd") || dev.starts_with("vd"))
                && !dev.bytes().last().is_some_and(|b| b.is_ascii_digit());
            if is_whole_nvme || is_whole_sd {
                let r_sec = f[5].parse::<u64>().unwrap_or(0);
                let w_sec = f[9].parse::<u64>().unwrap_or(0);
                sectors += r_sec + w_sec;
            }
        }
    }
    sectors
}

fn disk_usage_pct_and_tb(path: &str) -> (f64, f64) {
    let Ok(cpath) = CString::new(path) else {
        return (0.0, 0.0);
    };
    let mut buf = std::mem::MaybeUninit::<StatVfs>::zeroed();
    let rc = unsafe { statvfs(cpath.as_ptr(), buf.as_mut_ptr()) };
    if rc != 0 {
        return (0.0, 0.0);
    }
    let st = unsafe { buf.assume_init() };
    let total = st.f_blocks.saturating_mul(st.f_frsize);
    let free = st.f_bfree.saturating_mul(st.f_frsize);
    let used = total.saturating_sub(free);
    let pct = if total == 0 {
        0.0
    } else {
        (used as f64 / total as f64 * 100.0).clamp(0.0, 100.0)
    };
    let tb = total as f64 / 1_000_000_000_000.0;
    (pct, tb)
}

struct SensorPaths {
    cpu_temp: Option<PathBuf>,
    nvme_temp: Option<PathBuf>,
    cpu_fan: Option<PathBuf>,
    gpu_fan: Option<PathBuf>,
    battery: Option<PathBuf>,
    dgpu_runtime_status: Option<PathBuf>,
    dgpu_power_state: Option<PathBuf>,
    dgpu_active_time: Option<PathBuf>,
    dgpu_suspended_time: Option<PathBuf>,
}

fn discover_sensors() -> SensorPaths {
    let mut sp = SensorPaths {
        cpu_temp: None,
        nvme_temp: None,
        cpu_fan: None,
        gpu_fan: None,
        battery: None,
        dgpu_runtime_status: None,
        dgpu_power_state: None,
        dgpu_active_time: None,
        dgpu_suspended_time: None,
    };

    if let Ok(entries) = fs::read_dir("/sys/class/hwmon") {
        for entry in entries.flatten() {
            let p = entry.path();
            let Some(name) = read_trimmed(&p.join("name")) else {
                continue;
            };
            match name.as_str() {
                "coretemp" | "k10temp" | "zenpower" => {
                    if sp.cpu_temp.is_none() && p.join("temp1_input").exists() {
                        sp.cpu_temp = Some(p.join("temp1_input"));
                    }
                }
                "nvme" => {
                    if sp.nvme_temp.is_none() && p.join("temp1_input").exists() {
                        sp.nvme_temp = Some(p.join("temp1_input"));
                    }
                }
                "asus" | "asus-ec-sensors" => {
                    if p.join("fan1_input").exists() {
                        sp.cpu_fan = Some(p.join("fan1_input"));
                    }
                    if p.join("fan2_input").exists() {
                        sp.gpu_fan = Some(p.join("fan2_input"));
                    }
                }
                _ => {}
            }
        }
    }

    if let Ok(entries) = fs::read_dir("/sys/class/power_supply") {
        for entry in entries.flatten() {
            let p = entry.path();
            if read_trimmed(&p.join("type")).as_deref() == Some("Battery") {
                sp.battery = Some(p);
                break;
            }
        }
    }

    // Discover NVIDIA VGA/3D controller WITHOUT waking it: only store power/runtime_status and power_state paths
    if let Ok(entries) = fs::read_dir("/sys/bus/pci/devices") {
        for entry in entries.flatten() {
            let p = entry.path();
            let vendor = read_trimmed(&p.join("vendor"));
            let class = read_trimmed(&p.join("class"));
            if vendor.as_deref() == Some("0x10de")
                && class.as_deref().is_some_and(|c| c.starts_with("0x03"))
            {
                let rs = p.join("power/runtime_status");
                let ps = p.join("power_state");
                if rs.exists() || ps.exists() {
                    if rs.exists() {
                        sp.dgpu_runtime_status = Some(rs);
                    }
                    if ps.exists() {
                        sp.dgpu_power_state = Some(ps);
                    }
                    sp.dgpu_active_time = Some(p.join("power/runtime_active_time"));
                    sp.dgpu_suspended_time = Some(p.join("power/runtime_suspended_time"));
                    break;
                }
            }
        }
    }

    sp
}

fn read_dgpu_stats() -> Option<(u32, u64)> {
    let out = std::process::Command::new("nvidia-smi")
        .args([
            "--query-gpu=utilization.gpu,memory.used",
            "--format=csv,noheader,nounits",
        ])
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let s = String::from_utf8_lossy(&out.stdout);
    let line = s.lines().next()?;
    let mut parts = line.split(',');
    let util = parts.next()?.trim().parse::<u32>().ok()?;
    let mem_mib = parts.next()?.trim().parse::<u64>().ok().unwrap_or(0);
    Some((util, mem_mib))
}

fn read_battery(bat_dir: &Option<PathBuf>) -> (u64, String, f64) {
    let Some(dir) = bat_dir else {
        return (100, "AC".to_string(), 0.0);
    };
    let pct = read_u64(&dir.join("capacity")).unwrap_or(0);
    let status = read_trimmed(&dir.join("status")).unwrap_or_else(|| "Unknown".to_string());
    let power_w = if let Some(uw) = read_i64(&dir.join("power_now")) {
        (uw.unsigned_abs() as f64) / 1_000_000.0
    } else if let (Some(ua), Some(uv)) = (
        read_i64(&dir.join("current_now")),
        read_i64(&dir.join("voltage_now")),
    ) {
        (ua.unsigned_abs() as f64 * uv.unsigned_abs() as f64) / 1_000_000_000_000.0
    } else {
        0.0
    };
    (pct, status, power_w)
}

fn read_os_name() -> String {
    let Ok(content) = fs::read_to_string("/etc/os-release") else {
        return "Linux".to_string();
    };
    let mut name = None;
    let mut pretty = None;
    for line in content.lines() {
        if let Some(v) = line.strip_prefix("NAME=") {
            name = Some(v.trim_matches('"').trim_matches('\'').to_string());
        } else if let Some(v) = line.strip_prefix("PRETTY_NAME=") {
            pretty = Some(v.trim_matches('"').trim_matches('\'').to_string());
        }
    }
    name.or(pretty).unwrap_or_else(|| "Linux".to_string())
}

fn read_uptime_secs() -> u64 {
    fs::read_to_string("/proc/uptime")
        .ok()
        .and_then(|s| s.split_whitespace().next()?.parse::<f64>().ok())
        .map(|v| v as u64)
        .unwrap_or(0)
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let once = args.iter().any(|a| a == "--once");
    let interval_ms: u64 = args
        .windows(2)
        .find(|w| w[0] == "--interval-ms")
        .and_then(|w| w[1].parse().ok())
        .unwrap_or(2000);

    let hostname = read_trimmed(Path::new("/etc/hostname")).unwrap_or_else(|| "linux".to_string());
    let kernel =
        read_trimmed(Path::new("/proc/sys/kernel/osrelease")).unwrap_or_else(|| "linux".to_string());
    let os_name = read_os_name();
    let sensors = discover_sensors();

    // Pause/resume gate controlled via stdin lines ("pause" / "resume")
    let pause_state = Arc::new((Mutex::new(false), Condvar::new()));
    if !once {
        let ps = Arc::clone(&pause_state);
        thread::spawn(move || {
            let stdin = io::stdin();
            for line in stdin.lock().lines().map_while(Result::ok) {
                let cmd = line.trim();
                let (lock, cvar) = &*ps;
                let mut paused = lock.lock().unwrap();
                if cmd == "pause" {
                    *paused = true;
                } else if cmd == "resume" {
                    *paused = false;
                    cvar.notify_all();
                }
            }
        });
    }

    let (mut prev_cpu, mut prev_cores) = read_cpu_times();
    let mut prev_procs = read_proc_ticks();
    let mut prev_net = read_net_bytes();
    let mut prev_sectors = read_disk_sectors();
    let mut prev_time = Instant::now();
    let mut last_disk_check = Instant::now() - Duration::from_secs(120);
    let mut cached_disk = (0.0f64, 0.0f64, 0.0f64); // (root_pct, home_pct, total_tb)
    const DGPU_D0_GRACE: Duration = Duration::from_secs(10);
    const DGPU_IDLE_BACKOFF: Duration = Duration::from_secs(30);
    const DGPU_ACTIVE_POLL: Duration = Duration::from_secs(4);
    const DGPU_IDLE_MEM_MIB: u64 = 50;

    let mut dgpu_d0_since: Option<Instant> = None;
    let mut dgpu_next_poll: Option<Instant> = None;
    let mut dgpu_last_util: u32 = 0;

    if once {
        thread::sleep(Duration::from_millis(250));
    }

    let stdout = io::stdout();
    let mut out = io::BufWriter::new(stdout.lock());

    loop {
        if !once {
            // Sleep for interval, or park completely on Condvar if paused
            let (lock, cvar) = &*pause_state;
            let mut was_paused = false;
            let mut paused = lock.lock().unwrap();
            while *paused {
                was_paused = true;
                paused = cvar.wait(paused).unwrap();
            }
            drop(paused);
            thread::sleep(Duration::from_millis(interval_ms));
            let mut paused = lock.lock().unwrap();
            while *paused {
                was_paused = true;
                paused = cvar.wait(paused).unwrap();
            }
            if was_paused {
                dgpu_d0_since = None;
                dgpu_next_poll = None;
                dgpu_last_util = 0;
            }
        }

        let now = Instant::now();
        let dt = now.duration_since(prev_time).as_secs_f64().max(0.05);
        prev_time = now;

        let (cur_cpu, cur_cores) = read_cpu_times();
        let cpu_total = cpu_pct(prev_cpu, cur_cpu);
        let core_pcts: Vec<f64> = prev_cores
            .iter()
            .zip(cur_cores.iter())
            .map(|(p, c)| cpu_pct(*p, *c))
            .collect();
        let total_cpu_ticks = cur_cpu.total.saturating_sub(prev_cpu.total).max(1);
        prev_cpu = cur_cpu;
        prev_cores = cur_cores;

        let cpu_ghz = read_avg_cpu_ghz(core_pcts.len());
        let cpu_temp = sensors
            .cpu_temp
            .as_ref()
            .and_then(|p| read_u64(p))
            .map(|m| m as f64 / 1000.0)
            .unwrap_or(0.0);
        let nvme_temp = sensors
            .nvme_temp
            .as_ref()
            .and_then(|p| read_u64(p))
            .map(|m| m as f64 / 1000.0)
            .unwrap_or(0.0);
        let cpu_fan = sensors
            .cpu_fan
            .as_ref()
            .and_then(|p| read_u64(p))
            .unwrap_or(0);
        let gpu_fan = sensors
            .gpu_fan
            .as_ref()
            .and_then(|p| read_u64(p))
            .unwrap_or(0);
        let (bat_pct, bat_status, power_w) = read_battery(&sensors.battery);
        let dgpu_status = sensors
            .dgpu_runtime_status
            .as_ref()
            .and_then(|p| read_trimmed(p))
            .unwrap_or_else(|| "none".to_string());
        let dgpu_state = sensors
            .dgpu_power_state
            .as_ref()
            .and_then(|p| read_trimmed(p))
            .unwrap_or_else(|| "unknown".to_string());
        let dgpu_active_s = sensors
            .dgpu_active_time
            .as_ref()
            .and_then(|p| read_u64(p))
            .unwrap_or(0)
            / 1000;
        let dgpu_suspended_s = sensors
            .dgpu_suspended_time
            .as_ref()
            .and_then(|p| read_u64(p))
            .unwrap_or(0)
            / 1000;
        let dgpu_util = if dgpu_state.eq_ignore_ascii_case("D0") {
            let since = *dgpu_d0_since.get_or_insert(now);
            if now.duration_since(since) < DGPU_D0_GRACE {
                0
            } else if dgpu_next_poll.is_some_and(|next| now < next) {
                dgpu_last_util
            } else {
                match read_dgpu_stats() {
                    Some((u, mem_mib)) if mem_mib >= DGPU_IDLE_MEM_MIB && u > 0 => {
                        dgpu_last_util = u;
                        dgpu_next_poll = Some(now + DGPU_ACTIVE_POLL);
                    }
                    _ => {
                        dgpu_last_util = 0;
                        dgpu_next_poll = Some(now + DGPU_IDLE_BACKOFF);
                    }
                }
                dgpu_last_util
            }
        } else {
            dgpu_d0_since = None;
            dgpu_next_poll = None;
            dgpu_last_util = 0;
            0
        };

        let mem = read_meminfo();

        let cur_procs = read_proc_ticks();
        let mut by_name: HashMap<String, f64> = HashMap::new();
        let ncpus = core_pcts.len().max(1) as f64;
        for (pid, (comm, cur_t)) in &cur_procs {
            if let Some((_, prev_t)) = prev_procs.get(pid) {
                let d = cur_t.saturating_sub(*prev_t);
                if d > 0 {
                    let pct = (d as f64 / total_cpu_ticks as f64) * 100.0 * ncpus;
                    *by_name.entry(comm.clone()).or_insert(0.0) += pct;
                }
            }
        }
        prev_procs = cur_procs;
        let mut top_procs: Vec<(String, f64)> = by_name.into_iter().collect();
        top_procs.sort_by(|a, b| b.1.partial_cmp(&a.1).unwrap_or(std::cmp::Ordering::Equal));
        top_procs.truncate(5);

        let cur_net = read_net_bytes();
        let rx_mbs = cur_net.0.saturating_sub(prev_net.0) as f64 / dt / (1024.0 * 1024.0);
        let tx_mbs = cur_net.1.saturating_sub(prev_net.1) as f64 / dt / (1024.0 * 1024.0);
        prev_net = cur_net;

        let cur_sectors = read_disk_sectors();
        let io_mbs = cur_sectors.saturating_sub(prev_sectors) as f64 * 512.0 / dt / (1024.0 * 1024.0);
        prev_sectors = cur_sectors;

        if now.duration_since(last_disk_check) >= Duration::from_secs(60) {
            let (root_pct, root_tb) = disk_usage_pct_and_tb("/");
            let (home_pct, _) = disk_usage_pct_and_tb("/home");
            cached_disk = (root_pct, home_pct, root_tb);
            last_disk_check = now;
        }

        let uptime = read_uptime_secs();

        let _ = write!(
            out,
            "{{\"hostname\":\"{}\",\"os\":\"{}\",\"kernel\":\"{}\",\"uptime\":{},\"cpu\":{:.1},\"cpu_ghz\":{:.2},\"cpu_temp\":{:.1},\"cores\":[",
            json_escape(&hostname),
            json_escape(&os_name),
            json_escape(&kernel),
            uptime,
            cpu_total,
            cpu_ghz,
            cpu_temp
        );
        for (i, c) in core_pcts.iter().enumerate() {
            if i > 0 {
                let _ = write!(out, ",");
            }
            let _ = write!(out, "{:.1}", c);
        }
        let _ = write!(
            out,
            "],\"mem_total\":{:.2},\"mem_used\":{:.2},\"mem_cache\":{:.2},\"mem_app\":{:.2},\"mem_kern\":{:.2},\"mem_file_cache\":{:.2},\"mem_dirty\":{:.4},\"swap_total\":{:.2},\"swap_used\":{:.2},\"procs\":[",
            mem.total,
            mem.used,
            mem.cache,
            mem.app,
            mem.kern,
            mem.file_cache,
            mem.dirty,
            mem.swap_total,
            mem.swap_used
        );
        for (i, (name, pct)) in top_procs.iter().enumerate() {
            if i > 0 {
                let _ = write!(out, ",");
            }
            let _ = write!(out, "{{\"name\":\"{}\",\"cpu\":{:.1}}}", json_escape(name), pct);
        }
        let _ = writeln!(
            out,
            "],\"cpu_fan\":{},\"gpu_fan\":{},\"nvme_temp\":{:.1},\"power_w\":{:.1},\"bat_pct\":{},\"bat_status\":\"{}\",\"dgpu\":\"{}\",\"dgpu_state\":\"{}\",\"dgpu_util\":{},\"dgpu_active_s\":{},\"dgpu_suspended_s\":{},\"rx_mbs\":{:.2},\"tx_mbs\":{:.2},\"disk_root\":{:.1},\"disk_home\":{:.1},\"disk_tb\":{:.2},\"disk_io\":{:.2}}}",
            cpu_fan,
            gpu_fan,
            nvme_temp,
            power_w,
            bat_pct,
            json_escape(&bat_status),
            json_escape(&dgpu_status),
            json_escape(&dgpu_state),
            dgpu_util,
            dgpu_active_s,
            dgpu_suspended_s,
            rx_mbs,
            tx_mbs,
            cached_disk.0,
            cached_disk.1,
            cached_disk.2,
            io_mbs
        );
        if out.flush().is_err() {
            break;
        }
        if once {
            break;
        }
    }
}
