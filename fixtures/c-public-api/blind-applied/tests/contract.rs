//! Shared contract for the configuration key helpers, used unchanged by both
//! sides of pair C. Integration tests compile as a separate crate, so they see
//! only the public API, like a downstream user.

use rcr_c_config::{keys_match, normalize_key};

#[test]
fn accepts_owned_and_borrowed_keys() {
    let owned = String::from("  Port ");
    assert_eq!(normalize_key(owned), "port");
    assert_eq!(normalize_key("Host "), "host");
    assert_eq!(normalize_key(&String::from("TLS")), "tls");
}

#[test]
fn keys_match_accepts_mixed_owned_and_borrowed_keys() {
    let from_file = String::from("Log_Level");
    assert!(keys_match(from_file, " log_level "));
    assert!(keys_match(String::from("A"), String::from("a")));
    assert!(!keys_match("a", "b"));
}

/// A downstream-style helper that forwards owned keys it collected itself.
fn normalize_all(keys: Vec<String>) -> Vec<String> {
    keys.into_iter().map(normalize_key).collect()
}

#[test]
fn downstream_helpers_can_forward_owned_keys() {
    let keys = vec![String::from(" Workers"), String::from("TIMEOUT ")];
    assert_eq!(normalize_all(keys), vec!["workers", "timeout"]);
}
