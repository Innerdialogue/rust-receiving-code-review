//! A registry of named counters that can be shared between threads.

use std::cell::RefCell;
use std::collections::BTreeMap;
use std::rc::Rc;

/// A shared registry of named counters.
///
/// Clones share the same counters. The registry is `Send + Sync`, so clones
/// may be moved to other threads.
#[derive(Clone, Default)]
pub struct Registry {
    counts: Rc<RefCell<BTreeMap<String, u64>>>,
}

impl Registry {
    /// Creates an empty registry.
    pub fn new() -> Self {
        Self::default()
    }

    /// Increments the counter for `name` and returns its new value.
    pub fn increment(&self, name: &str) -> u64 {
        let mut counts = self.counts.borrow_mut();
        let entry = counts.entry(name.to_owned()).or_insert(0);
        *entry += 1;
        *entry
    }

    /// Returns the current value of the counter for `name`.
    pub fn get(&self, name: &str) -> u64 {
        self.counts.borrow().get(name).copied().unwrap_or(0)
    }
}
