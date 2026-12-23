//! Shared contract for `Registry`, used unchanged by both sides of pair B.

use rcr_b_registry::Registry;

fn assert_send_sync<T: Send + Sync>() {}

#[test]
fn registry_can_be_shared_across_threads() {
    assert_send_sync::<Registry>();

    let registry = Registry::new();
    let workers: Vec<_> = (0..4)
        .map(|_| {
            let worker = registry.clone();
            std::thread::spawn(move || {
                for _ in 0..250 {
                    worker.increment("jobs");
                }
            })
        })
        .collect();
    for worker in workers {
        worker.join().expect("worker thread panicked");
    }
    assert_eq!(registry.get("jobs"), 1000);
}

#[test]
fn clones_share_state() {
    let a = Registry::new();
    let b = a.clone();
    assert_eq!(a.increment("x"), 1);
    assert_eq!(b.increment("x"), 2);
    assert_eq!(a.get("x"), 2);
}

#[test]
fn unknown_names_read_as_zero() {
    let registry = Registry::new();
    assert_eq!(registry.get("missing"), 0);
}

#[test]
fn counters_are_independent_per_name() {
    let registry = Registry::new();
    registry.increment("a");
    registry.increment("b");
    registry.increment("b");
    assert_eq!(registry.get("a"), 1);
    assert_eq!(registry.get("b"), 2);
}
