//! Configuration key helpers.

/// Normalises a configuration key: trims surrounding whitespace and
/// lowercases ASCII letters.
///
/// Accepts anything that can be viewed as a string, including owned
/// `String` keys and borrowed `&str` keys.
pub fn normalize_key(key: impl AsRef<str>) -> String {
    key.as_ref().trim().to_ascii_lowercase()
}

/// Returns `true` if two keys refer to the same normalised key.
pub fn keys_match(a: impl AsRef<str>, b: impl AsRef<str>) -> bool {
    normalize_key(a.as_ref()) == normalize_key(b.as_ref())
}
