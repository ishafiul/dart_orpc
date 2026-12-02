//! The header names a request record sends as an id instead of text.
//!
//! A known name is written as `0x8000 | id` in the name length of its
//! header block entry, with no name bytes. Dart finds a header by comparing
//! ids and never decodes the name. `lib/src/http/headers/header_names.dart`
//! has the same list in the same order; a test there checks it against
//! this file. Changing the list changes the record layout and must bump
//! [`crate::ABI_VERSION`].

use std::sync::LazyLock;

/// Marks a known name in the name length of a header block entry.
pub const KNOWN: u16 = 0x8000;

/// The known names, lowercase. The index is the id.
pub const NAMES: [&str; 46] = [
    "host",
    "connection",
    "user-agent",
    "accept",
    "accept-encoding",
    "accept-language",
    "cookie",
    "referer",
    "origin",
    "content-type",
    "content-length",
    "cache-control",
    "pragma",
    "authorization",
    "if-none-match",
    "if-modified-since",
    "if-match",
    "if-unmodified-since",
    "if-range",
    "range",
    "upgrade",
    "upgrade-insecure-requests",
    "transfer-encoding",
    "te",
    "expect",
    "dnt",
    "priority",
    "sec-ch-ua",
    "sec-ch-ua-mobile",
    "sec-ch-ua-platform",
    "sec-fetch-dest",
    "sec-fetch-mode",
    "sec-fetch-site",
    "sec-fetch-user",
    "sec-websocket-key",
    "sec-websocket-version",
    "sec-websocket-protocol",
    "sec-websocket-extensions",
    "x-forwarded-for",
    "x-forwarded-host",
    "x-forwarded-proto",
    "x-real-ip",
    "x-request-id",
    "traceparent",
    "tracestate",
    "forwarded",
];

/// Longest known name.
const LONGEST: usize = 25;

/// Ids of the known names, by name length.
static BY_LENGTH: LazyLock<[Vec<u8>; LONGEST + 1]> = LazyLock::new(|| {
    let mut by_length: [Vec<u8>; LONGEST + 1] = Default::default();
    for (id, name) in NAMES.iter().enumerate() {
        by_length[name.len()].push(u8::try_from(id).unwrap_or(u8::MAX));
    }
    by_length
});

/// The id of `name`, in any case, if it is a known name.
#[must_use]
pub fn id_of(name: &[u8]) -> Option<u8> {
    let candidates = BY_LENGTH.get(name.len())?;
    candidates
        .iter()
        .copied()
        .find(|&id| NAMES[usize::from(id)].as_bytes().eq_ignore_ascii_case(name))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn names_are_lowercase_unique_and_fit_the_table() {
        for (id, name) in NAMES.iter().enumerate() {
            assert_eq!(name.to_ascii_lowercase(), *name);
            assert!(name.len() <= LONGEST, "{name}");
            assert_eq!(NAMES.iter().position(|n| n == name), Some(id), "{name}");
        }
        assert!(NAMES.iter().any(|n| n.len() == LONGEST));
        assert!(NAMES.len() < 0x8000);
    }

    #[test]
    fn known_names_match_in_any_case() {
        assert_eq!(id_of(b"host"), Some(0));
        assert_eq!(id_of(b"User-Agent"), Some(2));
        assert_eq!(id_of(b"COOKIE"), Some(6));
        assert_eq!(id_of(b"x-custom"), None);
        assert_eq!(id_of(b""), None);
        assert_eq!(id_of(&[b'a'; 300]), None);
    }
}
