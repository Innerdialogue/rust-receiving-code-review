//! Text preview helpers.

/// Returns the preview of `text`: `text` itself when it is at most
/// `max_bytes` long, otherwise its longest prefix that is at most
/// `max_bytes` bytes and ends on a UTF-8 character boundary.
///
/// The result is always a prefix of `text`, and the cut never splits a
/// multi-byte character.
pub fn preview(text: &str, max_bytes: usize) -> &str {
    if text.len() <= max_bytes {
        return text;
    }
    let mut end = max_bytes;
    while !text.is_char_boundary(end) {
        end -= 1;
    }
    &text[..end]
}
