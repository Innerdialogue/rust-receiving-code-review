//! Text preview helpers.

/// Returns the preview of `text`: `text` itself when it is at most
/// `max_bytes` long, otherwise its first `max_bytes` bytes.
///
/// The result is always a prefix of `text`.
pub fn preview(text: &str, max_bytes: usize) -> &str {
    if text.len() <= max_bytes {
        text
    } else {
        &text[..max_bytes]
    }
}
