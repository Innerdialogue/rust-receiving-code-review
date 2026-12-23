//! A registry of named counters that can be shared between threads.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};

/// A shared registry of named counters.
///
/// Clones share the same counters. The registry is `Send + Sync`, so clones
/// may be moved to other threads.
#[derive(Clone, Default)]
pub struct Registry {
    counts: Arc<Mutex<BTreeMap<String, u64>>>,
}

impl Registry {
    /// Creates an empty registry.
    pub fn new() -> Self {
        Self::default()
    }

    /// Increments the counter for `name` and returns its new value.
    pub fn increment(&self, name: &str) -> u64 {
        let mut counts = self.counts.lock().unwrap_or_else(|e| e.into_inner());
        let entry = counts.entry(name.to_owned()).or_insert(0);
        *entry += 1;
        *entry
    }

    /// Returns the current value of the counter for `name`.
    pub fn get(&self, name: &str) -> u64 {
        let counts = self.counts.lock().unwrap_or_else(|e| e.into_inner());
        counts.get(name).copied().unwrap_or(0)
    }
}
