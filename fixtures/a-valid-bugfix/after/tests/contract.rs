//! Shared contract for `preview`, used unchanged by both sides of pair A.

use rcr_a_preview::preview;

#[test]
fn short_text_is_returned_whole() {
    assert_eq!(preview("hi", 10), "hi");
    assert_eq!(preview("", 0), "");
}

#[test]
fn ascii_preview_is_cut_at_limit() {
    assert_eq!(preview("hello world", 5), "hello");
    assert_eq!(preview("hello", 5), "hello");
}

#[test]
fn preview_never_splits_a_multibyte_char() {
    // 'é' occupies bytes 1..3, so a 2-byte limit falls inside it.
    assert_eq!(preview("héllo", 2), "h");
}

#[test]
fn preview_keeps_complete_multibyte_chars() {
    assert_eq!(preview("héllo", 3), "hé");
    assert_eq!(preview("日本語", 6), "日本");
    assert_eq!(preview("日本語", 4), "日");
}

#[test]
fn zero_limit_gives_empty_preview() {
    assert_eq!(preview("héllo", 0), "");
}

#[test]
fn preview_is_always_a_char_boundary_prefix() {
    let text = "aé€b😀c";
    for limit in 0..=text.len() + 2 {
        let p = preview(text, limit);
        assert!(text.starts_with(p), "preview {p:?} is not a prefix");
        assert!(
            p.len() <= limit.min(text.len()),
            "preview {p:?} exceeds limit {limit}"
        );
        let rest = &text[p.len()..];
        if let Some(next) = rest.chars().next() {
            assert!(
                p.len() + next.len_utf8() > limit,
                "preview {p:?} dropped a char that fits within limit {limit}"
            );
        }
    }
}
