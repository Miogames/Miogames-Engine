//! Miogames: one decision per engine meter interval. No file I/O on render threads.
use std::sync::{
    Mutex, OnceLock,
    atomic::{AtomicU8, Ordering::Relaxed},
};
static LEVEL: AtomicU8 = AtomicU8::new(0);
static LOAD: AtomicU8 = AtomicU8::new(255);
static PRESSURE: AtomicU8 = AtomicU8::new(0);
pub fn level() -> u8 {
    LEVEL.load(Relaxed)
}
pub fn pressure() -> bool {
    PRESSURE.load(Relaxed) != 0
}
pub fn enabled() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| std::env::var("MIO_ADAPTIVE").as_deref() == Ok("1"))
}
#[derive(Default)]
struct Policy {
    level: u8,
    slow: u8,
    dense: u8,
    stable: u8,
    hot: u8,
    cool: u8,
    cooldown: u8,
    scaled: bool,
}
impl Policy {
    fn tick(&mut self, fps: f64, draws: f64, load: u8, busy: bool, compiling: bool) {
        self.cooldown = self.cooldown.saturating_sub(1);
        if draws < 1500. || compiling || !(5.0..=34.0).contains(&fps) {
            self.slow = 0;
            self.stable = 0;
            self.dense = 0;
            self.hot = 0;
            self.cool = 0;
            return;
        }
        let count = |v: u8, ok: bool| if ok { v.saturating_add(1) } else { 0 };
        self.slow = count(self.slow, fps < 28.5);
        self.stable = count(self.stable, fps >= 29.65 && !busy);
        self.hot = count(self.hot, fps < 28. && (93..=100).contains(&load));
        self.cool = count(self.cool, fps >= 29.65 && load < 78 && !busy);
        // Give regular adaptation time to work before reducing dense scenes further.
        self.dense = count(
            self.dense,
            self.level == 3 && draws > 6000. && fps < 25.,
        );
        if self.dense >= 5 {
            self.level = 4;
            self.slow = 0;
            self.dense = 0;
        } else if self.stable >= 20 {
            self.level = self.level.saturating_sub(1);
            self.stable = 0;
        } else if self.level < 3 && self.slow >= if fps < 25. { 3 } else { 6 } {
            self.level += 1;
            self.slow = 0;
        }
        if self.cooldown == 0
            && ((!self.scaled && self.hot >= 10) || (self.scaled && self.cool >= 30))
        {
            self.scaled = !self.scaled;
            self.cooldown = 60;
            self.cool = 0;
            self.hot = 0;
        }
    }
}
fn monitor() {
    static START: std::sync::Once = std::sync::Once::new();
    START.call_once(|| {
        let Some(dir) = std::env::var_os("MIO_MONITOR_DIR") else {
            return;
        };
        let path = std::path::PathBuf::from(dir).join(format!("gpu-{}.txt", std::process::id()));
        let _ = std::thread::Builder::new()
            .name("mio-load".into())
            .spawn(move || {
                loop {
                    let load = std::fs::metadata(&path)
                        .ok()
                        .filter(|m| m.len() < 16)
                        .and_then(|m| m.modified().ok())
                        .and_then(|t| t.elapsed().ok())
                        .filter(|t| t.as_secs() < 7)
                        .and_then(|_| std::fs::read_to_string(&path).ok())
                        .and_then(|s| s.trim().parse::<u8>().ok())
                        .filter(|&x| x <= 100)
                        .unwrap_or(255);
                    LOAD.store(load, Relaxed);
                    std::thread::sleep(std::time::Duration::from_secs(1));
                }
            });
    });
}
pub(crate) fn sample(fps: f64, draws: f64, cpu: f64, wait: f64) {
    static METER: OnceLock<bool> = OnceLock::new();
    if !*METER.get_or_init(|| std::env::var_os("MIO_MONITOR_DIR").is_some()) && !enabled() {
        return;
    }
    let free = crate::host::available_physical_ram().unwrap_or(u64::MAX) >> 20;
    let commit = crate::host::available_commit_headroom().unwrap_or(u64::MAX) >> 20;
    let (vram, budget) =
        crate::cardmem::figures().map_or((0, 0), |f| (f.used >> 20, f.target() >> 20));
    let pending = crate::pipeline::making();
    let gpu = LOAD.load(Relaxed);
    if enabled() {
        monitor();
        let low = free < 1536 || commit < 3072 || (pressure() && (free < 2304 || commit < 4096));
        PRESSURE.store(low as u8, Relaxed);
        static CONTROL: OnceLock<Mutex<Policy>> = OnceLock::new();
        let mut p = CONTROL
            .get_or_init(Default::default)
            .lock()
            .unwrap_or_else(|e| e.into_inner());
        let was = p.scaled;
        p.tick(
            fps,
            draws,
            gpu,
            low || (budget > 0 && vram + 384 > budget),
            pending > 64,
        );
        LEVEL.store(p.level, Relaxed);
        if was != p.scaled && crate::dlss::live() && crate::dlss::adaptive_dlss() {
            if let Some(base) = std::env::var("LARP_UPSCALER_SCALE")
                .ok()
                .and_then(|s| s.parse::<f64>().ok())
                .filter(|s| (0.5..=0.67).contains(s))
            {
                let scale = if p.scaled {
                    (base - 0.06).max(0.45)
                } else {
                    base
                };
                crate::dlss::ask_scale(scale);
                tracing::info!("Miogames requested DLSS scale {scale:.3} at frame reset");
            }
        }
    }
    tracing::info!(
        "MIO sample fps={fps:.2} draws={draws:.0} prep={cpu:.2} wait={wait:.2} vram={vram} budget={budget} free={free} pending={pending} level={} pressure={} gpu3d={:?}",
        level(),
        pressure(),
        (gpu <= 100).then_some(gpu)
    );
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn dense_scenes_require_sustained_load_and_restore_one_step() {
        let mut p = Policy { level: 3, ..Default::default() };
        for _ in 0..4 {
            p.tick(22., 7000., 255, false, false);
        }
        assert_eq!(p.level, 3);
        p.tick(22., 7000., 255, false, true);
        for _ in 0..4 {
            p.tick(22., 7000., 255, false, false);
        }
        assert_eq!(p.level, 3);
        for _ in 0..20 {
            p.tick(22., 7000., 255, false, false);
        }
        assert_eq!(p.level, 4);
        assert!(!p.scaled);
        for _ in 0..20 {
            p.tick(30., 4000., 60, false, false);
        }
        assert_eq!(p.level, 3);
    }
    #[test]
    fn menu_and_compilation_do_not_cut_detail() {
        let mut p = Policy::default();
        for _ in 0..90 {
            p.tick(20., 10., 99, false, false);
            p.tick(17., 7000., 98, false, true);
        }
        assert_eq!(p.level, 0);
        assert!(!p.scaled);
    }
    #[test]
    fn low_fps_is_bounded_and_recovers_slowly() {
        let mut p = Policy::default();
        for _ in 0..15 {
            p.tick(21., 6000., 255, false, false);
        }
        assert_eq!(p.level, 3);
        assert!(!p.scaled);
        for _ in 0..19 {
            p.tick(30., 6000., 55, false, false);
        }
        assert_eq!(p.level, 3);
        for _ in 0..41 {
            p.tick(30., 6000., 55, false, false);
        }
        assert_eq!(p.level, 0);
    }
    #[test]
    fn resolution_needs_sustained_gpu_load() {
        let mut p = Policy::default();
        for _ in 0..20 {
            p.tick(24., 6000., 54, false, false);
        }
        assert!(!p.scaled);
        for _ in 0..10 {
            p.tick(24., 6000., 95, false, false);
        }
        assert!(p.scaled);
        for _ in 0..59 {
            p.tick(30., 6000., 38, false, false);
        }
        assert!(p.scaled);
        p.tick(30., 6000., 38, false, false);
        assert!(!p.scaled);
    }
}
